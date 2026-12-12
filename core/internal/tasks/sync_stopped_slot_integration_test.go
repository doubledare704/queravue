//go:build integration

package tasks_test

import (
	"context"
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
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

const stoppedSlotLimit = 16 << 20

// The source has no max_slot_wal_keep_size, so only the job's own limit bounds the slot.
func TestIntegrationStoppedSyncSlotHoldsWAL(t *testing.T) {
	runDisposablePostgres(t, "stopped-slot")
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
	sourceConn, targetConn := makeConn("slot source", srcDB), makeConn("slot target", dstDB)
	clock := taskstest.NewFakeClock(time.Now())
	notifications := make(syncNotifications, 16)
	state := t.TempDir()
	mgr, err := tasks.NewManager(tasks.ManagerConfig{DropSyncSlot: func(c context.Context, sourceID, handle string) error {
		return syncpg.DropSlot(c, conns, sourceID, handle, quietLogger())
	}, ConfigDir: t.TempDir(), StateDir: state, Logger: quietLogger(), Clock: clock, Sink: notifications,
		Runners: tasks.DefaultRunners(tasks.RunnerDeps{Connections: conns, StateDir: state})})
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 0)
	if err = mgr.Start(ctx); err != nil {
		t.Fatal(err)
	}
	spec := &v1.SyncSpec{SourceConnectionId: sourceConn.ID, TargetConnectionId: targetConn.ID, InitialCopy: v1.InitialCopyMode_INITIAL_COPY_MODE_RECONCILE,
		ReplayDeletes: true, RetainedBytesLimit: stoppedSlotLimit, Tables: []*v1.TablePair{{Source: &v1.TableRef{Schema: "public", Table: "items"}}}}
	definition := &v1.Job{Name: "stopped slot", Enabled: true, Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: spec}}
	if e := tasks.GateJob(ctx, mgr.Registry, definition, true, time.Now()); e != nil {
		t.Fatal(e)
	}
	job, err := mgr.Jobs.Create(definition, "stopped-slot")
	if err != nil {
		t.Fatal(err)
	}
	slot := logical.SlotName(job.GetId())
	wait := func(label string, check func() bool) {
		t.Helper()
		until := time.Now().Add(60 * time.Second)
		for !check() {
			if time.Now().After(until) {
				runs, _, _ := mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 5})
				t.Fatalf("timeout waiting for %s: %+v", label, runs)
			}
			time.Sleep(50 * time.Millisecond)
		}
	}
	status := func() *v1.GetSyncStatusResponse {
		t.Helper()
		s, e := mgr.SyncStatus(ctx, job.GetId())
		if e != nil {
			t.Fatal(e)
		}
		return s
	}
	lastRun := func() tasks.Run {
		t.Helper()
		runs, _, e := mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 1})
		if e != nil || len(runs) == 0 {
			t.Fatalf("runs: %v %v", runs, e)
		}
		return runs[0]
	}
	slotExists := func() bool {
		var n int
		if e := src.QueryRow(ctx, "SELECT count(*) FROM pg_replication_slots WHERE slot_name=$1", slot).Scan(&n); e != nil {
			t.Fatal(e)
		}
		return n == 1
	}
	writeWAL := func(conn *pgx.Conn) {
		t.Helper()
		for _, stmt := range []string{"CREATE TABLE IF NOT EXISTS noise (id int, payload text)",
			"INSERT INTO noise SELECT g, repeat(md5(g::text), 10) FROM generate_series(1,60000) g", "SELECT pg_switch_wal()"} {
			if _, e := conn.Exec(ctx, stmt); e != nil {
				t.Fatal(e)
			}
		}
	}

	mgr.Scheduler.Tick(ctx)
	wait("unbounded WAL refusal", func() bool { return status().GetPhase() == v1.SyncPhase_SYNC_PHASE_NEEDS_ATTENTION })
	if run := lastRun(); run.Reason != "unbounded_wal" {
		t.Fatalf("run: %+v", run)
	}
	if slotExists() {
		t.Fatal("the job created a slot before the user accepted unbounded WAL")
	}
	<-notifications

	accepted, _ := mgr.Jobs.Get(job.GetId())
	accepted.Enabled, accepted.GetSync().AllowUnboundedWal = true, true
	if e := tasks.GateJob(ctx, mgr.Registry, accepted, true, time.Now()); e != nil {
		t.Fatal(e)
	}
	if _, err = mgr.Jobs.Mutate(job.GetId(), func(j *v1.Job) error {
		j.Enabled, j.GetSync().AllowUnboundedWal, j.Pin = true, true, accepted.GetPin()
		return nil
	}); err != nil {
		t.Fatal(err)
	}
	mgr.Scheduler.Kick()
	mgr.Scheduler.Tick(ctx)
	wait("streaming", func() bool { return status().GetPhase() == v1.SyncPhase_SYNC_PHASE_STREAMING })

	// An open write transaction keeps the slot's restart_lsn in place while WAL grows.
	hold, err := connectScratch(t, srcDB).Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, err = hold.Exec(ctx, "INSERT INTO items VALUES (100,'held')"); err != nil {
		t.Fatal(err)
	}
	writer := connectScratch(t, srcDB)
	wait("guard stop", func() bool {
		if lastRun().Status == tasks.StatusNeedsAttention {
			return true
		}
		writeWAL(writer)
		return false
	})
	if run := lastRun(); run.Reason != "retained_wal_limit" {
		t.Fatalf("run: %+v", run)
	}
	if err = hold.Rollback(ctx); err != nil {
		t.Fatal(err)
	}
	wait("paused job", func() bool { got, _ := mgr.Jobs.Get(job.GetId()); return !got.GetEnabled() })
	if n := <-notifications; n.Status != tasks.StatusNeedsAttention {
		t.Fatalf("guard notification: %+v", n)
	}

	stopped := status()
	if !stopped.GetHoldsSlot() || stopped.GetRetainedUnknown() || stopped.GetRetainedBytes() <= stoppedSlotLimit || stopped.GetRetainedReadAt() == nil {
		t.Fatalf("stopped status: %v", stopped)
	}
	mgr.RemindStoppedSlots(ctx)
	select {
	case n := <-notifications:
		t.Fatalf("reminded right after the guard stop: %+v", n)
	default:
	}

	for i := 0; i < 3; i++ {
		writeWAL(writer)
	}
	clock.Advance(time.Hour)
	mgr.RemindStoppedSlots(ctx)
	select {
	case n := <-notifications:
		if !strings.Contains(n.Title, "slot still holds WAL") || n.JobID != job.GetId() {
			t.Fatalf("reminder: %+v", n)
		}
	default:
		t.Fatal("missing reminder after the slot grew by a limit")
	}
	if grown := status(); grown.GetRetainedBytes() < stopped.GetRetainedBytes()+stoppedSlotLimit {
		t.Fatalf("retained WAL did not grow: %d then %d", stopped.GetRetainedBytes(), grown.GetRetainedBytes())
	}

	resp, err := api.NewSyncService(conns, mgr, nil).DropSlot(ctx, &v1.DropSlotRequest{JobId: job.GetId(), Confirmed: true})
	if err != nil || !resp.GetDropped() {
		t.Fatalf("drop slot: %v %v", resp, err)
	}
	if slotExists() {
		t.Fatal("slot still on the source after Drop slot")
	}
	if after := status(); after.GetHoldsSlot() || after.GetRetainedBytes() != 0 {
		t.Fatalf("status after drop: %v", after)
	}
}
