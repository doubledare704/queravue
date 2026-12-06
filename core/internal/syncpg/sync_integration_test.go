//go:build integration

package syncpg_test

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/syncpg"
)

func logicalPGConfig(db string) (engine.Config, engine.Secret) {
	host := os.Getenv("QV_PG_LOGICAL_HOST")
	if host == "" {
		host = "127.0.0.1"
	}
	port := os.Getenv("QV_PG_LOGICAL_PORT")
	if port == "" {
		port = "5434"
	}
	user := os.Getenv("QV_PG_LOGICAL_USER")
	if user == "" {
		user = "queravue"
	}
	pass := os.Getenv("QV_PG_LOGICAL_PASSWORD")
	if pass == "" {
		pass = "queravue"
	}
	if db == "" {
		db = "queravue"
	}
	return engine.Config{
		EngineID: "postgres",
		Params: map[string]string{
			"host":     host,
			"port":     port,
			"user":     user,
			"database": db,
			"sslmode":  "disable",
		},
	}, engine.NewSecret(pass)
}

func setupTwoDatabases(t *testing.T, prefix string) (srcDB, dstDB string, srcCfg, dstCfg engine.Config, sec engine.Secret) {
	t.Helper()
	ctx := context.Background()
	adminCfg, sec := logicalPGConfig("queravue")
	pgxAdmin, err := logical.BuildPGXConfig(adminCfg, sec)
	if err != nil {
		t.Fatalf("BuildPGXConfig: %v", err)
	}
	admin, err := pgx.ConnectConfig(ctx, pgxAdmin)
	if err != nil {
		t.Fatalf("connect admin postgres-logical (make db-postgres-logical-up): %v", err)
	}
	defer func() { _ = admin.Close(ctx) }()

	suffix := fmt.Sprintf("%d", time.Now().UnixNano()%1_000_000_000)
	srcDB = fmt.Sprintf("%s_src_%s", prefix, suffix)
	dstDB = fmt.Sprintf("%s_dst_%s", prefix, suffix)

	for _, db := range []string{srcDB, dstDB} {
		if _, err := admin.Exec(ctx, "DROP DATABASE IF EXISTS "+db); err != nil {
			t.Fatalf("drop %s: %v", db, err)
		}
		if _, err := admin.Exec(ctx, "CREATE DATABASE "+db); err != nil {
			t.Fatalf("create %s: %v", db, err)
		}
	}

	t.Cleanup(func() {
		cctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		c, err := pgx.ConnectConfig(cctx, pgxAdmin)
		if err != nil {
			return
		}
		defer func() { _ = c.Close(cctx) }()
		_, _ = c.Exec(cctx, fmt.Sprintf("SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname IN ('%s', '%s') AND pid <> pg_backend_pid()", srcDB, dstDB))
		_, _ = c.Exec(cctx, "DROP DATABASE IF EXISTS "+srcDB)
		_, _ = c.Exec(cctx, "DROP DATABASE IF EXISTS "+dstDB)
	})

	srcCfg, _ = logicalPGConfig(srcDB)
	dstCfg, _ = logicalPGConfig(dstDB)
	return srcDB, dstDB, srcCfg, dstCfg, sec
}

func connectDB(t *testing.T, cfg engine.Config, sec engine.Secret) *pgx.Conn {
	t.Helper()
	pgxCfg, err := logical.BuildPGXConfig(cfg, sec)
	if err != nil {
		t.Fatalf("BuildPGXConfig: %v", err)
	}
	c, err := pgx.ConnectConfig(context.Background(), pgxCfg)
	if err != nil {
		t.Fatalf("ConnectConfig: %v", err)
	}
	t.Cleanup(func() {
		ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		defer cancel()
		_ = c.Close(ctx)
	})
	return c
}

func tableMD5(t *testing.T, conn *pgx.Conn, table, orderBy string) string {
	t.Helper()
	var hash string
	q := fmt.Sprintf("SELECT COALESCE(md5(string_agg(t::text, E'\\n' ORDER BY %s)), '') FROM %s t", orderBy, table)
	if err := conn.QueryRow(context.Background(), q).Scan(&hash); err != nil {
		t.Fatalf("tableMD5(%s): %v", table, err)
	}
	return hash
}

func waitUntil(t *testing.T, timeout time.Duration, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		if cond() {
			return
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Fatalf("condition not met within %s", timeout)
}

func TestIntegrationSync50kChangesAndDrop(t *testing.T) {
	_, _, srcCfg, dstCfg, sec := setupTwoDatabases(t, "sync50k")
	ctx := context.Background()
	srcConn := connectDB(t, srcCfg, sec)
	dstConn := connectDB(t, dstCfg, sec)

	ddl := `
		CREATE TABLE public.items (
			id integer PRIMARY KEY,
			name text NOT NULL,
			qty integer NOT NULL
		);`
	if _, err := srcConn.Exec(ctx, ddl); err != nil {
		t.Fatalf("create src table: %v", err)
	}
	if _, err := dstConn.Exec(ctx, ddl); err != nil {
		t.Fatalf("create dst table: %v", err)
	}
	if _, err := srcConn.Exec(ctx, "INSERT INTO public.items (id, name, qty) SELECT g, 'init_' || g, g FROM generate_series(1, 5000) g"); err != nil {
		t.Fatalf("seed src: %v", err)
	}

	var logBuf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&logBuf, nil))

	src, err := logical.New(logical.Config{EngineConfig: srcCfg, Secret: sec, Logger: log})
	if err != nil {
		t.Fatalf("logical.New: %v", err)
	}
	defer func() { _ = src.Close(ctx) }()

	tbl := changesource.Table{Schema: "public", Name: "items"}
	spec := changesource.Spec{Handle: "it_50k", Tables: []changesource.Table{tbl}}
	defer func() { _ = src.Drop(context.Background(), spec) }()

	resolved, err := syncpg.ResolveMappings(ctx, srcConn, dstConn, []syncpg.TablePair{{Source: tbl, Target: tbl}})
	if err != nil {
		t.Fatalf("ResolveMappings: %v", err)
	}
	waves, err := syncpg.OrderByForeignKeys(ctx, dstConn, resolved)
	if err != nil {
		t.Fatalf("OrderByForeignKeys: %v", err)
	}

	snap, err := src.Snapshot(ctx, spec)
	if err != nil {
		t.Fatalf("Snapshot: %v", err)
	}

	dstPGXCfg, _ := logical.BuildPGXConfig(dstCfg, sec)
	copied, err := syncpg.InitialCopy(ctx, src, dstPGXCfg, snap, waves, log)
	if err != nil {
		t.Fatalf("InitialCopy: %v", err)
	}
	if copied != 5000 {
		t.Fatalf("copied = %d, want 5000", copied)
	}

	// Verify RetainedBytes works on live slot.
	retained, err := src.RetainedBytes(ctx, spec)
	if err != nil {
		t.Fatalf("RetainedBytes: %v", err)
	}
	_ = retained

	cpStore := &syncpg.MemoryCheckpointStore{}
	applier, err := syncpg.NewApplier(syncpg.ApplierConfig{
		TargetConn:    dstConn,
		SourceConn:    srcConn,
		ReplayDeletes: true,
		Checkpoints:   cpStore,
		Ack: func(ctx context.Context, cp changesource.Checkpoint) error {
			return src.Acknowledge(ctx, spec, cp)
		},
		Tables: resolved,
		Logger: log,
	})
	if err != nil {
		t.Fatalf("NewApplier: %v", err)
	}

	runCtx, cancelRun := context.WithCancel(ctx)
	runErr := make(chan error, 1)
	go func() {
		runErr <- applier.Run(runCtx, src, spec, snap.Start)
	}()

	// Drive 50,000 mixed changes: 30,000 inserts, 15,000 updates, 5,000 deletes.
	if _, err := srcConn.Exec(ctx, "INSERT INTO public.items (id, name, qty) SELECT g, 'ins_canary_val_' || g, g FROM generate_series(5001, 35000) g"); err != nil {
		t.Fatalf("30k inserts: %v", err)
	}
	if _, err := srcConn.Exec(ctx, "UPDATE public.items SET name = 'upd_canary_val_' || id, qty = qty + 1 WHERE id BETWEEN 5001 AND 20000"); err != nil {
		t.Fatalf("15k updates: %v", err)
	}
	if _, err := srcConn.Exec(ctx, "DELETE FROM public.items WHERE id BETWEEN 1 AND 5000"); err != nil {
		t.Fatalf("5k deletes: %v", err)
	}

	waitUntil(t, 45*time.Second, func() bool {
		return applier.Stats().Applied >= 50000
	})
	cancelRun()
	if err := <-runErr; err != nil && !errors.Is(err, context.Canceled) {
		t.Fatalf("applier.Run: %v", err)
	}

	srcHash := tableMD5(t, srcConn, "public.items", "id")
	dstHash := tableMD5(t, dstConn, "public.items", "id")
	if srcHash != dstHash {
		t.Fatalf("hash mismatch: src=%s dst=%s", srcHash, dstHash)
	}
	if strings.Contains(logBuf.String(), "canary_val") {
		t.Fatalf("row value leaked into slog output: %s", logBuf.String())
	}

	if err := src.Drop(ctx, spec); err != nil {
		t.Fatalf("Drop: %v", err)
	}
	if _, err := src.RetainedBytes(ctx, spec); !errors.Is(err, changesource.ErrRecopyRequired) {
		t.Fatalf("expected ErrRecopyRequired after Drop, got %v", err)
	}
}

func TestIntegrationPreflightReplicaIdentityUnmappedAndOrphans(t *testing.T) {
	_, _, srcCfg, dstCfg, sec := setupTwoDatabases(t, "preflight")
	ctx := context.Background()
	srcConn := connectDB(t, srcCfg, sec)
	dstConn := connectDB(t, dstCfg, sec)

	if _, err := srcConn.Exec(ctx, `
		CREATE TABLE public.no_pk (a int, b text);
		CREATE TABLE public.ri_nothing (id int primary key);
		ALTER TABLE public.ri_nothing REPLICA IDENTITY NOTHING;
		CREATE TABLE public.good (id int primary key, name text, extra_src text);
	`); err != nil {
		t.Fatalf("setup src: %v", err)
	}
	if _, err := srcConn.Exec(ctx, "SELECT pg_create_logical_replication_slot('queravue_orphan_test', 'pgoutput')"); err != nil {
		t.Fatalf("create orphan slot: %v", err)
	}
	defer func() {
		_, _ = srcConn.Exec(context.Background(), "SELECT pg_drop_replication_slot('queravue_orphan_test') WHERE EXISTS (SELECT 1 FROM pg_replication_slots WHERE slot_name='queravue_orphan_test')")
	}()

	if _, err := dstConn.Exec(ctx, `
		CREATE TABLE public.no_pk (a int, b text);
		CREATE TABLE public.ri_nothing (id int primary key);
		CREATE TABLE public.good (id int primary key, name text, req_dst text NOT NULL);
	`); err != nil {
		t.Fatalf("setup dst: %v", err)
	}

	reg, err := engine.NewRegistry(postgres.New(postgres.VariantPostgres))
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(reg, connections.NewFileStore(t.TempDir()), secrets.NewMemory())
	pw := sec.Reveal()
	srcProfile, err := conns.Create(ctx, connections.Connection{Name: "src", EngineID: "postgres", Params: srcCfg.Params}, &pw)
	if err != nil {
		t.Fatal(err)
	}
	dstProfile, err := conns.Create(ctx, connections.Connection{Name: "dst", EngineID: "postgres", Params: dstCfg.Params}, &pw)
	if err != nil {
		t.Fatal(err)
	}

	// 1. Replica identity refusal + orphan scan + max_slot_wal_keep_size warning.
	resp, err := syncpg.Preflight(ctx, conns, syncpg.PreflightRequest{
		SourceConnID: srcProfile.ID,
		TargetConnID: dstProfile.ID,
		Tables: []changesource.Table{
			{Schema: "public", Name: "no_pk"},
			{Schema: "public", Name: "ri_nothing"},
		},
		JobID: "job1",
	}, nil)
	if err != nil {
		t.Fatalf("Preflight: %v", err)
	}
	var sawNoPK, sawNothing, sawKeepWarn bool
	for _, c := range resp.Checks {
		if c.Name == "replica_identity:public.no_pk" && c.Failed {
			sawNoPK = true
		}
		if c.Name == "replica_identity:public.ri_nothing" && c.Failed {
			sawNothing = true
		}
		if c.Name == "max_slot_wal_keep_size" && c.Warning {
			sawKeepWarn = true
		}
	}
	if !sawNoPK || !sawNothing {
		t.Fatalf("expected replica_identity failures for no_pk and ri_nothing, got checks=%+v", resp.Checks)
	}
	if !sawKeepWarn {
		t.Fatalf("expected max_slot_wal_keep_size warning (unset on compose), checks=%+v", resp.Checks)
	}
	var foundOrphan bool
	for _, o := range resp.Orphans {
		if o.Name == "queravue_orphan_test" {
			foundOrphan = true
		}
	}
	if !foundOrphan {
		t.Fatalf("expected orphan queravue_orphan_test in %+v", resp.Orphans)
	}

	// 2. Unmapped column + target NOT NULL refusal.
	resp2, err := syncpg.Preflight(ctx, conns, syncpg.PreflightRequest{
		SourceConnID: srcProfile.ID,
		TargetConnID: dstProfile.ID,
		Tables:       []changesource.Table{{Schema: "public", Name: "good"}},
		JobID:        "job2",
	}, nil)
	if err != nil {
		t.Fatalf("Preflight good: %v", err)
	}
	if resp2.Failure == nil || resp2.Failure.Kind != syncpg.ErrKindUnmappedColumns {
		t.Fatalf("expected ErrKindUnmappedColumns, got %+v", resp2.Failure)
	}
}

func TestIntegrationSchemaDriftStopsJob(t *testing.T) {
	_, _, srcCfg, dstCfg, sec := setupTwoDatabases(t, "drift")
	ctx := context.Background()
	srcConn := connectDB(t, srcCfg, sec)
	dstConn := connectDB(t, dstCfg, sec)

	ddl := "CREATE TABLE public.t_drift (id int PRIMARY KEY, v text);"
	_, _ = srcConn.Exec(ctx, ddl)
	_, _ = dstConn.Exec(ctx, ddl)

	src, err := logical.New(logical.Config{EngineConfig: srcCfg, Secret: sec})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = src.Close(ctx) }()

	tbl := changesource.Table{Schema: "public", Name: "t_drift"}
	spec := changesource.Spec{Handle: "it_drift", Tables: []changesource.Table{tbl}}
	defer func() { _ = src.Drop(context.Background(), spec) }()

	resolved, err := syncpg.ResolveMappings(ctx, srcConn, dstConn, []syncpg.TablePair{{Source: tbl, Target: tbl}})
	if err != nil {
		t.Fatal(err)
	}
	snap, err := src.Snapshot(ctx, spec)
	if err != nil {
		t.Fatal(err)
	}

	applier, err := syncpg.NewApplier(syncpg.ApplierConfig{
		TargetConn: dstConn,
		SourceConn: srcConn,
		Tables:     resolved,
	})
	if err != nil {
		t.Fatal(err)
	}

	runErr := make(chan error, 1)
	go func() {
		runErr <- applier.Run(ctx, src, spec, snap.Start)
	}()

	if _, err := srcConn.Exec(ctx, "ALTER TABLE public.t_drift ADD COLUMN extra int"); err != nil {
		t.Fatal(err)
	}
	if _, err := srcConn.Exec(ctx, "INSERT INTO public.t_drift VALUES (1, 'a', 99)"); err != nil {
		t.Fatal(err)
	}

	err = <-runErr
	var na *syncpg.NeedsAttentionError
	if !errors.As(err, &na) || na.Code != syncpg.CodeSchemaDrift {
		t.Fatalf("expected NeedsAttentionError(%s), got %v", syncpg.CodeSchemaDrift, err)
	}
}

func TestIntegrationDeletesTruncateGatedAndUniqueViolation(t *testing.T) {
	_, _, srcCfg, dstCfg, sec := setupTwoDatabases(t, "delgate")
	ctx := context.Background()
	srcConn := connectDB(t, srcCfg, sec)
	dstConn := connectDB(t, dstCfg, sec)

	ddl := "CREATE TABLE public.users (id int PRIMARY KEY, email text UNIQUE);"
	_, _ = srcConn.Exec(ctx, ddl)
	_, _ = dstConn.Exec(ctx, ddl)
	_, _ = srcConn.Exec(ctx, "INSERT INTO public.users VALUES (1, 'canary_secret_email@example.com'), (2, 'two@example.com')")

	var logBuf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&logBuf, nil))

	src, err := logical.New(logical.Config{EngineConfig: srcCfg, Secret: sec, Logger: log})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = src.Close(ctx) }()

	tbl := changesource.Table{Schema: "public", Name: "users"}
	spec := changesource.Spec{Handle: "it_delgate", Tables: []changesource.Table{tbl}}
	defer func() { _ = src.Drop(context.Background(), spec) }()

	resolved, err := syncpg.ResolveMappings(ctx, srcConn, dstConn, []syncpg.TablePair{{Source: tbl, Target: tbl}})
	if err != nil {
		t.Fatal(err)
	}
	waves, err := syncpg.OrderByForeignKeys(ctx, dstConn, resolved)
	if err != nil {
		t.Fatal(err)
	}
	snap, err := src.Snapshot(ctx, spec)
	if err != nil {
		t.Fatal(err)
	}
	dstPGXCfg, _ := logical.BuildPGXConfig(dstCfg, sec)
	if _, err := syncpg.InitialCopy(ctx, src, dstPGXCfg, snap, waves, log); err != nil {
		t.Fatal(err)
	}

	applier, err := syncpg.NewApplier(syncpg.ApplierConfig{
		TargetConn:    dstConn,
		SourceConn:    srcConn,
		ReplayDeletes: false,
		Tables:        resolved,
		Logger:        log,
	})
	if err != nil {
		t.Fatal(err)
	}

	runCtx, cancelRun := context.WithCancel(ctx)
	runErr := make(chan error, 1)
	go func() {
		runErr <- applier.Run(runCtx, src, spec, snap.Start)
	}()

	// Delete row 1 and truncate? First test delete skipped, then truncate skipped, then unique violation.
	if _, err := srcConn.Exec(ctx, "DELETE FROM public.users WHERE id = 1"); err != nil {
		t.Fatal(err)
	}
	waitUntil(t, 10*time.Second, func() bool {
		return applier.Stats().SkippedDeletes >= 1
	})

	// Extra row 1 still exists on target; reusing its unique email on source triggers unique violation.
	if _, err := srcConn.Exec(ctx, "INSERT INTO public.users VALUES (3, 'canary_secret_email@example.com')"); err != nil {
		t.Fatal(err)
	}

	err = <-runErr
	cancelRun()
	var na *syncpg.NeedsAttentionError
	if !errors.As(err, &na) || na.Code != syncpg.CodeUniqueViolationReplayOff {
		t.Fatalf("expected NeedsAttentionError(%s), got %v", syncpg.CodeUniqueViolationReplayOff, err)
	}
	if strings.Contains(err.Error(), "canary_secret_email") || strings.Contains(logBuf.String(), "canary_secret_email") {
		t.Fatalf("canary row value leaked in error/log: err=%q log=%q", err.Error(), logBuf.String())
	}

	// Verify TRUNCATE is also gated when ReplayDeletes=false.
	if _, err := srcConn.Exec(ctx, "TRUNCATE TABLE public.users"); err != nil {
		t.Fatal(err)
	}
	src2, err := logical.New(logical.Config{EngineConfig: srcCfg, Secret: sec})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = src2.Close(ctx) }()
	spec2 := changesource.Spec{Handle: "it_truncgate", Tables: []changesource.Table{tbl}}
	defer func() { _ = src2.Drop(context.Background(), spec2) }()
	snap2, err := src2.Snapshot(ctx, spec2)
	if err != nil {
		t.Fatal(err)
	}
	applier2, err := syncpg.NewApplier(syncpg.ApplierConfig{
		TargetConn:    dstConn,
		ReplayDeletes: false,
		Tables:        resolved,
	})
	if err != nil {
		t.Fatal(err)
	}
	runCtx2, cancel2 := context.WithCancel(ctx)
	runErr2 := make(chan error, 1)
	go func() { runErr2 <- applier2.Run(runCtx2, src2, spec2, snap2.Start) }()
	if _, err := srcConn.Exec(ctx, "TRUNCATE TABLE public.users"); err != nil {
		t.Fatal(err)
	}
	waitUntil(t, 10*time.Second, func() bool {
		return applier2.Stats().SkippedDeletes >= 1
	})
	cancel2()
	if err := <-runErr2; err != nil && !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}

	var dstCount int
	if err := dstConn.QueryRow(ctx, "SELECT count(*) FROM public.users").Scan(&dstCount); err != nil {
		t.Fatal(err)
	}
	if dstCount == 0 {
		t.Fatalf("target should still have rows when replay_deletes is off")
	}
}

func TestIntegrationLargeTxnCrashReplayAndToastMissingRow(t *testing.T) {
	_, _, srcCfg, dstCfg, sec := setupTwoDatabases(t, "crashtoast")
	ctx := context.Background()
	srcConn := connectDB(t, srcCfg, sec)
	dstConn := connectDB(t, dstCfg, sec)

	ddl := "CREATE TABLE public.docs (id int PRIMARY KEY, tag text, body text);"
	_, _ = srcConn.Exec(ctx, ddl)
	_, _ = dstConn.Exec(ctx, ddl)

	bigBody := strings.Repeat("toast_payload_block_", 1000) // ~20 KB -> stored out-of-line in TOAST
	if _, err := srcConn.Exec(ctx, "INSERT INTO public.docs VALUES (1, 'v1', $1)", bigBody); err != nil {
		t.Fatal(err)
	}
	if _, err := dstConn.Exec(ctx, "INSERT INTO public.docs VALUES (1, 'v1', $1)", bigBody); err != nil {
		t.Fatal(err)
	}

	src, err := logical.New(logical.Config{EngineConfig: srcCfg, Secret: sec})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = src.Close(ctx) }()

	tbl := changesource.Table{Schema: "public", Name: "docs"}
	spec := changesource.Spec{Handle: "it_crashtoast", Tables: []changesource.Table{tbl}}
	defer func() { _ = src.Drop(context.Background(), spec) }()

	resolved, err := syncpg.ResolveMappings(ctx, srcConn, dstConn, []syncpg.TablePair{{Source: tbl, Target: tbl}})
	if err != nil {
		t.Fatal(err)
	}
	snap, err := src.Snapshot(ctx, spec)
	if err != nil {
		t.Fatal(err)
	}

	// 1. TOAST missing-row fetch: delete row 1 on target, update only non-TOAST column on source.
	dstObserveConn := connectDB(t, dstCfg, sec)
	if _, err := dstConn.Exec(ctx, "DELETE FROM public.docs WHERE id = 1"); err != nil {
		t.Fatal(err)
	}
	if _, err := srcConn.Exec(ctx, "UPDATE public.docs SET tag = 'v2' WHERE id = 1"); err != nil {
		t.Fatal(err)
	}

	cpStore := &syncpg.MemoryCheckpointStore{}
	applier, err := syncpg.NewApplier(syncpg.ApplierConfig{
		TargetConn:  dstConn,
		SourceConn:  srcConn,
		Checkpoints: cpStore,
		Ack:         func(ctx context.Context, cp changesource.Checkpoint) error { return src.Acknowledge(ctx, spec, cp) },
		Tables:      resolved,
	})
	if err != nil {
		t.Fatal(err)
	}

	runCtx, cancelRun := context.WithCancel(ctx)
	runErr := make(chan error, 1)
	go func() { runErr <- applier.Run(runCtx, src, spec, snap.Start) }()

	waitUntil(t, 10*time.Second, func() bool {
		var tag, body string
		if err := dstObserveConn.QueryRow(ctx, "SELECT tag, body FROM public.docs WHERE id = 1").Scan(&tag, &body); err != nil {
			return false
		}
		return tag == "v2" && body == bigBody
	})
	cancelRun()
	if err := <-runErr; err != nil && !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}

	// 2. Large-transaction crash replay: fail on checkpoint save after first large tx, then restart from previous checkpoint.
	lastGoodCP, _ := cpStore.Load(ctx)
	if _, err := srcConn.Exec(ctx, "INSERT INTO public.docs SELECT g, 'large', 'small' FROM generate_series(10, 2509) g"); err != nil {
		t.Fatal(err)
	}

	crashStore := &failingAfterNCheckpointStore{failAt: 1}
	applierCrash, err := syncpg.NewApplier(syncpg.ApplierConfig{
		BatchSize:   500,
		TargetConn:  dstConn,
		SourceConn:  srcConn,
		Checkpoints: crashStore,
		Tables:      resolved,
	})
	if err != nil {
		t.Fatal(err)
	}
	err = applierCrash.Run(ctx, src, spec, lastGoodCP)
	if err == nil {
		t.Fatalf("expected simulated crash error on checkpoint save")
	}

	// Restart from lastGoodCP: replays the 2,500-row tx idempotently.
	applierResume, err := syncpg.NewApplier(syncpg.ApplierConfig{
		BatchSize:   500,
		TargetConn:  dstConn,
		SourceConn:  srcConn,
		Checkpoints: cpStore,
		Ack:         func(ctx context.Context, cp changesource.Checkpoint) error { return src.Acknowledge(ctx, spec, cp) },
		Tables:      resolved,
	})
	if err != nil {
		t.Fatal(err)
	}
	runCtx2, cancel2 := context.WithCancel(ctx)
	runErr2 := make(chan error, 1)
	go func() { runErr2 <- applierResume.Run(runCtx2, src, spec, lastGoodCP) }()
	waitUntil(t, 15*time.Second, func() bool {
		var cnt int
		_ = dstObserveConn.QueryRow(ctx, "SELECT count(*) FROM public.docs").Scan(&cnt)
		return cnt == 2501
	})
	cancel2()
	if err := <-runErr2; err != nil && !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}

	if tableMD5(t, srcConn, "public.docs", "id") != tableMD5(t, dstConn, "public.docs", "id") {
		t.Fatalf("hash mismatch after large-txn crash replay")
	}
}

func TestIntegrationFKOrderedCopy(t *testing.T) {
	_, _, srcCfg, dstCfg, sec := setupTwoDatabases(t, "fkorder")
	ctx := context.Background()
	srcConn := connectDB(t, srcCfg, sec)
	dstConn := connectDB(t, dstCfg, sec)

	ddl := `
		CREATE TABLE public.parents (id int PRIMARY KEY, name text);
		CREATE TABLE public.children (
			id int PRIMARY KEY,
			parent_id int NOT NULL REFERENCES public.parents(id),
			mgr_id int REFERENCES public.children(id) DEFERRABLE INITIALLY IMMEDIATE
		);`
	_, _ = srcConn.Exec(ctx, ddl)
	_, _ = dstConn.Exec(ctx, ddl)
	_, _ = srcConn.Exec(ctx, `
		INSERT INTO public.parents VALUES (1, 'p1');
		INSERT INTO public.children VALUES (10, 1, NULL);
		INSERT INTO public.children VALUES (11, 1, 10);
		UPDATE public.children SET mgr_id = 11 WHERE id = 10;
	`)

	src, err := logical.New(logical.Config{EngineConfig: srcCfg, Secret: sec})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = src.Close(ctx) }()

	// Pass child before parent to verify FK ordering puts parent first.
	pTbl := changesource.Table{Schema: "public", Name: "parents"}
	cTbl := changesource.Table{Schema: "public", Name: "children"}
	resolved, err := syncpg.ResolveMappings(ctx, srcConn, dstConn, []syncpg.TablePair{
		{Source: cTbl, Target: cTbl},
		{Source: pTbl, Target: pTbl},
	})
	if err != nil {
		t.Fatal(err)
	}
	waves, err := syncpg.OrderByForeignKeys(ctx, dstConn, resolved)
	if err != nil {
		t.Fatalf("OrderByForeignKeys: %v", err)
	}
	if len(waves) != 2 || waves[0].Tables[0].Target.Name != "parents" || !waves[1].DeferConstraints {
		t.Fatalf("unexpected waves: %+v", waves)
	}

	spec := changesource.Spec{Handle: "it_fk", Tables: []changesource.Table{cTbl, pTbl}}
	defer func() { _ = src.Drop(context.Background(), spec) }()
	snap, err := src.Snapshot(ctx, spec)
	if err != nil {
		t.Fatal(err)
	}
	dstPGXCfg, _ := logical.BuildPGXConfig(dstCfg, sec)
	copied, err := syncpg.InitialCopy(ctx, src, dstPGXCfg, snap, waves, nil)
	if err != nil {
		t.Fatalf("InitialCopy: %v", err)
	}
	if copied != 3 {
		t.Fatalf("copied = %d, want 3", copied)
	}
	if tableMD5(t, srcConn, "public.children", "id") != tableMD5(t, dstConn, "public.children", "id") {
		t.Fatalf("children hash mismatch after FK-ordered copy")
	}
}

type failingAfterNCheckpointStore struct {
	calls  int
	failAt int
}

func (f *failingAfterNCheckpointStore) Save(_ context.Context, _ changesource.Checkpoint, _ time.Time) error {
	f.calls++
	if f.calls >= f.failAt {
		return errors.New("simulated crash before checkpoint")
	}
	return nil
}

func (f *failingAfterNCheckpointStore) Load(_ context.Context) (changesource.Checkpoint, error) {
	return "", nil
}
