//go:build integration

package tasks_test

import (
	"context"
	"fmt"
	"strings"
	"testing"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

func TestIntegrationPostgresCompareDrift(t *testing.T) {
	eng := postgres.New(postgres.VariantPostgres)
	baseParams := map[string]string{
		postgres.ParamHost: envOr("PG_HOST", "127.0.0.1"), postgres.ParamPort: envOr("PG_PORT", "5432"),
		postgres.ParamUser: envOr("PG_USER", "queravue"), postgres.ParamDatabase: envOr("PG_DB", "queravue"),
		postgres.ParamSSLMode: "disable",
	}
	password := envOr("PG_PASSWORD", "queravue")
	ctx := context.Background()
	adminConn, err := eng.Connect(ctx, engine.Config{EngineID: postgres.IDPostgres, Params: baseParams}, engine.NewSecret(password))
	if err != nil {
		t.Fatalf("connect admin: %v", err)
	}
	t.Cleanup(func() { _ = adminConn.Close() })

	srcDB := "qv_cmp_src"
	tgtDB := "qv_cmp_tgt"
	execPG := func(c engine.Conn, stmts ...string) {
		ex, _ := engine.As[engine.Executor](c)
		for _, s := range stmts {
			if _, err := ex.Execute(ctx, engine.Statement{SQL: s}, discardSink{}); err != nil {
				t.Fatalf("pg exec %q: %v", s, err)
			}
		}
	}
	execPG(adminConn, "DROP DATABASE IF EXISTS "+srcDB, "DROP DATABASE IF EXISTS "+tgtDB, "CREATE DATABASE "+srcDB, "CREATE DATABASE "+tgtDB)
	t.Cleanup(func() {
		execPG(adminConn, "DROP DATABASE IF EXISTS "+srcDB, "DROP DATABASE IF EXISTS "+tgtDB)
	})

	openDB := func(db string) engine.Conn {
		p := map[string]string{
			postgres.ParamHost: baseParams[postgres.ParamHost], postgres.ParamPort: baseParams[postgres.ParamPort],
			postgres.ParamUser: baseParams[postgres.ParamUser], postgres.ParamDatabase: db, postgres.ParamSSLMode: "disable",
		}
		c, err := eng.Connect(ctx, engine.Config{EngineID: postgres.IDPostgres, Params: p}, engine.NewSecret(password))
		if err != nil {
			t.Fatalf("connect %s: %v", db, err)
		}
		return c
	}
	for _, db := range []string{srcDB, tgtDB} {
		c := openDB(db)
		execPG(c,
			"CREATE TABLE items (id int PRIMARY KEY, name text NOT NULL)",
			"INSERT INTO items VALUES (1, 'one'), (2, 'two')",
		)
		_ = c.Close()
	}

	dir := t.TempDir()
	reg, err := engine.NewRegistry(eng)
	if err != nil {
		t.Fatal(err)
	}
	connSvc := connections.NewService(reg, connections.NewFileStore(dir), secrets.NewMemory())
	makeConn := func(name, db string) connections.Connection {
		p := map[string]string{
			postgres.ParamHost: baseParams[postgres.ParamHost], postgres.ParamPort: baseParams[postgres.ParamPort],
			postgres.ParamUser: baseParams[postgres.ParamUser], postgres.ParamDatabase: db, postgres.ParamSSLMode: "disable",
		}
		c, err := connSvc.Create(ctx, connections.Connection{Name: name, EngineID: postgres.IDPostgres, Params: p}, &password)
		if err != nil {
			t.Fatal(err)
		}
		return c
	}
	srcConn := makeConn("pg-src-scratch", srcDB)
	tgtConn := makeConn("pg-tgt-scratch", tgtDB)

	sink := &compareSink{}
	clock := taskstest.NewFakeClock(epoch)
	stateDir := t.TempDir()
	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(), StateDir: stateDir, Clock: clock, Sink: sink, Logger: quietLogger(),
		Runners: tasks.DefaultRunners(tasks.RunnerDeps{Connections: connSvc, Roots: tasks.NewOutputRoots(dir, dir), StateDir: stateDir}),
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { mgr.Shutdown(false, 0) })

	job, err := mgr.Jobs.Create(&queravuev1.Job{
		Name: "pg-drift", Enabled: true, Kind: queravuev1.JobKind_JOB_KIND_COMPARE,
		Triggers: []*queravuev1.Trigger{{Id: "t1", Enabled: true, Schedule: &queravuev1.Trigger_Interval{
			Interval: &queravuev1.IntervalSchedule{EverySeconds: 60, Anchor: timestamppb.New(epoch)},
		}}},
		Policy: &queravuev1.JobPolicy{Retry: &queravuev1.RetryPolicy{MaxAttempts: 1}},
		Spec: &queravuev1.Job_Compare{Compare: &queravuev1.CompareSpec{
			SourceConnectionId: srcConn.ID, TargetConnectionId: tgtConn.ID,
			Schema: true, Data: true, NotifyOnDrift: true, DriftThreshold: 0,
			Pairs: []*queravuev1.TablePair{{
				Source: &queravuev1.TableRef{Schema: "public", Table: "items"},
				Target: &queravuev1.TableRef{Schema: "public", Table: "items"},
			}},
		}},
	}, "pg-drift")
	if err != nil {
		t.Fatal(err)
	}

	mgr.Scheduler.Tick(ctx)
	clock.Advance(time.Minute)
	mgr.Scheduler.Tick(ctx)
	waitRunCount(t, mgr, job.GetId(), tasks.StatusSucceeded, 1)
	if len(sink.list()) != 0 {
		t.Fatalf("expected 0 notifications on identical DBs, got %d", len(sink.list()))
	}

	const canary = "CANARY_PG_ROW_3141"
	sc := openDB(srcDB)
	execPG(sc,
		"ALTER TABLE items ADD COLUMN note text",
		fmt.Sprintf("UPDATE items SET name = '%s' WHERE id = 1", canary),
		"DELETE FROM items WHERE id = 2",
		"INSERT INTO items (id, name, note) VALUES (3, 'three', 'n')",
	)
	_ = sc.Close()

	if _, err := mgr.Jobs.Mutate(job.GetId(), func(j *queravuev1.Job) error {
		j.GetCompare().Pairs[0].IgnoredColumns = []string{"note"}
		return nil
	}); err != nil {
		t.Fatal(err)
	}

	clock.Advance(time.Minute)
	mgr.Scheduler.Tick(ctx)
	waitRunCount(t, mgr, job.GetId(), tasks.StatusSucceeded, 2)
	runs, _, _ := mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 10})
	if runs[0].Summary.Rows != 4 || runs[0].Summary.Statements != 1 {
		t.Fatalf("summary = %+v, want Rows=4 Statements=1", runs[0].Summary)
	}
	notifs := sink.list()
	if len(notifs) != 1 || !strings.Contains(notifs[0].Title, "pg-src-scratch") || !strings.Contains(notifs[0].Title, "pg-tgt-scratch") {
		t.Fatalf("notifications = %+v", notifs)
	}
	if strings.Contains(notifs[0].Title+notifs[0].Detail, canary) {
		t.Fatalf("canary leaked into notification: %+v", notifs[0])
	}

	if _, err := mgr.Jobs.Mutate(job.GetId(), func(j *queravuev1.Job) error {
		j.GetCompare().DriftThreshold = 4
		return nil
	}); err != nil {
		t.Fatal(err)
	}
	clock.Advance(time.Minute)
	mgr.Scheduler.Tick(ctx)
	waitRunCount(t, mgr, job.GetId(), tasks.StatusSucceeded, 3)
	if len(sink.list()) != 1 {
		t.Fatalf("expected no new notification below threshold, got %d", len(sink.list()))
	}
}
