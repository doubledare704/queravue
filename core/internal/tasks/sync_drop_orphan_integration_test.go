//go:build integration

package tasks_test

import (
	"context"
	"errors"
	"fmt"
	"testing"
	"time"

	"github.com/jackc/pglogrepl"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func TestIntegrationDropOrphanSlot(t *testing.T) {
	runDisposablePostgres(t, "drop-orphan")
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()
	srcDB, _ := createScratchDatabases(t)
	src := connectScratch(t, srcDB)
	registry, err := engine.NewRegistry(postgres.New(postgres.VariantPostgres))
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(registry, connections.NewFileStore(t.TempDir()), secrets.NewMemory())
	password := lostHistoryPassword()
	source, err := conns.Create(ctx, connections.Connection{Name: "orphan source", EngineID: "postgres", Production: true, Params: lostHistoryParams(srcDB)}, &password)
	if err != nil {
		t.Fatal(err)
	}
	mgr, err := tasks.NewManager(tasks.ManagerConfig{ConfigDir: t.TempDir(), StateDir: t.TempDir(), Logger: quietLogger(),
		DropSyncSlot: func(context.Context, string, string) error { return errors.New("source unreachable") }})
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 0)
	svc := api.NewSyncService(conns, mgr, quietLogger())

	createSlot := func(name string, publication bool) {
		t.Helper()
		if _, e := src.Exec(ctx, "SELECT pg_create_logical_replication_slot($1,'pgoutput')", name); e != nil {
			t.Fatal(e)
		}
		t.Cleanup(func() {
			_, _ = src.Exec(context.Background(), "SELECT pg_drop_replication_slot(slot_name) FROM pg_replication_slots WHERE slot_name=$1 AND NOT active", name)
		})
		if publication {
			if _, e := src.Exec(ctx, "CREATE PUBLICATION "+pgx.Identifier{name}.Sanitize()); e != nil {
				t.Fatal(e)
			}
		}
	}
	present := func(name string) bool {
		t.Helper()
		var exists bool
		if e := src.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM pg_replication_slots WHERE slot_name=$1) OR EXISTS(SELECT 1 FROM pg_publication WHERE pubname=$1)`, name).Scan(&exists); e != nil {
			t.Fatal(e)
		}
		return exists
	}
	drop := func(name string, confirmed, production bool) *v1.DropOrphanResponse {
		t.Helper()
		resp, e := svc.DropOrphan(ctx, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: name, Confirmed: confirmed, ProductionConfirmed: production})
		if e != nil {
			t.Fatal(e)
		}
		return resp
	}
	refused := func(label string, resp *v1.DropOrphanResponse, kind v1.CompareErrorKind, name string) {
		t.Helper()
		if resp.GetDropped() || resp.GetError().GetKind() != kind {
			t.Fatalf("%s: %v", label, resp)
		}
		if !present(name) {
			t.Fatalf("%s: %s was dropped", label, name)
		}
	}

	deleted, err := mgr.Jobs.Create(&v1.Job{Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: &v1.SyncSpec{SourceConnectionId: source.ID}}}, fmt.Sprintf("orphan_%d", time.Now().UnixNano()))
	if err != nil {
		t.Fatal(err)
	}
	recorded := logical.SlotName(deleted.GetId())
	if err = mgr.Runs.ClaimSyncSlot(ctx, deleted.GetId(), source.ID, recorded); err != nil {
		t.Fatal(err)
	}
	createSlot(recorded, true)
	if err = mgr.DeleteJob(ctx, deleted.GetId()); err != nil {
		t.Fatal(err)
	}
	if orphans, e := mgr.Runs.ListOrphans(ctx, source.ID); e != nil || len(orphans) != 1 || orphans[0] != recorded {
		t.Fatalf("recorded orphans: %v %v", orphans, e)
	}

	refused("unconfirmed", drop(recorded, false, false), v1.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED, recorded)
	production := drop(recorded, true, false)
	refused("production unconfirmed", production, v1.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED, recorded)
	if !production.GetProduction() {
		t.Fatalf("production flag missing: %v", production)
	}

	createSlot("other_tool_slot", false)
	refused("foreign slot", drop("other_tool_slot", true, true), v1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "other_tool_slot")

	owner, err := mgr.Jobs.Create(&v1.Job{Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: &v1.SyncSpec{SourceConnectionId: source.ID}}}, fmt.Sprintf("owned_%d", time.Now().UnixNano()))
	if err != nil {
		t.Fatal(err)
	}
	owned := logical.SlotName(owner.GetId())
	createSlot(owned, true)
	refused("owned slot", drop(owned, true, true), v1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, owned)

	active := fmt.Sprintf("queravue_active_%d", time.Now().UnixNano())
	createSlot(active, true)
	stream := streamSlot(ctx, t, srcDB, active)
	refused("active slot", drop(active, true, true), v1.CompareErrorKind_COMPARE_ERROR_KIND_CONFLICT, active)
	_ = stream.Close(ctx)

	if resp := drop(recorded, true, true); !resp.GetDropped() || resp.GetError() != nil {
		t.Fatalf("confirmed drop: %v", resp)
	}
	if present(recorded) {
		t.Fatal("slot or publication still on the source")
	}
	if orphans, e := mgr.Runs.ListOrphans(ctx, source.ID); e != nil || len(orphans) != 0 {
		t.Fatalf("orphan still recorded: %v %v", orphans, e)
	}
}

func streamSlot(ctx context.Context, t *testing.T, db, slot string) *pgconn.PgConn {
	t.Helper()
	p := lostHistoryParams(db)
	conn, err := pgconn.Connect(ctx, fmt.Sprintf("host=%s port=%s user=%s password=%s dbname=%s sslmode=disable replication=database",
		p[postgres.ParamHost], p[postgres.ParamPort], p[postgres.ParamUser], lostHistoryPassword(), db))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.Close(context.Background()) })
	if err = pglogrepl.StartReplication(ctx, conn, slot, 0, pglogrepl.StartReplicationOptions{
		PluginArgs: []string{"proto_version '1'", "publication_names '" + slot + "'"}}); err != nil {
		t.Fatal(err)
	}
	return conn
}
