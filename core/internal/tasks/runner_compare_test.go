package tasks_test

import (
	"bytes"
	"context"
	"fmt"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/mongo"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

type compareSink struct {
	mu    sync.Mutex
	items []tasks.Notification
}

func (s *compareSink) Emit(_ context.Context, _ *queravuev1.Job, n tasks.Notification) {
	s.mu.Lock()
	s.items = append(s.items, n)
	s.mu.Unlock()
}

func (s *compareSink) list() []tasks.Notification {
	s.mu.Lock()
	defer s.mu.Unlock()
	return append([]tasks.Notification(nil), s.items...)
}

func newSQLitePairFixture(t *testing.T) (connSvc *connections.Service, srcID, tgtID, srcPath, tgtPath string) {
	t.Helper()
	dir := t.TempDir()
	srcPath = filepath.Join(dir, "src.db")
	tgtPath = filepath.Join(dir, "tgt.db")
	seed := func(path string) {
		cfg := engine.Config{EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: path, sqlite.ParamCreateIfMissing: "true"}}
		conn, err := sqlite.New().Connect(context.Background(), cfg, engine.Secret{})
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = conn.Close() }()
		execSQLite(t, conn,
			"CREATE TABLE items (id integer PRIMARY KEY, name text, qty integer)",
			"INSERT INTO items VALUES (1, 'alpha', 10), (2, 'beta', 20)",
		)
	}
	seed(srcPath)
	seed(tgtPath)

	reg, err := engine.NewRegistry(sqlite.New())
	if err != nil {
		t.Fatal(err)
	}
	connSvc = connections.NewService(reg, connections.NewFileStore(dir), secrets.NewMemory())
	src, err := connSvc.Create(context.Background(), connections.Connection{
		Name: "src-sqlite", EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: srcPath},
	}, nil)
	if err != nil {
		t.Fatal(err)
	}
	tgt, err := connSvc.Create(context.Background(), connections.Connection{
		Name: "tgt-sqlite", EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: tgtPath},
	}, nil)
	if err != nil {
		t.Fatal(err)
	}
	return connSvc, src.ID, tgt.ID, srcPath, tgtPath
}

func execSQLite(t *testing.T, conn engine.Conn, stmts ...string) {
	t.Helper()
	ex, _ := engine.As[engine.Executor](conn)
	for _, s := range stmts {
		if _, err := ex.Execute(context.Background(), engine.Statement{SQL: s}, discardSink{}); err != nil {
			t.Fatalf("exec %q: %v", s, err)
		}
	}
}

func execSQLitePath(t *testing.T, path string, stmts ...string) {
	t.Helper()
	cfg := engine.Config{EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: path}}
	conn, err := sqlite.New().Connect(context.Background(), cfg, engine.Secret{})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()
	execSQLite(t, conn, stmts...)
}

func TestCompareValidate(t *testing.T) {
	dir := t.TempDir()
	reg, err := engine.NewRegistry(sqlite.New(), mongo.New(mongo.VariantMongoDB))
	if err != nil {
		t.Fatal(err)
	}
	connSvc := connections.NewService(reg, connections.NewFileStore(dir), secrets.NewMemory())
	sq1, err := connSvc.Create(context.Background(), connections.Connection{
		Name: "sq1", EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: filepath.Join(dir, "a.db")},
	}, nil)
	if err != nil {
		t.Fatal(err)
	}
	sq2, err := connSvc.Create(context.Background(), connections.Connection{
		Name: "sq2", EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: filepath.Join(dir, "b.db")},
	}, nil)
	if err != nil {
		t.Fatal(err)
	}
	mg, err := connSvc.Create(context.Background(), connections.Connection{
		Name: "mg", EngineID: mongo.ID, Params: map[string]string{mongo.ParamHosts: "127.0.0.1:27017"},
	}, nil)
	if err != nil {
		t.Fatal(err)
	}

	taskReg := tasks.NewRegistry()
	for _, r := range tasks.DefaultRunners(tasks.RunnerDeps{Connections: connSvc, Roots: tasks.NewOutputRoots(dir, dir), StateDir: dir}) {
		if err := taskReg.Register(r); err != nil {
			t.Fatal(err)
		}
	}

	pair := []*queravuev1.TablePair{{
		Source: &queravuev1.TableRef{Table: "items"},
		Target: &queravuev1.TableRef{Table: "items"},
	}}
	manyPairs := make([]*queravuev1.TablePair, 201)
	for i := range manyPairs {
		manyPairs[i] = pair[0]
	}

	diffPair := []*queravuev1.TablePair{{
		Source: &queravuev1.TableRef{Table: "orders"},
		Target: &queravuev1.TableRef{Table: "orders_archive"},
	}}
	successRule := []*queravuev1.NotifyRule{{
		ChannelId: "desktop",
		Events:    []queravuev1.NotifyEvent{queravuev1.NotifyEvent_NOTIFY_EVENT_SUCCESS},
	}}
	failureRule := []*queravuev1.NotifyRule{{
		ChannelId: "desktop",
		Events:    []queravuev1.NotifyEvent{queravuev1.NotifyEvent_NOTIFY_EVENT_FAILURE},
	}}

	cases := []struct {
		name   string
		spec   *queravuev1.CompareSpec
		notify []*queravuev1.NotifyRule
		want   bool
	}{
		{"neither schema nor data", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq2.ID}, nil, false},
		{"data without pairs", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq2.ID, Data: true}, nil, false},
		{"too many pairs", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq2.ID, Data: true, Pairs: manyPairs}, nil, false},
		{"pair missing table", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq2.ID, Data: true, Pairs: []*queravuev1.TablePair{{Source: &queravuev1.TableRef{Table: "items"}}}}, nil, false},
		{"same connection and empty db schema", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq1.ID, Schema: true}, nil, false},
		{"same connection and matching db schema", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq1.ID, SourceDatabase: "Main", TargetDatabase: "main", Schema: true}, nil, false},
		{"same connection different db schema", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq1.ID, SourceDatabase: "db1", TargetDatabase: "db2", Schema: true}, nil, true},
		{"same connection same table data", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq1.ID, Data: true, Pairs: pair}, nil, false},
		{"same connection different table data", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq1.ID, Data: true, Pairs: diffPair}, nil, true},
		{"missing connection", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: "missing", Schema: true}, nil, false},
		{"schema across families", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: mg.ID, Schema: true}, nil, false},
		{"data SQL vs mongo", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: mg.ID, Data: true, Pairs: pair}, nil, false},
		{"notify_on_drift without rules", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq2.ID, Schema: true, NotifyOnDrift: true}, nil, false},
		{"notify_on_drift with failure rule only", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq2.ID, Schema: true, NotifyOnDrift: true}, failureRule, false},
		{"notify_on_drift with success rule", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq2.ID, Schema: true, NotifyOnDrift: true}, successRule, true},
		{"valid schema and data", &queravuev1.CompareSpec{SourceConnectionId: sq1.ID, TargetConnectionId: sq2.ID, Schema: true, Data: true, Pairs: pair}, nil, true},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			job := &queravuev1.Job{
				Name:   "cmp",
				Kind:   queravuev1.JobKind_JOB_KIND_COMPARE,
				Notify: tc.notify,
				Spec:   &queravuev1.Job_Compare{Compare: tc.spec},
			}
			errs := tasks.ValidateDefinition(context.Background(), job, taskReg)
			if got := len(errs) == 0; got != tc.want {
				t.Fatalf("valid=%v (errs=%v), want %v", got, errs, tc.want)
			}
		})
	}

	t.Run("data compare without stateDir", func(t *testing.T) {
		noStateReg := tasks.NewRegistry()
		for _, r := range tasks.DefaultRunners(tasks.RunnerDeps{Connections: connSvc, Roots: tasks.NewOutputRoots(dir, dir)}) {
			if err := noStateReg.Register(r); err != nil {
				t.Fatal(err)
			}
		}
		job := &queravuev1.Job{
			Name: "cmp",
			Kind: queravuev1.JobKind_JOB_KIND_COMPARE,
			Spec: &queravuev1.Job_Compare{Compare: &queravuev1.CompareSpec{
				SourceConnectionId: sq1.ID, TargetConnectionId: sq2.ID, Data: true, Pairs: pair,
			}},
		}
		if errs := tasks.ValidateDefinition(context.Background(), job, noStateReg); len(errs) == 0 {
			t.Fatal("expected validation error when StateDir is empty")
		}
	})
}

func TestCompareSameConnectionDifferentTablesSQLite(t *testing.T) {
	connSvc, srcID, _, srcPath, _ := newSQLitePairFixture(t)
	execSQLitePath(t, srcPath,
		"CREATE TABLE items_archive (id integer PRIMARY KEY, name text, qty integer)",
		"INSERT INTO items_archive VALUES (1, 'alpha', 10), (2, 'changed', 20)",
	)
	runner := tasks.NewCompareRunner(tasks.RunnerDeps{Connections: connSvc, StateDir: t.TempDir()})
	res, err := runner.Run(context.Background(), tasks.Job{
		ID: "same-conn", Name: "same-conn", Kind: tasks.KindCompare,
		Spec: &queravuev1.CompareSpec{
			SourceConnectionId: srcID, TargetConnectionId: srcID, Data: true,
			Pairs: []*queravuev1.TablePair{{
				Source: &queravuev1.TableRef{Table: "items"},
				Target: &queravuev1.TableRef{Table: "items_archive"},
			}},
		},
	}, &tasks.RunEnv{RunID: "r1", Attempt: 1, Log: &captureLog{}, Clock: taskstest.NewFakeClock(epoch)})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if res.Summary.Rows != 1 {
		t.Fatalf("Summary.Rows = %d, want 1", res.Summary.Rows)
	}
}

func TestCompareScheduledDriftSQLite(t *testing.T) {
	connSvc, srcID, tgtID, srcPath, _ := newSQLitePairFixture(t)
	sink := &compareSink{}
	clock := taskstest.NewFakeClock(epoch)
	stateDir := t.TempDir()
	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(), StateDir: stateDir, Clock: clock, Sink: sink, Logger: quietLogger(),
		Runners: tasks.DefaultRunners(tasks.RunnerDeps{Connections: connSvc, Roots: tasks.NewOutputRoots(t.TempDir(), t.TempDir()), StateDir: stateDir}),
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { mgr.Shutdown(false, 0) })

	job, err := mgr.Jobs.Create(&queravuev1.Job{
		Name: "sqlite-drift", Enabled: true, Kind: queravuev1.JobKind_JOB_KIND_COMPARE,
		Triggers: []*queravuev1.Trigger{{Id: "t1", Enabled: true, Schedule: &queravuev1.Trigger_Interval{
			Interval: &queravuev1.IntervalSchedule{EverySeconds: 60, Anchor: timestamppb.New(epoch)},
		}}},
		Policy: &queravuev1.JobPolicy{Retry: &queravuev1.RetryPolicy{MaxAttempts: 1}},
		Spec: &queravuev1.Job_Compare{Compare: &queravuev1.CompareSpec{
			SourceConnectionId: srcID, TargetConnectionId: tgtID,
			Schema: true, Data: true, NotifyOnDrift: true, DriftThreshold: 0,
			Pairs: []*queravuev1.TablePair{{
				Source: &queravuev1.TableRef{Table: "items"},
				Target: &queravuev1.TableRef{Table: "items"},
			}},
		}},
	}, "sqlite-drift")
	if err != nil {
		t.Fatal(err)
	}

	ctx := context.Background()
	mgr.Scheduler.Tick(ctx)
	clock.Advance(time.Minute)
	mgr.Scheduler.Tick(ctx)
	waitRunCount(t, mgr, job.GetId(), tasks.StatusSucceeded, 1)
	if got := len(sink.list()); got != 0 {
		t.Fatalf("expected 0 notifications on identical DBs, got %d", got)
	}
	runs, _, _ := mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 10})
	if runs[0].Summary.Rows != 0 {
		t.Fatalf("expected 0 diffs, got %d", runs[0].Summary.Rows)
	}

	// Mutate source: 1 schema diff (add column) + 3 data diffs (1 insert, 1 update, 1 delete).
	const canary = "CANARY_SQLITE_ROW_9182"
	execSQLitePath(t, srcPath,
		"ALTER TABLE items ADD COLUMN note text",
		fmt.Sprintf("UPDATE items SET name = '%s' WHERE id = 1", canary),
		"DELETE FROM items WHERE id = 2",
		"INSERT INTO items (id, name, qty, note) VALUES (3, 'gamma', 30, 'new')",
	)
	// Ignore the newly added column in the data pair so columns match and we test row diffs + schema diff together.
	if _, err := mgr.Jobs.Mutate(job.GetId(), func(j *queravuev1.Job) error {
		j.GetCompare().Pairs[0].IgnoredColumns = []string{"note"}
		return nil
	}); err != nil {
		t.Fatal(err)
	}

	clock.Advance(time.Minute)
	mgr.Scheduler.Tick(ctx)
	waitRunCount(t, mgr, job.GetId(), tasks.StatusSucceeded, 2)
	runs, _, _ = mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 10})
	if runs[0].Summary.Rows != 4 || runs[0].Summary.Statements != 1 {
		t.Fatalf("summary = %+v, want Rows=4 Statements=1", runs[0].Summary)
	}
	notifs := sink.list()
	if len(notifs) != 1 {
		t.Fatalf("notifications = %d, want 1", len(notifs))
	}
	if !strings.Contains(notifs[0].Title, "src-sqlite") || !strings.Contains(notifs[0].Title, "tgt-sqlite") {
		t.Fatalf("title = %q, want both connection names", notifs[0].Title)
	}
	if strings.Contains(notifs[0].Title+notifs[0].Detail, canary) {
		t.Fatalf("canary leaked into notification: %+v", notifs[0])
	}
	lines, _ := mgr.Runs.Lines(ctx, runs[0].ID, 0, 100)
	var logText strings.Builder
	for _, l := range lines {
		logText.WriteString(l.Message)
		logText.WriteByte('\n')
	}
	if strings.Contains(logText.String(), canary) {
		t.Fatalf("canary leaked into run logs: %s", logText.String())
	}
	if !strings.Contains(logText.String(), "only_source=1 only_target=1 changed=1") {
		t.Fatalf("expected counts in run log, got: %s", logText.String())
	}

	// Below-threshold stays quiet.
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
		t.Fatalf("expected no new notification below threshold, got %d total", len(sink.list()))
	}
}

func TestCompareDualConnectionSerialization(t *testing.T) {
	var inFlight atomic.Int32
	var maxInFlight atomic.Int32
	started := make(chan string, 4)
	release := make(chan struct{})

	record := func(name string) {
		cur := inFlight.Add(1)
		for {
			prev := maxInFlight.Load()
			if cur <= prev || maxInFlight.CompareAndSwap(prev, cur) {
				break
			}
		}
		started <- name
		<-release
		inFlight.Add(-1)
	}

	cmpRunner := &taskstest.FakeRunner{
		KindValue: tasks.KindCompare,
		Func: func(_ context.Context, j tasks.Job, _ *tasks.RunEnv) (tasks.RunResult, error) {
			record(j.Name)
			return tasks.RunResult{}, nil
		},
	}
	syncRunner := &taskstest.FakeRunner{
		KindValue: tasks.KindSync,
		Func: func(ctx context.Context, j tasks.Job, _ *tasks.RunEnv) (tasks.RunResult, error) {
			started <- j.Name
			<-ctx.Done()
			return tasks.RunResult{}, ctx.Err()
		},
	}

	clock := taskstest.NewFakeClock(epoch)
	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(), StateDir: t.TempDir(), Clock: clock, Logger: quietLogger(),
		Runners:   []tasks.Runner{cmpRunner, syncRunner},
		Scheduler: tasks.SchedulerConfig{MaxConcurrent: 4},
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { mgr.Shutdown(false, 0) })

	c1, err := mgr.Jobs.Create(&queravuev1.Job{
		Name: "cmp-1", Enabled: true, Kind: queravuev1.JobKind_JOB_KIND_COMPARE,
		Spec: &queravuev1.Job_Compare{Compare: &queravuev1.CompareSpec{SourceConnectionId: "A", TargetConnectionId: "B", Schema: true}},
	}, "cmp-1")
	if err != nil {
		t.Fatal(err)
	}
	c2, err := mgr.Jobs.Create(&queravuev1.Job{
		Name: "cmp-2", Enabled: true, Kind: queravuev1.JobKind_JOB_KIND_COMPARE,
		Spec: &queravuev1.Job_Compare{Compare: &queravuev1.CompareSpec{SourceConnectionId: "C", TargetConnectionId: "B", Schema: true}},
	}, "cmp-2")
	if err != nil {
		t.Fatal(err)
	}

	ctx := context.Background()
	if _, err := mgr.Scheduler.RunNow(ctx, c1.GetId()); err != nil {
		t.Fatal(err)
	}
	if _, err := mgr.Scheduler.RunNow(ctx, c2.GetId()); err != nil {
		t.Fatal(err)
	}
	if got := <-started; got != "cmp-1" {
		t.Fatalf("first started = %q, want cmp-1", got)
	}
	select {
	case second := <-started:
		t.Fatalf("cmp-2 overlapped with cmp-1: %q", second)
	case <-time.After(50 * time.Millisecond):
	}
	close(release)
	if got := <-started; got != "cmp-2" {
		t.Fatalf("second started = %q, want cmp-2", got)
	}
	waitRunCount(t, mgr, c1.GetId(), tasks.StatusSucceeded, 1)
	waitRunCount(t, mgr, c2.GetId(), tasks.StatusSucceeded, 1)
	if maxInFlight.Load() != 1 {
		t.Fatalf("max concurrent = %d, want 1", maxInFlight.Load())
	}

	// Now verify a SYNC and a COMPARE sharing connection "B" do not overlap.
	syncJob, err := mgr.Jobs.Create(&queravuev1.Job{
		Name: "sync-1", Enabled: true, Kind: queravuev1.JobKind_JOB_KIND_SYNC,
		Spec: &queravuev1.Job_Sync{Sync: &queravuev1.SyncSpec{SourceConnectionId: "B", TargetConnectionId: "D"}},
	}, "sync-1")
	if err != nil {
		t.Fatal(err)
	}
	mgr.Scheduler.Tick(ctx)
	if got := <-started; got != "sync-1" {
		t.Fatalf("expected sync-1 to start, got %q", got)
	}
	if _, err := mgr.Scheduler.RunNow(ctx, c1.GetId()); err != nil {
		t.Fatal(err)
	}
	select {
	case overlap := <-started:
		t.Fatalf("compare overlapped with sync on shared connection B: %q", overlap)
	case <-time.After(50 * time.Millisecond):
	}
	quiesceCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	relSync, err := mgr.Scheduler.QuiesceJob(quiesceCtx, syncJob.GetId())
	if err != nil {
		t.Fatal(err)
	}
	defer relSync()
	mgr.Scheduler.Tick(ctx)
	if got := <-started; got != "cmp-1" {
		t.Fatalf("expected cmp-1 to start after sync quiesced, got %q", got)
	}
	waitRunCount(t, mgr, c1.GetId(), tasks.StatusSucceeded, 2)
}

func TestCompareCancelLeavesNoSpillFile(t *testing.T) {
	connSvc, srcID, tgtID, srcPath, tgtPath := newSQLitePairFixture(t)
	// Seed enough rows that datacompare iterates multiple chunks or takes long enough to cancel cleanly.
	var sb strings.Builder
	sb.WriteString("INSERT INTO items VALUES ")
	for i := 10; i < 2010; i++ {
		if i > 10 {
			sb.WriteByte(',')
		}
		fmt.Fprintf(&sb, "(%d, 'row-%d', %d)", i, i, i)
	}
	execSQLitePath(t, srcPath, sb.String())
	execSQLitePath(t, tgtPath, sb.String())

	stateDir := t.TempDir()
	runner := tasks.NewCompareRunner(tasks.RunnerDeps{Connections: connSvc, StateDir: stateDir})
	ctx, cancel := context.WithCancel(context.Background())
	log := &captureLog{onLine: func(msg string) {
		if strings.Contains(msg, "connected to source and target") {
			cancel()
		}
	}}
	_, err := runner.Run(ctx, tasks.Job{
		ID: "j1", Name: "cancel-cmp", Kind: tasks.KindCompare,
		Spec: &queravuev1.CompareSpec{
			SourceConnectionId: srcID, TargetConnectionId: tgtID, Data: true,
			Pairs: []*queravuev1.TablePair{{
				Source: &queravuev1.TableRef{Table: "items"},
				Target: &queravuev1.TableRef{Table: "items"},
			}},
		},
	}, &tasks.RunEnv{RunID: "r1", Attempt: 1, Log: log, Clock: taskstest.NewFakeClock(epoch)})
	if kindOf(err) != tasks.ErrorCanceled {
		t.Fatalf("err = %v (kind=%q), want canceled", err, kindOf(err))
	}
	entries, readErr := os.ReadDir(filepath.Join(stateDir, "data-diff"))
	if readErr != nil && !os.IsNotExist(readErr) {
		t.Fatal(readErr)
	}
	if len(entries) != 0 {
		t.Fatalf("expected 0 spill files after cancel, found %d", len(entries))
	}
}

func TestCompareConnectionFailureProducesTypedValueFreeError(t *testing.T) {
	dir := t.TempDir()
	reg, err := engine.NewRegistry(sqlite.New())
	if err != nil {
		t.Fatal(err)
	}
	connSvc := connections.NewService(reg, connections.NewFileStore(dir), secrets.NewMemory())
	srcPath := filepath.Join(dir, "src.db")
	execSQLitePath(t, func() string {
		cfg := engine.Config{EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: srcPath, sqlite.ParamCreateIfMissing: "true"}}
		c, _ := sqlite.New().Connect(context.Background(), cfg, engine.Secret{})
		_ = c.Close()
		return srcPath
	}(), "CREATE TABLE items (id integer PRIMARY KEY)")

	src, err := connSvc.Create(context.Background(), connections.Connection{
		Name: "src", EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: srcPath},
	}, nil)
	if err != nil {
		t.Fatal(err)
	}
	badTgt, err := connSvc.Create(context.Background(), connections.Connection{
		Name: "bad-tgt", EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: filepath.Join(dir, "does-not-exist.db")},
	}, nil)
	if err != nil {
		t.Fatal(err)
	}

	var logBuf bytes.Buffer
	clock := taskstest.NewFakeClock(epoch)
	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(), StateDir: dir, Clock: clock,
		Logger:  slog.New(slog.NewTextHandler(&logBuf, nil)),
		Runners: tasks.DefaultRunners(tasks.RunnerDeps{Connections: connSvc, Roots: tasks.NewOutputRoots(dir, dir), StateDir: dir}),
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { mgr.Shutdown(false, 0) })

	job, err := mgr.Jobs.Create(&queravuev1.Job{
		Name: "bad-conn", Enabled: true, Kind: queravuev1.JobKind_JOB_KIND_COMPARE,
		Policy: &queravuev1.JobPolicy{Retry: &queravuev1.RetryPolicy{MaxAttempts: 1}},
		Spec: &queravuev1.Job_Compare{Compare: &queravuev1.CompareSpec{
			SourceConnectionId: src.ID, TargetConnectionId: badTgt.ID, Schema: true,
		}},
	}, "bad-conn")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := mgr.Scheduler.RunNow(context.Background(), job.GetId()); err != nil {
		t.Fatal(err)
	}
	failed := waitRunCount(t, mgr, job.GetId(), tasks.StatusFailed, 1)
	if failed[0].ErrorKind == "" || failed[0].ErrorMessage == "" {
		t.Fatalf("expected typed error on failed run, got %+v", failed[0])
	}
}

func waitRunCount(t *testing.T, mgr *tasks.Manager, jobID string, status tasks.Status, want int) []tasks.Run {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for {
		runs, _, err := mgr.Runs.ListRuns(context.Background(), tasks.RunFilter{JobID: jobID, Limit: 100})
		if err != nil {
			t.Fatal(err)
		}
		var matched []tasks.Run
		for _, r := range runs {
			if r.Status == status {
				matched = append(matched, r)
			}
		}
		if len(matched) == want {
			return matched
		}
		if time.Now().After(deadline) {
			t.Fatalf("timed out waiting for %d %s runs for %s (got %d, all=%+v)", want, status, jobID, len(matched), runs)
		}
		time.Sleep(5 * time.Millisecond)
	}
}
