package tasks_test

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

type captureLog struct {
	mu     sync.Mutex
	lines  []string
	onLine func(string)
}

func (l *captureLog) Log(_ tasks.Level, message string) {
	l.mu.Lock()
	l.lines = append(l.lines, message)
	hook := l.onLine
	l.mu.Unlock()
	if hook != nil {
		hook(message)
	}
}

func kindOf(err error) tasks.ErrorKind {
	var runErr *tasks.RunError
	if errors.As(err, &runErr) {
		return runErr.Kind
	}
	return ""
}

type outputList struct{ paths []string }

func (o *outputList) OutputPaths(context.Context, string) ([]string, error) {
	return append([]string(nil), o.paths...), nil
}

type discardSink struct{}

func (discardSink) Columns([]engine.Column) error { return nil }
func (discardSink) Batch([][]engine.Value) error  { return nil }

type exportFixture struct {
	runner  tasks.Runner
	connSvc *connections.Service
	roots   *tasks.OutputRoots
	rootDir string
	connID  string
	clock   *taskstest.FakeClock
}

func newExportFixture(t *testing.T) *exportFixture {
	t.Helper()
	dir := t.TempDir()
	dbPath := filepath.Join(dir, "src.db")
	cfg := engine.Config{EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: dbPath, sqlite.ParamCreateIfMissing: "true"}}
	conn, err := sqlite.New().Connect(context.Background(), cfg, engine.Secret{})
	if err != nil {
		t.Fatalf("connect: %v", err)
	}
	ex, _ := engine.As[engine.Executor](conn)
	for _, sql := range []string{
		"CREATE TABLE items (id integer PRIMARY KEY, name text)",
		"INSERT INTO items VALUES (1,'a'),(2,'b'),(3,'c')",
	} {
		if _, err := ex.Execute(context.Background(), engine.Statement{SQL: sql}, discardSink{}); err != nil {
			t.Fatalf("seed: %v", err)
		}
	}
	_ = conn.Close()

	reg, err := engine.NewRegistry(sqlite.New())
	if err != nil {
		t.Fatal(err)
	}
	return fixtureFor(t, dir, reg, connections.Connection{Name: "src", EngineID: sqlite.ID, Params: cfg.Params}, nil)
}

func fixtureFor(t *testing.T, dir string, reg *engine.Registry, c connections.Connection, password *string) *exportFixture {
	t.Helper()
	connSvc := connections.NewService(reg, connections.NewFileStore(dir), secrets.NewMemory())
	saved, err := connSvc.Create(context.Background(), c, password)
	if err != nil {
		t.Fatalf("create connection: %v", err)
	}
	rootDir := filepath.Join(dir, "exports")
	roots := tasks.NewOutputRoots(dir, rootDir)
	return &exportFixture{
		runner:  tasks.NewExportRunner(tasks.RunnerDeps{Connections: connSvc, Roots: roots}),
		connSvc: connSvc,
		roots:   roots,
		rootDir: rootDir,
		connID:  saved.ID,
		clock:   taskstest.NewFakeClock(time.Date(2026, 3, 29, 23, 30, 0, 0, time.UTC)),
	}
}

func (f *exportFixture) job(spec *queravuev1.ExportSpec) tasks.Job {
	if spec.OutputRootId == "" {
		spec.OutputRootId = tasks.DefaultOutputRootID
	}
	if spec.Source == nil {
		spec.Source = &queravuev1.ExportSource{Source: &queravuev1.ExportSource_Table{Table: &queravuev1.ExportTableSource{
			Table: &queravuev1.TableRef{Table: "items"},
		}}}
	}
	if spec.Options == nil {
		spec.Options = &queravuev1.ExportOptions{Format: queravuev1.TransferFormat_TRANSFER_FORMAT_CSV}
	}
	return tasks.Job{ID: "job-1", Name: "Nightly items", Kind: tasks.KindExport, ConnectionID: f.connID, Spec: spec, TimeZone: "Europe/Kyiv"}
}

func (f *exportFixture) env(outputs tasks.OutputHistory) (*tasks.RunEnv, *captureLog) {
	log := &captureLog{}
	return &tasks.RunEnv{RunID: "run-1", Attempt: 1, Log: log, Clock: f.clock, Outputs: outputs}, log
}

func noPartFiles(t *testing.T, dir string) {
	t.Helper()
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	for _, e := range entries {
		if strings.HasSuffix(e.Name(), ".part") {
			t.Errorf("leftover temp file %s", e.Name())
		}
	}
}

func TestExportRunnerWritesTableAndSummarises(t *testing.T) {
	f := newExportFixture(t)
	env, _ := f.env(nil)
	spec := &queravuev1.ExportSpec{NameTemplate: "{job}-{date}.{ext}", Options: &queravuev1.ExportOptions{
		Format: queravuev1.TransferFormat_TRANSFER_FORMAT_CSV, FormatOptions: &queravuev1.TransferFormatOptions{Header: true},
	}}
	res, err := f.runner.Run(context.Background(), f.job(spec), env)
	if err != nil {
		t.Fatalf("Run: %v", err)
	}
	if res.Summary.Rows != 3 || res.Summary.OutputPath != "Nightly-items-2026-03-30.csv" {
		t.Fatalf("summary = %+v", res.Summary)
	}
	data, err := os.ReadFile(filepath.Join(f.rootDir, res.Summary.OutputPath))
	if err != nil {
		t.Fatal(err)
	}
	if got := uint64(len(data)); got != res.Summary.Bytes {
		t.Errorf("bytes = %d, file has %d", res.Summary.Bytes, got)
	}
	if !strings.Contains(string(data), "id,name") || strings.Count(string(data), "\n") != 4 {
		t.Errorf("unexpected csv:\n%s", data)
	}
	noPartFiles(t, f.rootDir)
}

func TestExportRunnerNameClashGetsSuffix(t *testing.T) {
	f := newExportFixture(t)
	job := f.job(&queravuev1.ExportSpec{NameTemplate: "same.{ext}"})
	var paths []string
	for range 3 {
		env, _ := f.env(nil)
		res, err := f.runner.Run(context.Background(), job, env)
		if err != nil {
			t.Fatalf("Run: %v", err)
		}
		paths = append(paths, res.Summary.OutputPath)
	}
	want := []string{"same.csv", "same-2.csv", "same-3.csv"}
	for i := range want {
		if paths[i] != want[i] {
			t.Fatalf("paths = %v, want %v", paths, want)
		}
	}
}

func TestExportRunnerKeepLastNDeletesOnlyOwnRecordedFiles(t *testing.T) {
	f := newExportFixture(t)
	if err := os.MkdirAll(f.rootDir, 0o750); err != nil {
		t.Fatal(err)
	}
	stranger := filepath.Join(f.rootDir, "stranger.csv")
	if err := os.WriteFile(stranger, []byte("keep me"), 0o600); err != nil {
		t.Fatal(err)
	}
	job := f.job(&queravuev1.ExportSpec{NameTemplate: "out-{run}.{ext}", KeepLastN: 2})
	history := &outputList{}
	var all []string
	for i := range 4 {
		env, _ := f.env(history)
		env.RunID = "r" + string(rune('1'+i))
		res, err := f.runner.Run(context.Background(), job, env)
		if err != nil {
			t.Fatalf("Run %d: %v", i, err)
		}
		all = append(all, res.Summary.OutputPath)
		history.paths = append([]string{res.Summary.OutputPath}, history.paths...)
	}
	for i, rel := range all {
		_, err := os.Stat(filepath.Join(f.rootDir, rel))
		if kept := err == nil; kept != (i >= 2) {
			t.Errorf("%s kept = %v", rel, kept)
		}
	}
	if _, err := os.Stat(stranger); err != nil {
		t.Errorf("a file no run recorded was deleted: %v", err)
	}
}

func TestExportRunnerKeepLastNIgnoresRecordedPathsOutsideRoot(t *testing.T) {
	f := newExportFixture(t)
	outside := filepath.Join(t.TempDir(), "victim.csv")
	if err := os.WriteFile(outside, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	env, _ := f.env(&outputList{paths: []string{"../../" + outside, outside}})
	if _, err := f.runner.Run(context.Background(), f.job(&queravuev1.ExportSpec{KeepLastN: 1}), env); err != nil {
		t.Fatalf("Run: %v", err)
	}
	if _, err := os.Stat(outside); err != nil {
		t.Errorf("file outside the root was deleted: %v", err)
	}
}

func TestExportRunnerFailureLeavesNoTempFile(t *testing.T) {
	f := newExportFixture(t)
	job := f.job(&queravuev1.ExportSpec{Source: &queravuev1.ExportSource{Source: &queravuev1.ExportSource_Table{Table: &queravuev1.ExportTableSource{
		Table: &queravuev1.TableRef{Table: "missing_table"},
	}}}})
	env, _ := f.env(nil)
	_, err := f.runner.Run(context.Background(), job, env)
	if err == nil {
		t.Fatal("expected an error")
	}
	noPartFiles(t, f.rootDir)
	entries, _ := os.ReadDir(f.rootDir)
	if len(entries) != 0 {
		t.Errorf("failed export left %d files", len(entries))
	}
}

func TestExportRunnerCancelLeavesNoTempFileAndReturnsCanceled(t *testing.T) {
	f := newExportFixture(t)
	ctx, cancel := context.WithCancel(context.Background())
	env, log := f.env(nil)
	log.onLine = func(m string) {
		if m == "connected" {
			cancel()
		}
	}
	res, err := f.runner.Run(ctx, f.job(&queravuev1.ExportSpec{}), env)
	if kindOf(err) != tasks.ErrorCanceled {
		t.Fatalf("err = %v, want canceled RunError", err)
	}
	if res.Summary.OutputPath != "" {
		t.Errorf("canceled run reported output %q", res.Summary.OutputPath)
	}
	noPartFiles(t, f.rootDir)
}

func TestExportRunnerRefusesNameThatIsASymlinkOutOfTheRoot(t *testing.T) {
	f := newExportFixture(t)
	if err := os.MkdirAll(f.rootDir, 0o750); err != nil {
		t.Fatal(err)
	}
	outside := filepath.Join(t.TempDir(), "elsewhere.csv")
	if err := os.WriteFile(outside, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(outside, filepath.Join(f.rootDir, "report.csv")); err != nil {
		t.Skipf("symlinks unavailable: %v", err)
	}
	env, _ := f.env(nil)
	_, err := f.runner.Run(context.Background(), f.job(&queravuev1.ExportSpec{NameTemplate: "report.csv"}), env)
	if kindOf(err) != tasks.ErrorPathEscapesRoot {
		t.Fatalf("err = %v, want PATH_ESCAPES_ROOT", err)
	}
	if data, _ := os.ReadFile(outside); string(data) != "x" {
		t.Errorf("file behind the symlink changed: %q", data)
	}
}

func TestExportRunnerValidate(t *testing.T) {
	f := newExportFixture(t)
	cases := map[string]struct {
		spec *queravuev1.ExportSpec
		kind tasks.ErrorKind
	}{
		"valid":          {spec: &queravuev1.ExportSpec{}},
		"unknown token":  {spec: &queravuev1.ExportSpec{NameTemplate: "{nope}.csv"}, kind: tasks.ErrorMapping},
		"path template":  {spec: &queravuev1.ExportSpec{NameTemplate: "../x-{job}.csv"}, kind: tasks.ErrorMapping},
		"unknown root":   {spec: &queravuev1.ExportSpec{OutputRootId: "gone"}, kind: tasks.ErrorPathEscapesRoot},
		"collection sql": {spec: &queravuev1.ExportSpec{Source: &queravuev1.ExportSource{Source: &queravuev1.ExportSource_Collection{Collection: &queravuev1.ExportCollectionSource{}}}}, kind: tasks.ErrorUnsupported},
	}
	for name, tc := range cases {
		t.Run(name, func(t *testing.T) {
			err := f.runner.Validate(context.Background(), f.job(tc.spec))
			if tc.kind == "" {
				if err != nil {
					t.Fatalf("Validate: %v", err)
				}
				return
			}
			if kindOf(err) != tc.kind {
				t.Fatalf("err = %v, want kind %s", err, tc.kind)
			}
		})
	}
}

func TestOutputRootsRejectEscapes(t *testing.T) {
	dir := t.TempDir()
	roots := tasks.NewOutputRoots(dir, filepath.Join(dir, "exports"))
	outside := t.TempDir()
	if err := os.MkdirAll(filepath.Join(dir, "exports"), 0o750); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(outside, filepath.Join(dir, "exports", "link")); err != nil {
		t.Skipf("symlinks unavailable: %v", err)
	}
	for _, rel := range []string{"../x", "a/../../x", "/etc/passwd", "link/file.csv"} {
		_, err := roots.Resolve(tasks.DefaultOutputRootID, rel)
		if kindOf(err) != tasks.ErrorPathEscapesRoot {
			t.Errorf("Resolve(%q) err = %v, want PATH_ESCAPES_ROOT", rel, err)
		}
	}
	if _, err := roots.Resolve(tasks.DefaultOutputRootID, "sub/ok.csv"); err != nil {
		t.Errorf("Resolve(sub/ok.csv): %v", err)
	}
}

func TestOutputRootsPersistAndDefault(t *testing.T) {
	dir := t.TempDir()
	roots := tasks.NewOutputRoots(dir, filepath.Join(dir, "exports"))
	got, err := roots.Roots()
	if err != nil || len(got) != 1 || got[0].ID != tasks.DefaultOutputRootID {
		t.Fatalf("default roots = %v, %v", got, err)
	}
	extra := filepath.Join(dir, "more")
	if _, err := roots.SetRoots([]tasks.OutputRoot{{Path: extra}}); err != nil {
		t.Fatalf("SetRoots: %v", err)
	}
	again, err := tasks.NewOutputRoots(dir, "").Roots()
	if err != nil || len(again) != 1 || again[0].Path != extra {
		t.Fatalf("reloaded roots = %v, %v", again, err)
	}
	if _, err := roots.SetRoots([]tasks.OutputRoot{{Path: "relative/dir"}}); err == nil {
		t.Error("a relative path was accepted")
	}
}
