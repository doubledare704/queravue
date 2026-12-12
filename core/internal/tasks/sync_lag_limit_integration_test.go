//go:build integration

package tasks_test

import (
	"context"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/syncpg"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

func TestIntegrationSyncLagLimitStopsBlockedTarget(t *testing.T) {
	runDisposablePostgres(t, "lag-limit")
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Minute)
	defer cancel()
	srcDB, dstDB := createScratchDatabases(t)
	src, dst := connectScratch(t, srcDB), connectScratch(t, dstDB)
	for _, c := range []*pgx.Conn{src, dst} {
		if _, err := c.Exec(ctx, "CREATE TABLE items (id int PRIMARY KEY, value text)"); err != nil {
			t.Fatal(err)
		}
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
	sourceConn, targetConn := makeConn("lag source", srcDB), makeConn("lag target", dstDB)
	notifications := make(syncNotifications, 16)
	state := t.TempDir()
	mgr, err := tasks.NewManager(tasks.ManagerConfig{DropSyncSlot: func(c context.Context, sourceID, handle string) error {
		return syncpg.DropSlot(c, conns, sourceID, handle, quietLogger())
	}, ConfigDir: t.TempDir(), StateDir: state, Logger: quietLogger(), Clock: taskstest.NewFakeClock(time.Now()), Sink: notifications,
		Runners: tasks.DefaultRunners(tasks.RunnerDeps{Connections: conns, StateDir: state})})
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 0)
	if err = mgr.Start(ctx); err != nil {
		t.Fatal(err)
	}
	const limit = time.Minute
	spec := &v1.SyncSpec{SourceConnectionId: sourceConn.ID, TargetConnectionId: targetConn.ID, InitialCopy: v1.InitialCopyMode_INITIAL_COPY_MODE_COPY,
		AllowUnboundedWal: true, LagLimitSeconds: uint32(limit / time.Second), Tables: []*v1.TablePair{{Source: &v1.TableRef{Schema: "public", Table: "items"}}}}
	definition := &v1.Job{Name: "lag limit", Enabled: true, Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: spec}}
	if e := tasks.GateJob(ctx, mgr.Registry, definition, true, time.Now()); e != nil {
		t.Fatal(e)
	}
	job, err := mgr.Jobs.Create(definition, "lag-limit")
	if err != nil {
		t.Fatal(err)
	}
	lastRun := func() (tasks.Run, bool) {
		runs, _, e := mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 1})
		if e != nil {
			t.Fatal(e)
		}
		if len(runs) == 0 {
			return tasks.Run{}, false
		}
		return runs[0], true
	}
	wait := func(label string, within time.Duration, check func() bool) {
		t.Helper()
		until := time.Now().Add(within)
		for !check() {
			if time.Now().After(until) {
				run, _ := lastRun()
				t.Fatalf("timeout waiting for %s: %+v", label, run)
			}
			time.Sleep(100 * time.Millisecond)
		}
	}

	mgr.Scheduler.Tick(ctx)
	wait("streaming", time.Minute, func() bool {
		s, e := mgr.SyncStatus(ctx, job.GetId())
		return e == nil && s.GetPhase() == v1.SyncPhase_SYNC_PHASE_STREAMING
	})

	blocker, err := connectScratch(t, dstDB).Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = blocker.Rollback(context.WithoutCancel(ctx)) }()
	if _, err = blocker.Exec(ctx, "LOCK TABLE items IN ACCESS EXCLUSIVE MODE"); err != nil {
		t.Fatal(err)
	}
	if _, err = src.Exec(ctx, "INSERT INTO items VALUES (1,'blocked')"); err != nil {
		t.Fatal(err)
	}
	committed := time.Now()
	wait("lag guard stop", limit+time.Minute, func() bool {
		run, ok := lastRun()
		return ok && run.Status == tasks.StatusNeedsAttention
	})
	stoppedAfter := time.Since(committed)
	if run, _ := lastRun(); run.Reason != "lag_limit" {
		t.Fatalf("run: %+v", run)
	}
	if stoppedAfter < limit {
		t.Fatalf("stopped after %v, before the %v limit", stoppedAfter, limit)
	}
	select {
	case n := <-notifications:
		if n.Status != tasks.StatusNeedsAttention || n.JobID != job.GetId() {
			t.Fatalf("lag notification: %+v", n)
		}
	case <-time.After(30 * time.Second):
		t.Fatalf("no lag notification for job %s within 30s", job.GetId())
	case <-ctx.Done():
		t.Fatalf("no lag notification for job %s: %v", job.GetId(), ctx.Err())
	}
}
