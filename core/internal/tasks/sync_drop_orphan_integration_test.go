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
		probe, e := svc.DropOrphan(ctx, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: name})
		if e != nil {
			t.Fatal(e)
		}
		if !confirmed {
			return probe
		}
		resp, e := svc.DropOrphan(ctx, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: name, Confirmed: true,
			ProductionConfirmed: production, SourceRevision: probe.GetSourceRevision()})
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
	stale, err := svc.DropOrphan(ctx, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: recorded, Confirmed: true, ProductionConfirmed: true, SourceRevision: "stale"})
	if err != nil {
		t.Fatal(err)
	}
	refused("confirmed for another revision", stale, v1.CompareErrorKind_COMPARE_ERROR_KIND_CONFLICT, recorded)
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

type orphanFixture struct {
	ctx     context.Context
	conns   *connections.Service
	mgr     *tasks.Manager
	svc     *api.SyncService
	srcDB   string
	otherDB string
	src     *pgx.Conn
	other   *pgx.Conn
}

func newOrphanFixture(t *testing.T, name string, production bool) orphanFixture {
	t.Helper()
	runDisposablePostgres(t, name)
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	t.Cleanup(cancel)
	srcDB, otherDB := createScratchDatabases(t)
	registry, err := engine.NewRegistry(postgres.New(postgres.VariantPostgres))
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(registry, connections.NewFileStore(t.TempDir()), secrets.NewMemory())
	mgr, err := tasks.NewManager(tasks.ManagerConfig{ConfigDir: t.TempDir(), StateDir: t.TempDir(), Logger: quietLogger(),
		DropSyncSlot: func(context.Context, string, string) error { return errors.New("source unreachable") }})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { mgr.Shutdown(false, 0) })
	return orphanFixture{ctx: ctx, conns: conns, mgr: mgr, svc: api.NewSyncService(conns, mgr, quietLogger()),
		srcDB: srcDB, otherDB: otherDB, src: connectScratch(t, srcDB), other: connectScratch(t, otherDB)}
}

func (f orphanFixture) createSource(t *testing.T, db string, production bool) connections.Connection {
	t.Helper()
	password := lostHistoryPassword()
	c, err := f.conns.Create(f.ctx, connections.Connection{Name: "orphan source", EngineID: "postgres", Production: production, Params: lostHistoryParams(db)}, &password)
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func (f orphanFixture) pointAt(t *testing.T, c connections.Connection, db string, production bool) connections.Connection {
	t.Helper()
	c.Params, c.Production = lostHistoryParams(db), production
	updated, err := f.conns.Update(f.ctx, c, nil, false)
	if err != nil {
		t.Fatal(err)
	}
	return updated
}

func createPublication(ctx context.Context, t *testing.T, db *pgx.Conn, name string) {
	t.Helper()
	if _, err := db.Exec(ctx, "CREATE PUBLICATION "+pgx.Identifier{name}.Sanitize()); err != nil {
		t.Fatal(err)
	}
}

func hasPublication(ctx context.Context, t *testing.T, db *pgx.Conn, name string) bool {
	t.Helper()
	var exists bool
	if err := db.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM pg_publication WHERE pubname=$1)`, name).Scan(&exists); err != nil {
		t.Fatal(err)
	}
	return exists
}

func (f orphanFixture) dropOrphan(t *testing.T, req *v1.DropOrphanRequest) *v1.DropOrphanResponse {
	t.Helper()
	resp, err := f.svc.DropOrphan(f.ctx, req)
	if err != nil {
		t.Fatal(err)
	}
	return resp
}

// A saved connection that now points elsewhere must not lose the record of the old source's orphan.
func TestIntegrationDropOrphanKeepsRecordWhenSourceMoved(t *testing.T) {
	f := newOrphanFixture(t, "drop-orphan-moved", false)
	source := f.createSource(t, f.srcDB, false)
	job, err := f.mgr.Jobs.Create(&v1.Job{Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: &v1.SyncSpec{SourceConnectionId: source.ID}}}, fmt.Sprintf("moved_%d", time.Now().UnixNano()))
	if err != nil {
		t.Fatal(err)
	}
	recorded := logical.SlotName(job.GetId())
	if err = f.mgr.Runs.ClaimSyncSlot(f.ctx, job.GetId(), source.ID, recorded); err != nil {
		t.Fatal(err)
	}
	createPublication(f.ctx, t, f.src, recorded)
	if err = f.mgr.DeleteJob(f.ctx, job.GetId()); err != nil {
		t.Fatal(err)
	}
	f.pointAt(t, source, f.otherDB, false)

	probe := f.dropOrphan(t, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: recorded})
	if probe.GetDropped() || probe.GetForgotten() || !probe.GetMissing() || probe.GetSourceRevision() == "" {
		t.Fatalf("probe on the moved connection: %v", probe)
	}
	unbound := f.dropOrphan(t, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: recorded, ForgetMissing: true})
	if unbound.GetForgotten() {
		t.Fatalf("forgot without the probed revision: %v", unbound)
	}
	if orphans, e := f.mgr.Runs.ListOrphans(f.ctx, source.ID); e != nil || len(orphans) != 1 || orphans[0] != recorded {
		t.Fatalf("record lost after the probe: %v %v", orphans, e)
	}

	forgot := f.dropOrphan(t, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: recorded, ForgetMissing: true, SourceRevision: probe.GetSourceRevision()})
	if !forgot.GetForgotten() || forgot.GetDropped() || forgot.GetError() != nil {
		t.Fatalf("explicit forget: %v", forgot)
	}
	if orphans, e := f.mgr.Runs.ListOrphans(f.ctx, source.ID); e != nil || len(orphans) != 0 {
		t.Fatalf("record kept after forgetting: %v %v", orphans, e)
	}
	if !hasPublication(f.ctx, t, f.src, recorded) {
		t.Fatal("forgetting changed the original source")
	}
}

// A confirmation given for one endpoint must not drop on the endpoint the connection points at afterwards.
func TestIntegrationDropOrphanConfirmationFollowsTheConnection(t *testing.T) {
	f := newOrphanFixture(t, "drop-orphan-revision", false)
	source := f.createSource(t, f.srcDB, false)
	name := fmt.Sprintf("queravue_both_%d", time.Now().UnixNano())
	createPublication(f.ctx, t, f.src, name)
	createPublication(f.ctx, t, f.other, name)

	probe := f.dropOrphan(t, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: name})
	if probe.GetError().GetKind() != v1.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED || probe.GetProduction() {
		t.Fatalf("probe: %v", probe)
	}
	source = f.pointAt(t, source, f.otherDB, true)

	moved := f.dropOrphan(t, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: name, Confirmed: true, ProductionConfirmed: true, SourceRevision: probe.GetSourceRevision()})
	if moved.GetDropped() || moved.GetError().GetKind() != v1.CompareErrorKind_COMPARE_ERROR_KIND_CONFLICT {
		t.Fatalf("confirmation for the old endpoint: %v", moved)
	}
	if !hasPublication(f.ctx, t, f.other, name) || !hasPublication(f.ctx, t, f.src, name) {
		t.Fatal("a publication was dropped without a confirmation for its endpoint")
	}

	again := f.dropOrphan(t, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: name})
	confirmed := f.dropOrphan(t, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: name, Confirmed: true, SourceRevision: again.GetSourceRevision()})
	if !confirmed.GetProduction() || confirmed.GetError().GetKind() != v1.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Fatalf("production step on the new endpoint: %v", confirmed)
	}
	done := f.dropOrphan(t, &v1.DropOrphanRequest{SourceConnectionId: source.ID, Name: name, Confirmed: true, ProductionConfirmed: true, SourceRevision: again.GetSourceRevision()})
	if !done.GetDropped() {
		t.Fatalf("drop after reconfirming: %v", done)
	}
	if hasPublication(f.ctx, t, f.other, name) || !hasPublication(f.ctx, t, f.src, name) {
		t.Fatal("the drop did not stay on the confirmed endpoint")
	}
}

// A slot that another database creates after the inspection is not dropped.
func TestIntegrationDropOrphanDropsOnlyWhatItInspected(t *testing.T) {
	f := newOrphanFixture(t, "drop-orphan-scope", false)
	source := f.createSource(t, f.srcDB, false)
	name := fmt.Sprintf("queravue_late_%d", time.Now().UnixNano())
	createPublication(f.ctx, t, f.src, name)

	src, err := logical.OpenConnection(f.ctx, f.conns, source, nil, quietLogger())
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = src.Close(context.Background()) }()
	found, err := src.InspectOrphan(f.ctx, name)
	if err != nil {
		t.Fatal(err)
	}
	if found.Slot || !found.Publication {
		t.Fatalf("inspected state: %+v", found)
	}
	if _, err = f.other.Exec(f.ctx, "SELECT pg_create_logical_replication_slot($1,'pgoutput')", name); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		_, _ = f.other.Exec(context.Background(), "SELECT pg_drop_replication_slot(slot_name) FROM pg_replication_slots WHERE slot_name=$1", name)
	})

	if err = src.DropOrphan(f.ctx, name, found); err != nil {
		t.Fatal(err)
	}
	if err = src.DropOrphan(f.ctx, name, logical.OrphanState{Slot: true}); err != nil {
		t.Fatal(err)
	}
	var otherSlot bool
	if err = f.other.QueryRow(f.ctx, `SELECT EXISTS(SELECT 1 FROM pg_replication_slots WHERE slot_name=$1 AND database=current_database())`, name).Scan(&otherSlot); err != nil {
		t.Fatal(err)
	}
	if !otherSlot {
		t.Fatal("the other database's slot was dropped")
	}
	if hasPublication(f.ctx, t, f.src, name) {
		t.Fatal("the inspected publication is still there")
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
