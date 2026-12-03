package tasks_test

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

type importFixture struct {
	*exportFixture
	runner tasks.Runner
	dbPath string
}

func newImportFixture(t *testing.T, production bool) *importFixture {
	t.Helper()
	dir := t.TempDir()
	dbPath := filepath.Join(dir, "dst.db")
	params := map[string]string{sqlite.ParamPath: dbPath, sqlite.ParamCreateIfMissing: "true"}
	conn, err := sqlite.New().Connect(context.Background(), engine.Config{EngineID: sqlite.ID, Params: params}, engine.Secret{})
	if err != nil {
		t.Fatal(err)
	}
	ex, _ := engine.As[engine.Executor](conn)
	if _, err := ex.Execute(context.Background(), engine.Statement{SQL: "CREATE TABLE items (id integer PRIMARY KEY, name text)"}, discardSink{}); err != nil {
		t.Fatal(err)
	}
	_ = conn.Close()
	reg, err := engine.NewRegistry(sqlite.New())
	if err != nil {
		t.Fatal(err)
	}
	f := fixtureFor(t, dir, reg, connections.Connection{Name: "dst", EngineID: sqlite.ID, Params: params, Production: production}, nil)
	deps := tasks.RunnerDeps{Connections: f.connSvc, Roots: f.roots}
	return &importFixture{exportFixture: f, runner: tasks.NewImportRunner(deps), dbPath: dbPath}
}

func (f *importFixture) writeInput(t *testing.T, name, content string) {
	t.Helper()
	if err := os.MkdirAll(f.rootDir, 0o750); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(f.rootDir, name), []byte(content), 0o600); err != nil {
		t.Fatal(err)
	}
}

func (f *importFixture) spec(path string) *queravuev1.ImportSpec {
	return &queravuev1.ImportSpec{
		InputRootId: tasks.DefaultOutputRootID, Path: path,
		Format:        queravuev1.TransferFormat_TRANSFER_FORMAT_CSV,
		FormatOptions: &queravuev1.TransferFormatOptions{Header: true},
		Target:        &queravuev1.ImportTarget{Target: &queravuev1.ImportTarget_ExistingTable{ExistingTable: &queravuev1.TableRef{Table: "items"}}},
	}
}

func (f *importFixture) job(spec *queravuev1.ImportSpec) tasks.Job {
	return tasks.Job{ID: "job-1", Name: "Load items", Kind: tasks.KindImport, ConnectionID: f.connID, Spec: spec, Policy: tasks.Policy{MaxAttempts: 1}}
}

func (f *importFixture) count(t *testing.T) int {
	t.Helper()
	conn, err := sqlite.New().Connect(context.Background(),
		engine.Config{EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: f.dbPath}}, engine.Secret{})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()
	ex, _ := engine.As[engine.Executor](conn)
	sink := &countFirstCell{}
	if _, err := ex.Execute(context.Background(), engine.Statement{SQL: "SELECT count(*) FROM items"}, sink); err != nil {
		t.Fatal(err)
	}
	return sink.value
}

type countFirstCell struct{ value int }

func (*countFirstCell) Columns([]engine.Column) error { return nil }

func (c *countFirstCell) Batch(rows [][]engine.Value) error {
	c.value = int(rows[0][0].Int)
	return nil
}

func TestImportRunnerLoadsAnExistingTable(t *testing.T) {
	f := newImportFixture(t, false)
	f.writeInput(t, "items.csv", "id,name\n1,a\n2,b\n3,c\n")
	env, _ := f.env(nil)
	res, err := f.runner.Run(context.Background(), f.job(f.spec("items.csv")), env)
	if err != nil {
		t.Fatalf("Run: %v", err)
	}
	if res.Summary.Rows != 3 || res.Summary.Bytes == 0 || res.Summary.RowsSkipped != 0 {
		t.Fatalf("summary = %+v", res.Summary)
	}
	if got := f.count(t); got != 3 {
		t.Fatalf("table has %d rows", got)
	}
}

func TestImportRunnerStopPolicyKeepsCommittedRowsAndNamesTheLine(t *testing.T) {
	f := newImportFixture(t, false)
	f.writeInput(t, "items.csv", "id,name\n1,a\n2,b\nx,c\n")
	env, _ := f.env(nil)
	res, err := f.runner.Run(context.Background(), f.job(f.spec("items.csv")), env)
	if kindOf(err) != tasks.ErrorMapping || !strings.Contains(err.Error(), "line 4") {
		t.Fatalf("err = %v", err)
	}
	if res.Summary.Rows != 2 || f.count(t) != 2 {
		t.Fatalf("committed %d, table %d", res.Summary.Rows, f.count(t))
	}
}

func TestImportRunnerSkipPolicyReportsSkippedRowsWithoutValues(t *testing.T) {
	f := newImportFixture(t, false)
	f.writeInput(t, "items.csv", "id,name\n1,a\nsecret-value,b\n3,c\n")
	spec := f.spec("items.csv")
	spec.ErrorPolicy = queravuev1.ImportErrorPolicy_IMPORT_ERROR_POLICY_SKIP
	env, log := f.env(nil)
	res, err := f.runner.Run(context.Background(), f.job(spec), env)
	if err != nil {
		t.Fatalf("Run: %v", err)
	}
	if res.Summary.Rows != 2 || res.Summary.RowsSkipped != 1 {
		t.Fatalf("summary = %+v", res.Summary)
	}
	if joined := strings.Join(log.lines, "\n"); strings.Contains(joined, "secret-value") || !strings.Contains(joined, "line 3") {
		t.Errorf("log = %s", joined)
	}
}

func TestImportRunnerSkipPolicyStopsAfterTheMaximum(t *testing.T) {
	f := newImportFixture(t, false)
	f.writeInput(t, "items.csv", "id,name\nx,a\ny,b\nz,c\n")
	spec := f.spec("items.csv")
	spec.ErrorPolicy = queravuev1.ImportErrorPolicy_IMPORT_ERROR_POLICY_SKIP
	spec.MaxRowErrors = 1
	env, _ := f.env(nil)
	res, err := f.runner.Run(context.Background(), f.job(spec), env)
	if kindOf(err) != tasks.ErrorMapping || res.Summary.RowsSkipped != 1 {
		t.Fatalf("res = %+v, err = %v", res, err)
	}
}

func TestImportRunnerMissingFile(t *testing.T) {
	f := newImportFixture(t, false)
	env, _ := f.env(nil)
	if _, err := f.runner.Run(context.Background(), f.job(f.spec("absent.csv")), env); kindOf(err) != tasks.ErrorFileMissing {
		t.Fatalf("FAIL policy: err = %v", err)
	}
	spec := f.spec("absent.csv")
	spec.MissingFile = queravuev1.MissingFilePolicy_MISSING_FILE_POLICY_SKIP
	res, err := f.runner.Run(context.Background(), f.job(spec), env)
	if err != nil || res.SkipReason == "" {
		t.Fatalf("SKIP policy: res = %+v, err = %v", res, err)
	}
}

func TestImportRunnerStaysInsideTheInputRoot(t *testing.T) {
	f := newImportFixture(t, false)
	env, _ := f.env(nil)
	for _, path := range []string{"../outside.csv", "/etc/passwd"} {
		if _, err := f.runner.Run(context.Background(), f.job(f.spec(path)), env); kindOf(err) != tasks.ErrorPathEscapesRoot {
			t.Errorf("%s: err = %v", path, err)
		}
	}
	unknown := f.spec("items.csv")
	unknown.InputRootId = "nope"
	if err := f.runner.Validate(context.Background(), f.job(unknown)); kindOf(err) != tasks.ErrorPathEscapesRoot {
		t.Errorf("unknown root: err = %v", err)
	}
}

func TestImportRunnerCreatesANewTableOnceAndLoadsIntoItAfterwards(t *testing.T) {
	f := newImportFixture(t, false)
	f.writeInput(t, "people.csv", "id,name\n1,a\n2,b\n")
	spec := f.spec("people.csv")
	spec.Target = &queravuev1.ImportTarget{Target: &queravuev1.ImportTarget_NewTable{NewTable: &queravuev1.NewTable{
		Table: &queravuev1.TableRef{Table: "people"},
		Columns: []*queravuev1.ColumnDetails{
			{Name: "id", TypeName: "integer", Kind: queravuev1.ValueKind_VALUE_KIND_INT},
			{Name: "name", TypeName: "text", Kind: queravuev1.ValueKind_VALUE_KIND_TEXT, Nullable: true},
		},
	}}}
	for run := 1; run <= 2; run++ {
		env, _ := f.env(nil)
		res, err := f.runner.Run(context.Background(), f.job(spec), env)
		if err != nil || res.Summary.Rows != 2 {
			t.Fatalf("run %d: res = %+v, err = %v", run, res, err)
		}
	}
}

func TestImportRunnerCancelKeepsTheCommittedCount(t *testing.T) {
	f := newImportFixture(t, false)
	var b strings.Builder
	b.WriteString("id,name\n")
	for i := 1; i <= 600_000; i++ {
		fmt.Fprintf(&b, "%d,name-%d\n", i, i)
	}
	f.writeInput(t, "big.csv", b.String())
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	env, log := f.env(nil)
	log.onLine = func(line string) {
		if strings.HasPrefix(line, "imported ") && !strings.HasPrefix(line, "imported 0 ") {
			cancel()
		}
	}
	res, err := f.runner.Run(ctx, f.job(f.spec("big.csv")), env)
	if kindOf(err) != tasks.ErrorCanceled {
		t.Fatalf("err = %v", err)
	}
	if res.Summary.Rows == 0 || res.Summary.Rows >= 600_000 || uint64(f.count(t)) != res.Summary.Rows {
		t.Fatalf("reported %d committed, table has %d", res.Summary.Rows, f.count(t))
	}
}

func TestImportRunnerValidate(t *testing.T) {
	f := newImportFixture(t, false)
	ctx := context.Background()
	if err := f.runner.Validate(ctx, f.job(f.spec("items.csv"))); err != nil {
		t.Fatalf("valid job: %v", err)
	}
	retried := f.job(f.spec("items.csv"))
	retried.Policy.MaxAttempts = 3
	if err := f.runner.Validate(ctx, retried); err == nil || !strings.Contains(err.Error(), "not retried") {
		t.Errorf("retry: err = %v", err)
	}
	sqlFormat := f.spec("items.sql")
	sqlFormat.Format = queravuev1.TransferFormat_TRANSFER_FORMAT_SQL
	if err := f.runner.Validate(ctx, f.job(sqlFormat)); kindOf(err) != tasks.ErrorUnsupported {
		t.Errorf("sql format: err = %v", err)
	}
	noTarget := f.spec("items.csv")
	noTarget.Target = nil
	if err := f.runner.Validate(ctx, f.job(noTarget)); kindOf(err) != tasks.ErrorMapping {
		t.Errorf("no target: err = %v", err)
	}
}

func importJobProto(f *importFixture, spec *queravuev1.ImportSpec) *queravuev1.Job {
	return &queravuev1.Job{
		Id: "job-1", Name: "Load items", Kind: queravuev1.JobKind_JOB_KIND_IMPORT, ConnectionId: f.connID,
		Spec: &queravuev1.Job_Import{Import: spec},
	}
}

func TestImportOnProductionIsConfirmedAtSaveAndPinned(t *testing.T) {
	f := newImportFixture(t, true)
	f.writeInput(t, "items.csv", "id,name\n1,a\n")
	reg := tasks.NewRegistry()
	if err := reg.Register(f.runner); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	spec := f.spec("items.csv")
	job := importJobProto(f, spec)

	terr := tasks.GateJob(ctx, reg, job, false, f.clock.Now())
	if terr == nil || terr.GetKind() != queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONFIRMATION_REQUIRED || !strings.Contains(terr.GetMessage(), "items") {
		t.Fatalf("unconfirmed save = %v", terr)
	}
	if terr := tasks.GateJob(ctx, reg, job, true, f.clock.Now()); terr != nil || job.GetPin().GetContentHash() == "" {
		t.Fatalf("confirmed save: err = %v, pin = %v", terr, job.GetPin())
	}

	env, _ := f.env(nil)
	pinned := tasks.RunnerJob(job)
	if _, err := f.runner.Run(ctx, pinned, env); err != nil {
		t.Fatalf("pinned run: %v", err)
	}

	unpinned := tasks.RunnerJob(job)
	unpinned.Pin = nil
	if _, err := f.runner.Run(ctx, unpinned, env); kindOf(err) != tasks.ErrorConfirmationRequired {
		t.Errorf("unpinned run: err = %v", err)
	}
	spec.Path = "other.csv"
	if _, err := f.runner.Run(ctx, tasks.RunnerJob(job), env); kindOf(err) != tasks.ErrorScriptChanged {
		t.Errorf("changed spec: err = %v", err)
	}
	if got := f.count(t); got != 1 {
		t.Errorf("table has %d rows, want only the pinned run's 1", got)
	}
}

func TestImportOnProductionFlaggedAfterSaveFailsBeforeLoading(t *testing.T) {
	f := newImportFixture(t, false)
	f.writeInput(t, "items.csv", "id,name\n1,a\n")
	job := importJobProto(f, f.spec("items.csv"))
	conn, err := f.connSvc.Get(context.Background(), f.connID)
	if err != nil {
		t.Fatal(err)
	}
	conn.Production = true
	if _, err := f.connSvc.Update(context.Background(), conn, nil, false); err != nil {
		t.Fatal(err)
	}
	env, _ := f.env(nil)
	if _, err := f.runner.Run(context.Background(), tasks.RunnerJob(job), env); kindOf(err) != tasks.ErrorConfirmationRequired {
		t.Fatalf("err = %v", err)
	}
	if got := f.count(t); got != 0 {
		t.Errorf("table has %d rows", got)
	}
}

func TestImportOnANonProductionConnectionNeedsNoConfirmation(t *testing.T) {
	f := newImportFixture(t, false)
	reg := tasks.NewRegistry()
	if err := reg.Register(f.runner); err != nil {
		t.Fatal(err)
	}
	job := importJobProto(f, f.spec("items.csv"))
	if terr := tasks.GateJob(context.Background(), reg, job, false, time.Now()); terr != nil || job.GetPin() != nil {
		t.Fatalf("err = %v, pin = %v", terr, job.GetPin())
	}
}
