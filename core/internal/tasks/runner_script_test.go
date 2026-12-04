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
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

type fakeConnections struct {
	mu         sync.Mutex
	production bool
	desc       engine.Descriptor
	open       func(ctx context.Context) (engine.Conn, error)
	database   string
}

func (f *fakeConnections) setProduction(v bool) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.production = v
}

func (f *fakeConnections) Get(context.Context, string) (connections.Connection, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return connections.Connection{ID: "c1", EngineID: f.desc.ID, Production: f.production, Params: map[string]string{"database": f.database}}, nil
}

func (f *fakeConnections) Engines() []engine.Descriptor { return []engine.Descriptor{f.desc} }

func (f *fakeConnections) OpenReleasing(ctx context.Context, _ string) (engine.Conn, engine.Descriptor, func(), error) {
	c, err := f.open(ctx)
	return c, f.desc, nil, err
}

type fakeFiles struct {
	mu      sync.Mutex
	content string
}

func (f *fakeFiles) set(text string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.content = text
}

func (f *fakeFiles) Read(_, rel string) (*workspace.File, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if rel == "missing.sql" {
		return nil, errors.New("not found")
	}
	return &workspace.File{Content: f.content}, nil
}

type scriptLog struct {
	mu    sync.Mutex
	lines []string
}

func (l *scriptLog) Log(_ tasks.Level, m string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.lines = append(l.lines, m)
}

type scriptFixture struct {
	t     *testing.T
	conns *fakeConnections
	files *fakeFiles
	run   *tasks.ScriptRunner
	db    string
}

func newSQLiteFixture(t *testing.T) *scriptFixture {
	t.Helper()
	eng := sqlite.New()
	db := filepath.Join(t.TempDir(), "t.db")
	conns := &fakeConnections{desc: eng.Descriptor()}
	conns.open = func(ctx context.Context) (engine.Conn, error) {
		return eng.Connect(ctx, engine.Config{EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: db, sqlite.ParamCreateIfMissing: "true"}}, engine.Secret{})
	}
	files := &fakeFiles{}
	return &scriptFixture{t: t, conns: conns, files: files, run: tasks.NewScriptRunner(conns, files), db: db}
}

func inlineJob(text string, allowWrites bool) *queravuev1.Job {
	return &queravuev1.Job{
		Id: "j1", Name: "script", ConnectionId: "c1", Kind: queravuev1.JobKind_JOB_KIND_SCRIPT,
		Spec: &queravuev1.Job_Script{Script: &queravuev1.ScriptSpec{
			Source: &queravuev1.ScriptSpec_InlineText{InlineText: text}, AllowWrites: allowWrites}},
	}
}

func fileJob(allowWrites bool) *queravuev1.Job {
	j := inlineJob("", allowWrites)
	j.GetScript().Source = &queravuev1.ScriptSpec_File{File: &queravuev1.WorkspaceFileRef{RootId: "r", Path: "a.sql"}}
	return j
}

func (f *scriptFixture) runJob(ctx context.Context, job *queravuev1.Job) (tasks.RunResult, []string, error) {
	f.t.Helper()
	log := &scriptLog{}
	res, err := f.run.Run(ctx, tasks.RunnerJob(job), &tasks.RunEnv{RunID: "r1", Attempt: 1, Log: log})
	return res, log.lines, err
}

func wantRunError(t *testing.T, err error, kind tasks.ErrorKind) {
	t.Helper()
	var re *tasks.RunError
	if !errors.As(err, &re) || re.Kind != kind {
		t.Fatalf("err = %v, want kind %q", err, kind)
	}
}

func pin(text string) *queravuev1.ConfirmationPin {
	return tasks.NewPin(tasks.Assessment{ContentHash: tasks.HashText(text), Classes: []string{tasks.ClassWrite}}, time.Unix(1, 0))
}

func (f *scriptFixture) countRows(table string) int {
	f.t.Helper()
	conn, err := f.conns.open(context.Background())
	if err != nil {
		f.t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()
	exec, _ := engine.As[engine.Executor](conn)
	sink := &rowCounter{}
	if _, err := exec.Execute(context.Background(), engine.Statement{SQL: "SELECT * FROM " + table}, sink); err != nil {
		f.t.Fatal(err)
	}
	return sink.n
}

type rowCounter struct{ n int }

func (r *rowCounter) Columns([]engine.Column) error { return nil }
func (r *rowCounter) Batch(rows [][]engine.Value) error {
	r.n += len(rows)
	return nil
}

const writeScript = "CREATE TABLE t (id INTEGER); INSERT INTO t VALUES (1); INSERT INTO t VALUES (2); SELECT * FROM t;"

func TestScriptRunsStatementByStatementWithCountsOnlyInLogs(t *testing.T) {
	f := newSQLiteFixture(t)
	res, lines, err := f.runJob(context.Background(), inlineJob(writeScript, true))
	if err != nil {
		t.Fatal(err)
	}
	if res.Summary.Statements != 4 || f.countRows("t") != 2 {
		t.Fatalf("summary = %+v", res.Summary)
	}
	for _, l := range lines {
		if strings.Contains(strings.ToUpper(l), "INSERT") || strings.Contains(l, "VALUES") {
			t.Fatalf("a log line holds statement text: %q", l)
		}
	}
}

func TestScriptReadsWorkspaceFile(t *testing.T) {
	f := newSQLiteFixture(t)
	f.files.set("CREATE TABLE t (id INTEGER); INSERT INTO t VALUES (7);")
	if _, _, err := f.runJob(context.Background(), fileJob(true)); err != nil {
		t.Fatal(err)
	}
	if f.countRows("t") != 1 {
		t.Fatal("the file did not run")
	}
}

func TestWriteNotAllowedStopsBeforeTheWrite(t *testing.T) {
	f := newSQLiteFixture(t)
	if _, _, err := f.runJob(context.Background(), inlineJob("CREATE TABLE t (id INTEGER)", true)); err != nil {
		t.Fatal(err)
	}
	res, _, err := f.runJob(context.Background(), inlineJob("SELECT * FROM t; INSERT INTO t VALUES (1); SELECT 1", false))
	wantRunError(t, err, tasks.ErrorWriteNotAllowed)
	if res.Summary.Statements != 1 || f.countRows("t") != 0 {
		t.Fatalf("a write ran: %+v", res.Summary)
	}
}

func TestUnknownStatementCountsAsWrite(t *testing.T) {
	f := newSQLiteFixture(t)
	_, _, err := f.runJob(context.Background(), inlineJob("PRAGMA user_version = 3", false))
	wantRunError(t, err, tasks.ErrorWriteNotAllowed)
}

func TestScriptFailureIsTypedWithoutStatementText(t *testing.T) {
	f := newSQLiteFixture(t)
	_, lines, err := f.runJob(context.Background(), inlineJob("SELECT * FROM missing_table_xyz", true))
	var re *tasks.RunError
	if !errors.As(err, &re) || strings.Contains(re.Message, "missing_table_xyz") {
		t.Fatalf("err = %v", err)
	}
	for _, l := range lines {
		if strings.Contains(l, "missing_table_xyz") {
			t.Fatalf("log holds statement text: %q", l)
		}
	}
}

func TestScriptCancel(t *testing.T) {
	f := newSQLiteFixture(t)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	_, _, err := f.runJob(ctx, inlineJob("SELECT 1", false))
	wantRunError(t, err, tasks.ErrorCanceled)
}

func TestScriptTimeoutCancelsLongStatement(t *testing.T) {
	f := newSQLiteFixture(t)
	ctx, cancel := context.WithTimeout(context.Background(), 100*time.Millisecond)
	defer cancel()
	long := "WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM c) SELECT count(*) FROM c"
	started := time.Now()
	_, _, err := f.runJob(ctx, inlineJob(long, false))
	if err == nil || time.Since(started) > 5*time.Second {
		t.Fatalf("err = %v after %s", err, time.Since(started))
	}
	wantRunError(t, err, tasks.ErrorTimeout)
}

func TestScriptDeadlineExceededIsTimeout(t *testing.T) {
	sqlFix := newSQLiteFixture(t)
	ctx, cancel := context.WithDeadline(context.Background(), time.Now().Add(-time.Second))
	defer cancel()
	_, _, err := sqlFix.runJob(ctx, inlineJob("SELECT 1", false))
	wantRunError(t, err, tasks.ErrorTimeout)

	mongoFix, _ := newMongoFixture(t)
	_, _, err = mongoFix.runJob(ctx, inlineJob(`db.runCommand({ping: 1})`, false))
	wantRunError(t, err, tasks.ErrorTimeout)
}

func TestProductionMatrixAtRunTime(t *testing.T) {
	type tc struct {
		name         string
		production   bool
		allowWrites  bool
		script       string
		pinned       *queravuev1.ConfirmationPin
		fileChanged  bool
		wantErr      tasks.ErrorKind
		wantRowsDone bool
	}
	readOnly := "SELECT 1"
	write := "CREATE TABLE t (id INTEGER); INSERT INTO t VALUES (1)"
	cases := []tc{
		{name: "dev write allowed no pin", allowWrites: true, script: write, wantRowsDone: true},
		{name: "dev write not allowed", script: write, wantErr: tasks.ErrorWriteNotAllowed},
		{name: "prod write allowed with pin", production: true, allowWrites: true, script: write, pinned: pin(write), wantRowsDone: true},
		{name: "prod write allowed without pin (flag set later)", production: true, allowWrites: true, script: write, wantErr: tasks.ErrorConfirmationRequired},
		{name: "prod write allowed file changed", production: true, allowWrites: true, script: write, pinned: pin("other"), fileChanged: true, wantErr: tasks.ErrorScriptChanged},
		{name: "prod write not allowed", production: true, script: write, wantErr: tasks.ErrorWriteNotAllowed},
		{name: "prod read-only script with allow_writes needs no pin", production: true, allowWrites: true, script: readOnly},
		{name: "prod read-only job", production: true, script: readOnly},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			f := newSQLiteFixture(t)
			f.conns.setProduction(c.production)
			f.files.set(c.script)
			job := fileJob(c.allowWrites)
			job.Pin = c.pinned
			_, _, err := f.runJob(context.Background(), job)
			if c.wantErr != "" {
				wantRunError(t, err, c.wantErr)
				return
			}
			if err != nil {
				t.Fatal(err)
			}
		})
	}
}

func TestFlagSetAfterSaveBlocksTheRunBeforeAnyStatement(t *testing.T) {
	f := newSQLiteFixture(t)
	f.files.set("CREATE TABLE t (id INTEGER)")
	job := fileJob(true)
	if _, _, err := f.runJob(context.Background(), job); err != nil {
		t.Fatal(err)
	}
	f.files.set("INSERT INTO t VALUES (1)")
	f.conns.setProduction(true)
	_, _, err := f.runJob(context.Background(), job)
	wantRunError(t, err, tasks.ErrorConfirmationRequired)
	if f.countRows("t") != 0 {
		t.Fatal("a statement ran")
	}
}

func TestAssessClassifiesAndAsksOnlyForProductionWrites(t *testing.T) {
	f := newSQLiteFixture(t)
	ctx := context.Background()
	for _, c := range []struct {
		name        string
		production  bool
		allowWrites bool
		script      string
		wantNeeds   bool
		wantClasses []string
	}{
		{"dev write", false, true, writeScript, false, []string{"read-only", "write", "ddl"}},
		{"prod write", true, true, writeScript, true, []string{"read-only", "write", "ddl"}},
		{"prod write refused", true, false, writeScript, false, []string{"read-only", "write", "ddl"}},
		{"prod read", true, true, "SELECT 1; SELECT 2", false, []string{"read-only"}},
		{"prod ddl", true, true, "DROP TABLE t", true, []string{"ddl"}},
	} {
		t.Run(c.name, func(t *testing.T) {
			f.conns.setProduction(c.production)
			a, err := f.run.Assess(ctx, inlineJob(c.script, c.allowWrites))
			if err != nil {
				t.Fatal(err)
			}
			if a.NeedsConfirmation != c.wantNeeds || strings.Join(a.Classes, ",") != strings.Join(c.wantClasses, ",") || a.ContentHash != tasks.HashText(c.script) {
				t.Fatalf("assessment = %+v", a)
			}
		})
	}
}

func TestGateJobPinsOnConfirmationAndClearsOtherwise(t *testing.T) {
	f := newSQLiteFixture(t)
	f.conns.setProduction(true)
	reg := tasks.NewRegistry()
	if err := reg.Register(f.run); err != nil {
		t.Fatal(err)
	}
	now := time.Unix(1700000000, 0)
	job := inlineJob(writeScript, true)
	terr := tasks.GateJob(context.Background(), reg, job, false, now)
	if terr.GetKind() != queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONFIRMATION_REQUIRED || !strings.Contains(terr.GetMessage(), "write") {
		t.Fatalf("err = %v", terr)
	}
	if terr := tasks.GateJob(context.Background(), reg, job, true, now); terr != nil {
		t.Fatal(terr)
	}
	if job.GetPin().GetContentHash() != tasks.HashText(writeScript) || len(job.GetPin().GetClasses()) != 3 || !job.GetPin().GetConfirmedAt().AsTime().Equal(now) {
		t.Fatalf("pin = %v", job.GetPin())
	}
	job.Spec = &queravuev1.Job_Script{Script: &queravuev1.ScriptSpec{Source: &queravuev1.ScriptSpec_InlineText{InlineText: "SELECT 1"}, AllowWrites: true}}
	if terr := tasks.GateJob(context.Background(), reg, job, false, now); terr != nil || job.GetPin() != nil {
		t.Fatalf("a read-only script kept its pin: %v %v", terr, job.GetPin())
	}
}

func TestValidateRejectsUnreadableSources(t *testing.T) {
	f := newSQLiteFixture(t)
	missing := fileJob(false)
	missing.GetScript().GetFile().Path = "missing.sql"
	if err := f.run.Validate(context.Background(), tasks.RunnerJob(missing)); err == nil {
		t.Fatal("a missing file validated")
	}
	if err := f.run.Validate(context.Background(), tasks.RunnerJob(inlineJob("  ", false))); err == nil {
		t.Fatal("empty text validated")
	}
	if err := f.run.Validate(context.Background(), tasks.RunnerJob(inlineJob("SELECT 1", false))); err != nil {
		t.Fatal(err)
	}
}

type fakeMongo struct {
	engine.Conn
	mu       sync.Mutex
	commands []string
}

func (m *fakeMongo) RunCommand(_ context.Context, _ string, command engine.Document) (engine.Document, error) {
	m.mu.Lock()
	m.commands = append(m.commands, command)
	m.mu.Unlock()
	return `{"ok": 1}`, nil
}

func (m *fakeMongo) OpenCursor(context.Context, engine.CursorSpec) (engine.DocCursor, error) {
	return nil, engine.Errorf(engine.KindUnsupported, "fake", "cursor", "no cursors")
}

func (m *fakeMongo) Ping(context.Context) error { return nil }
func (m *fakeMongo) ServerInfo(context.Context) (engine.ServerInfo, error) {
	return engine.ServerInfo{}, nil
}
func (m *fakeMongo) Close() error { return nil }

func newMongoFixture(t *testing.T) (*scriptFixture, *fakeMongo) {
	t.Helper()
	mongo := &fakeMongo{}
	conns := &fakeConnections{
		desc:     engine.Descriptor{ID: "mongodb", DisplayName: "MongoDB", Family: "mongodb", Capabilities: []engine.Capability{engine.CapConnect, engine.CapShell}},
		database: "app",
	}
	conns.open = func(context.Context) (engine.Conn, error) { return mongo, nil }
	return &scriptFixture{t: t, conns: conns, files: &fakeFiles{}, run: tasks.NewScriptRunner(conns, &fakeFiles{})}, mongo
}

func TestMongoScriptAlwaysCountsAsWriteCapable(t *testing.T) {
	f, _ := newMongoFixture(t)
	f.conns.setProduction(true)
	a, err := f.run.Assess(context.Background(), inlineJob("db.c.find()", true))
	if err != nil || !a.NeedsConfirmation || a.Classes[0] != tasks.ClassMongo {
		t.Fatalf("assessment = %+v, %v", a, err)
	}
	_, _, err = f.runJob(context.Background(), inlineJob("db.c.find()", true))
	wantRunError(t, err, tasks.ErrorConfirmationRequired)
}

func TestMongoScriptRunsWithPinAndRejectsWritesWithoutAllowWrites(t *testing.T) {
	f, mongo := newMongoFixture(t)
	f.conns.setProduction(true)
	script := `db.runCommand({ping: 1})`
	job := inlineJob(script, true)
	job.Pin = pin(script)
	if _, _, err := f.runJob(context.Background(), job); err != nil {
		t.Fatal(err)
	}
	writeJob := inlineJob(`db.runCommand({insert: "c", documents: [{a: 1}]})`, false)
	_, _, err := f.runJob(context.Background(), writeJob)
	wantRunError(t, err, tasks.ErrorWriteNotAllowed)
	for _, c := range mongo.commands {
		if strings.Contains(c, "insert") {
			t.Fatalf("the write reached the backend: %s", c)
		}
	}
}

func TestMongoScriptSyntaxErrorIsParse(t *testing.T) {
	f, _ := newMongoFixture(t)
	_, lines, err := f.runJob(context.Background(), inlineJob("db.c.find(", false))
	wantRunError(t, err, tasks.ErrorParse)
	_ = lines
}

func TestMain(m *testing.M) { os.Exit(m.Run()) }
