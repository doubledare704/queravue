//go:build integration

package tasks_test

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/syncpg"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

const lostHistoryImage = "postgres:17.11"

var lostHistoryServer struct{ port string }

// Disposable server with its own anonymous volume (removed with --rm / rm -v); never the dev compose services.
func startDisposablePostgres(t *testing.T) {
	t.Helper()
	runDisposablePostgres(t, "lost-history", "max_slot_wal_keep_size=32MB")
}

// runDisposablePostgres uses QV_DISPOSABLE_PG_PORT instead when set: a local server started with the same settings.
func runDisposablePostgres(t *testing.T, label string, settings ...string) {
	t.Helper()
	if port := os.Getenv("QV_DISPOSABLE_PG_PORT"); port != "" {
		lostHistoryServer.port = port
		return
	}
	label = "queravue-test=" + label
	_ = exec.Command("sh", "-c", "docker rm -fv $(docker ps -aq --filter label="+label+") 2>/dev/null").Run()
	name := fmt.Sprintf("qv-%s-%d", strings.TrimPrefix(label, "queravue-test="), os.Getpid())
	args := []string{"run", "-d", "--rm", "--name", name, "--label", label,
		"-e", "POSTGRES_USER=queravue", "-e", "POSTGRES_PASSWORD=queravue", "-e", "POSTGRES_DB=queravue",
		"-p", "127.0.0.1::5432", lostHistoryImage, "postgres",
		"-c", "wal_level=logical", "-c", "max_wal_senders=10", "-c", "max_replication_slots=10",
		"-c", "max_wal_size=64MB", "-c", "min_wal_size=32MB"}
	for _, setting := range settings {
		args = append(args, "-c", setting)
	}
	out, err := exec.Command("docker", args...).CombinedOutput()
	if err != nil {
		t.Fatalf("docker run: %v: %s", err, out)
	}
	t.Cleanup(func() { _ = exec.Command("docker", "rm", "-fv", name).Run() })
	for i := 0; i < 60; i++ {
		if exec.Command("docker", "exec", name, "pg_isready", "-U", "queravue", "-d", "queravue", "-h", "127.0.0.1").Run() == nil {
			time.Sleep(time.Second)
			break
		}
		time.Sleep(time.Second)
	}
	portOut, err := exec.Command("docker", "port", name, "5432/tcp").Output()
	if err != nil {
		t.Fatalf("docker port: %v", err)
	}
	line := strings.SplitN(strings.TrimSpace(string(portOut)), "\n", 2)[0]
	lostHistoryServer.port = line[strings.LastIndex(line, ":")+1:]
}

func lostHistoryParams(db string) map[string]string {
	return map[string]string{
		postgres.ParamHost: "127.0.0.1", postgres.ParamPort: lostHistoryServer.port,
		postgres.ParamUser: "queravue", postgres.ParamDatabase: db, postgres.ParamSSLMode: "disable",
	}
}

func lostHistoryPassword() string { return "queravue" }

func connectScratch(t *testing.T, db string) *pgx.Conn {
	t.Helper()
	p := lostHistoryParams(db)
	c, err := pgx.Connect(context.Background(), fmt.Sprintf("host=%s port=%s user=%s password=%s dbname=%s sslmode=disable", p[postgres.ParamHost], p[postgres.ParamPort], p[postgres.ParamUser], lostHistoryPassword(), db))
	if err != nil {
		t.Fatalf("connect %s (disposable postgres): %v", db, err)
	}
	t.Cleanup(func() { _ = c.Close(context.Background()) })
	return c
}

func createScratchDatabases(t *testing.T) (string, string) {
	t.Helper()
	ctx := context.Background()
	admin := connectScratch(t, "queravue")
	suffix := time.Now().UnixNano() % 1_000_000_000
	src, dst := fmt.Sprintf("lost_src_%d", suffix), fmt.Sprintf("lost_dst_%d", suffix)
	for _, db := range []string{src, dst} {
		if _, err := admin.Exec(ctx, "CREATE DATABASE "+db); err != nil {
			t.Fatal(err)
		}
	}
	t.Cleanup(func() {
		for _, db := range []string{src, dst} {
			_, _ = admin.Exec(ctx, "SELECT pg_drop_replication_slot(slot_name) FROM pg_replication_slots WHERE database=$1", db)
			_, _ = admin.Exec(ctx, "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname=$1 AND pid <> pg_backend_pid()", db)
			_, _ = admin.Exec(ctx, "DROP DATABASE IF EXISTS "+db)
		}
	})
	return src, dst
}

func tableHash(t *testing.T, c *pgx.Conn) string {
	t.Helper()
	var h string
	if err := c.QueryRow(context.Background(), "SELECT coalesce(md5(string_agg(i::text, E'\\n' ORDER BY id)), '') FROM items i").Scan(&h); err != nil {
		t.Fatal(err)
	}
	return h
}

func loseSlotHistory(t *testing.T, mode string, source *pgx.Conn, slot string) {
	t.Helper()
	ctx := context.Background()
	if mode == "dropped" {
		if _, err := source.Exec(ctx, "SELECT pg_drop_replication_slot($1)", slot); err != nil {
			t.Fatal(err)
		}
		return
	}
	if _, err := source.Exec(ctx, "CREATE TABLE noise (id int, payload text)"); err != nil {
		t.Fatal(err)
	}
	var status string
	for i := 0; i < 20; i++ {
		for _, stmt := range []string{"INSERT INTO noise SELECT g, repeat(md5(g::text), 20) FROM generate_series(1,100000) g", "SELECT pg_switch_wal()", "CHECKPOINT"} {
			if _, err := source.Exec(ctx, stmt); err != nil {
				t.Fatal(err)
			}
		}
		if err := source.QueryRow(ctx, "SELECT coalesce(wal_status, '') FROM pg_replication_slots WHERE slot_name=$1", slot).Scan(&status); err != nil {
			t.Fatal(err)
		}
		if status == "lost" {
			return
		}
	}
	t.Fatalf("slot %s still wal_status=%q after 20 rounds of WAL generation", slot, status)
}

func TestIntegrationSyncLostHistoryRecovery(t *testing.T) {
	startDisposablePostgres(t)
	for _, mode := range []string{"dropped", "wal_lost"} {
		t.Run(mode, func(t *testing.T) { runLostHistoryRecovery(t, mode) })
	}
}

func runLostHistoryRecovery(t *testing.T, mode string) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Minute)
	defer cancel()
	srcDB, dstDB := createScratchDatabases(t)
	src, dst := connectScratch(t, srcDB), connectScratch(t, dstDB)
	for _, c := range []*pgx.Conn{src, dst} {
		if _, err := c.Exec(ctx, "CREATE TABLE items (id int PRIMARY KEY, value text)"); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := src.Exec(ctx, "INSERT INTO items VALUES (1,'one'),(2,'two')"); err != nil {
		t.Fatal(err)
	}
	registry, err := engine.NewRegistry(postgres.New(postgres.VariantPostgres))
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(registry, connections.NewFileStore(t.TempDir()), secrets.NewMemory())
	password := lostHistoryPassword()
	makeConn := func(name, db string) connections.Connection {
		c, e := conns.Create(ctx, connections.Connection{Name: name, EngineID: "postgres", Params: lostHistoryParams(db)}, &password)
		if e != nil {
			t.Fatal(e)
		}
		return c
	}
	sourceConn, targetConn := makeConn("lost source", srcDB), makeConn("lost target", dstDB)
	state := t.TempDir()
	mgr, err := tasks.NewManager(tasks.ManagerConfig{DropSyncSlot: func(c context.Context, sourceID, handle string) error {
		return syncpg.DropSlot(c, conns, sourceID, handle, quietLogger())
	}, ConfigDir: t.TempDir(), StateDir: state, Logger: quietLogger(), Runners: tasks.DefaultRunners(tasks.RunnerDeps{Connections: conns, StateDir: state})})
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 0)
	if err = mgr.Start(ctx); err != nil {
		t.Fatal(err)
	}
	spec := &v1.SyncSpec{SourceConnectionId: sourceConn.ID, TargetConnectionId: targetConn.ID, InitialCopy: v1.InitialCopyMode_INITIAL_COPY_MODE_RECONCILE, ReplayDeletes: true, Tables: []*v1.TablePair{{Source: &v1.TableRef{Schema: "public", Table: "items"}}}}
	definition := &v1.Job{Name: "lost history", Enabled: true, Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: spec}}
	if e := tasks.GateJob(ctx, mgr.Registry, definition, true, time.Now()); e != nil {
		t.Fatal(e)
	}
	job, err := mgr.Jobs.Create(definition, "lost-history-"+mode)
	if err != nil {
		t.Fatal(err)
	}
	wait := func(label string, check func() bool) {
		t.Helper()
		until := time.Now().Add(45 * time.Second)
		for !check() {
			if time.Now().After(until) {
				runs, _, _ := mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 5})
				t.Fatalf("timeout waiting for %s: %+v", label, runs)
			}
			time.Sleep(50 * time.Millisecond)
		}
	}
	phaseIs := func(p v1.SyncPhase) func() bool {
		return func() bool {
			s, e := mgr.SyncStatus(ctx, job.GetId())
			return e == nil && s.GetPhase() == p
		}
	}
	setEnabled := func(on bool) {
		t.Helper()
		if _, e := mgr.Jobs.Mutate(job.GetId(), func(j *v1.Job) error { j.Enabled = on; return nil }); e != nil {
			t.Fatal(e)
		}
		mgr.Scheduler.Kick()
	}
	synced := func() bool { return tableHash(t, src) == tableHash(t, dst) }

	mgr.Scheduler.Tick(ctx)
	wait("streaming", phaseIs(v1.SyncPhase_SYNC_PHASE_STREAMING))
	if _, err = src.Exec(ctx, "INSERT INTO items VALUES (3,'three')"); err != nil {
		t.Fatal(err)
	}
	wait("live change", synced)

	setEnabled(false)
	wait("pause", func() bool { return mgr.Scheduler.ActiveRuns() == 0 })
	loseSlotHistory(t, mode, src, logical.SlotName(job.GetId()))
	for _, stmt := range []string{"DELETE FROM items WHERE id=1", "UPDATE items SET value='updated' WHERE id=2", "INSERT INTO items VALUES (4,'four')"} {
		if _, err = src.Exec(ctx, stmt); err != nil {
			t.Fatal(err)
		}
	}
	before := tableHash(t, dst)

	setEnabled(true)
	mgr.Scheduler.Tick(ctx)
	wait("needs attention", phaseIs(v1.SyncPhase_SYNC_PHASE_NEEDS_ATTENTION))
	runs, _, err := mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 1})
	if err != nil {
		t.Fatal(err)
	}
	if len(runs) == 0 || runs[0].Status != tasks.StatusNeedsAttention || runs[0].Reason != syncpg.CodeRecopyRequired {
		t.Fatalf("runs: %+v", runs)
	}
	if after := tableHash(t, dst); after != before {
		t.Fatal("target changed while history was lost")
	}

	resp, err := api.NewSyncService(conns, mgr, nil).DropSlot(ctx, &v1.DropSlotRequest{JobId: job.GetId(), Confirmed: true})
	if err != nil || !resp.GetDropped() {
		t.Fatalf("drop slot: %v %v", resp, err)
	}
	setEnabled(true)
	mgr.Scheduler.Tick(ctx)
	wait("re-copy streaming", phaseIs(v1.SyncPhase_SYNC_PHASE_STREAMING))
	wait("hashes equal after re-copy", synced)
	if _, err = src.Exec(ctx, "UPDATE items SET value='streamed' WHERE id=2"); err != nil {
		t.Fatal(err)
	}
	wait("post re-copy replay", synced)
	if got, ok := mgr.Jobs.Get(job.GetId()); !ok || !got.GetEnabled() {
		t.Fatalf("job not running: %v", got)
	}
}
