package tasks

import (
	"context"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"sync/atomic"

	"google.golang.org/protobuf/proto"

	"github.com/doubledare704/queravue/core/internal/dataformat"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/transfer"
)

const maxLoggedRowErrors = 20

type importRunner struct{ RunnerDeps }

// NewImportRunner returns the IMPORT runner.
func NewImportRunner(d RunnerDeps) Runner { return &importRunner{d} }

func (r *importRunner) Kind() Kind { return KindImport }

type importPlan struct {
	spec   *queravuev1.ImportSpec
	format transfer.Format
	opts   transfer.Options
}

func importPlanOf(spec *queravuev1.ImportSpec) (importPlan, error) {
	if spec == nil {
		return importPlan{}, &RunError{Kind: ErrorInternal, Message: "the job has no import settings"}
	}
	if spec.GetPath() == "" {
		return importPlan{}, &RunError{Kind: ErrorMapping, Message: "choose the file to import"}
	}
	format, ok := transfer.FormatFromProto(spec.GetFormat())
	switch {
	case !ok:
		return importPlan{}, &RunError{Kind: ErrorMapping, Message: "a file format is required"}
	case format == transfer.SQL:
		return importPlan{}, &RunError{Kind: ErrorUnsupported, Message: "SQL files run as script jobs, not import jobs"}
	case format == transfer.Parquet && !transfer.ParquetAvailable:
		return importPlan{}, &RunError{Kind: ErrorUnsupported, Message: "Parquet needs a core built with DuckDB"}
	}
	opts := transfer.OptionsFromProto(spec.GetFormatOptions())
	if _, err := opts.DataformatOptions(format); err != nil {
		return importPlan{}, transferRunError(transfer.Classify(err))
	}
	if err := checkImportTarget(spec.GetTarget()); err != nil {
		return importPlan{}, err
	}
	return importPlan{spec: spec, format: format, opts: opts}, nil
}

func checkImportTarget(t *queravuev1.ImportTarget) error {
	switch target := t.GetTarget().(type) {
	case *queravuev1.ImportTarget_ExistingTable:
		if target.ExistingTable.GetTable() == "" {
			return &RunError{Kind: ErrorMapping, Message: "choose the table to import into"}
		}
	case *queravuev1.ImportTarget_NewTable:
		if target.NewTable.GetTable().GetTable() == "" || len(target.NewTable.GetColumns()) == 0 {
			return &RunError{Kind: ErrorMapping, Message: "a new table needs a name and columns"}
		}
	case *queravuev1.ImportTarget_Collection:
		if target.Collection.GetCollection() == "" {
			return &RunError{Kind: ErrorMapping, Message: "choose the collection to import into"}
		}
	default:
		return &RunError{Kind: ErrorMapping, Message: "choose where to import"}
	}
	return nil
}

func importSpecHash(spec *queravuev1.ImportSpec) string {
	data, err := proto.MarshalOptions{Deterministic: true}.Marshal(spec)
	if err != nil {
		return ""
	}
	return HashText(string(data))
}

func (r *importRunner) Validate(ctx context.Context, job Job) error {
	spec, _ := job.Spec.(*queravuev1.ImportSpec)
	plan, err := importPlanOf(spec)
	if err != nil {
		return err
	}
	if job.Policy.MaxAttempts > 1 {
		return &RunError{Message: "an import is not retried: a retry after some rows were committed would load them twice; set attempts to 1"}
	}
	if _, err := r.Roots.Resolve(spec.GetInputRootId(), spec.GetPath()); err != nil {
		return err
	}
	return r.checkConnection(ctx, job.ConnectionID, plan)
}

func (r *importRunner) checkConnection(ctx context.Context, id string, plan importPlan) error {
	conn, err := r.Connections.Get(ctx, id)
	if err != nil {
		return &RunError{Kind: ErrorMapping, Message: "the job's connection no longer exists"}
	}
	needed := []engine.Capability{engine.CapBulkLoad}
	switch plan.spec.GetTarget().GetTarget().(type) {
	case *queravuev1.ImportTarget_Collection:
		needed = []engine.Capability{engine.CapDocumentLoad}
	case *queravuev1.ImportTarget_NewTable:
		needed = append(needed, engine.CapExecute)
	}
	for _, d := range r.Connections.Engines() {
		if d.ID != conn.EngineID {
			continue
		}
		for _, capability := range needed {
			if !d.HasCapability(capability) {
				return &RunError{Kind: ErrorUnsupported, Message: "this connection cannot load that kind of target"}
			}
		}
	}
	return nil
}

// Assess implements Assessor: an import always writes, so a production
// connection always asks for confirmation.
func (r *importRunner) Assess(ctx context.Context, job *queravuev1.Job) (Assessment, error) {
	spec := job.GetImport()
	if _, err := importPlanOf(spec); err != nil {
		return Assessment{}, err
	}
	conn, err := r.Connections.Get(ctx, job.GetConnectionId())
	if err != nil {
		return Assessment{}, &RunError{Kind: ErrorMapping, Message: "the job's connection no longer exists"}
	}
	a := Assessment{ContentHash: importSpecHash(spec), Classes: []string{ClassWrite}, NeedsConfirmation: conn.Production}
	a.Effects = []string{fmt.Sprintf("imports %s into %s", spec.GetPath(), describeImportTarget(spec.GetTarget()))}
	if _, creates := spec.GetTarget().GetTarget().(*queravuev1.ImportTarget_NewTable); creates {
		a.Classes = append(a.Classes, ClassDDL)
		a.Effects = append(a.Effects, "creates the table first, if it does not exist")
	}
	if spec.GetErrorPolicy() == queravuev1.ImportErrorPolicy_IMPORT_ERROR_POLICY_SKIP {
		a.Effects = append(a.Effects, "skips bad rows")
	} else {
		a.Effects = append(a.Effects, "stops at the first bad row, keeping the rows already committed")
	}
	return a, nil
}

func describeImportTarget(t *queravuev1.ImportTarget) string {
	switch target := t.GetTarget().(type) {
	case *queravuev1.ImportTarget_ExistingTable:
		return "table " + qualifiedName(target.ExistingTable.GetDatabase(), target.ExistingTable.GetSchema(), target.ExistingTable.GetTable())
	case *queravuev1.ImportTarget_NewTable:
		ref := target.NewTable.GetTable()
		return "new table " + qualifiedName(ref.GetDatabase(), ref.GetSchema(), ref.GetTable())
	case *queravuev1.ImportTarget_Collection:
		return "collection " + qualifiedName(target.Collection.GetDatabase(), "", target.Collection.GetCollection())
	}
	return "the target"
}

func qualifiedName(parts ...string) string {
	out := ""
	for _, p := range parts {
		if p == "" {
			continue
		}
		if out != "" {
			out += "."
		}
		out += p
	}
	return out
}

type countingReader struct {
	src   io.Reader
	count atomic.Uint64
}

func (c *countingReader) Read(p []byte) (int, error) {
	n, err := c.src.Read(p)
	c.count.Add(uint64(max(n, 0)))
	return n, err //nolint:wrapcheck // io.EOF must reach the reader unchanged
}

func (r *importRunner) Run(ctx context.Context, job Job, env *RunEnv) (RunResult, error) {
	spec, _ := job.Spec.(*queravuev1.ImportSpec)
	plan, err := importPlanOf(spec)
	if err != nil {
		return RunResult{}, err
	}
	if err := r.checkProduction(ctx, job, spec); err != nil {
		return RunResult{}, err
	}
	file, err := r.openInput(spec)
	if err != nil {
		return r.missingInput(spec, env, err)
	}
	defer func() { _ = file.Close() }()
	conn, _, release, err := r.Connections.OpenReleasing(ctx, job.ConnectionID)
	if err != nil {
		return RunResult{}, importRunError(ctx, transfer.Classify(err))
	}
	defer func() {
		_ = conn.Close()
		if release != nil {
			release()
		}
	}()
	env.Log.Log(LevelInfo, "connected")

	input := &countingReader{src: file}
	run := &importRun{runner: r, plan: plan, conn: conn, input: input, env: env}
	res := run.load(ctx)
	summary := RunSummary{Rows: res.Committed, RowsSkipped: res.Skipped, Bytes: input.count.Load()}
	run.logRowErrors(res)
	if res.Err != nil {
		env.Log.Log(LevelError, fmt.Sprintf("import stopped after committing %d rows", res.Committed))
		return RunResult{Summary: summary}, importRunError(ctx, res.Err)
	}
	env.Log.Log(LevelInfo, fmt.Sprintf("imported %d rows, skipped %d, read %d bytes", res.Committed, res.Skipped, summary.Bytes))
	return RunResult{Summary: summary}, nil
}

func (r *importRunner) checkProduction(ctx context.Context, job Job, spec *queravuev1.ImportSpec) error {
	conn, err := r.Connections.Get(ctx, job.ConnectionID)
	if err != nil {
		return &RunError{Kind: ErrorMapping, Message: "the connection of this job no longer exists"}
	}
	if !conn.Production {
		return nil
	}
	perr := PinProblem(job.Pin, importSpecHash(spec))
	if perr != nil && perr.Kind == ErrorScriptChanged {
		perr.Message = "the import settings changed after they were confirmed; save the job again to confirm them"
	}
	if perr != nil {
		return perr
	}
	return nil
}

func (r *importRunner) openInput(spec *queravuev1.ImportSpec) (*os.File, error) {
	abs, err := r.Roots.Resolve(spec.GetInputRootId(), spec.GetPath())
	if err != nil {
		return nil, err
	}
	file, err := os.Open(abs) //nolint:gosec // abs was resolved inside the input root
	if err != nil {
		return nil, err //nolint:wrapcheck // the caller inspects fs.ErrNotExist
	}
	info, err := file.Stat()
	if err != nil || !info.Mode().IsRegular() {
		_ = file.Close()
		return nil, &RunError{Kind: ErrorFileMissing, Message: "the input path is not a file"}
	}
	return file, nil
}

func (r *importRunner) missingInput(spec *queravuev1.ImportSpec, env *RunEnv, err error) (RunResult, error) {
	var runErr *RunError
	if errors.As(err, &runErr) {
		return RunResult{}, runErr
	}
	if !errors.Is(err, fs.ErrNotExist) {
		return RunResult{}, &RunError{Kind: ErrorFileMissing, Message: "the input file cannot be read"}
	}
	if spec.GetMissingFile() == queravuev1.MissingFilePolicy_MISSING_FILE_POLICY_SKIP {
		env.Log.Log(LevelWarn, "the input file is missing; the run is skipped")
		return RunResult{SkipReason: "the input file was not found"}, nil
	}
	return RunResult{}, &RunError{Kind: ErrorFileMissing, Message: "the input file was not found"}
}

type importRun struct {
	runner *importRunner
	plan   importPlan
	conn   engine.Conn
	input  *countingReader
	env    *RunEnv
}

func (ir *importRun) importer() *transfer.Importer {
	policy := transfer.PolicyStop
	if ir.plan.spec.GetErrorPolicy() == queravuev1.ImportErrorPolicy_IMPORT_ERROR_POLICY_SKIP {
		policy = transfer.PolicySkip
	}
	im := &transfer.Importer{
		Policy: policy, MaxRowErrors: int(ir.plan.spec.GetMaxRowErrors()), BytesRead: ir.input.count.Load,
		Progress: func(committed, bytesRead uint64) error {
			ir.env.Log.Log(LevelInfo, fmt.Sprintf("imported %d rows, read %d bytes", committed, bytesRead))
			return nil
		},
	}
	im.RowLoader, _ = engine.As[engine.RowLoader](ir.conn)
	im.DocLoader, _ = engine.As[engine.DocumentLoader](ir.conn)
	return im
}

func (ir *importRun) mappings() []transfer.Mapping {
	out := make([]transfer.Mapping, len(ir.plan.spec.GetMappings()))
	for i, m := range ir.plan.spec.GetMappings() {
		out[i] = transfer.Mapping{SourceIndex: int(m.GetSourceIndex()), Target: m.GetTargetColumn()}
	}
	return out
}

func (ir *importRun) load(ctx context.Context) transfer.Result {
	if coll := ir.plan.spec.GetTarget().GetCollection(); coll != nil {
		return ir.loadCollection(ctx, coll)
	}
	return ir.loadTable(ctx)
}

func failedImport(err error) transfer.Result { return transfer.Result{Err: transfer.Classify(err)} }

func (ir *importRun) openRows(ctx context.Context) (transfer.RowReader, func(), error) {
	if ir.plan.format == transfer.Parquet {
		rd, err := transfer.OpenParquetReader(ctx, ir.input, ir.runner.Parquet)
		if err != nil {
			return nil, nil, err
		}
		return rd, rd.Close, nil
	}
	opts, err := ir.plan.opts.DataformatOptions(ir.plan.format)
	if err != nil {
		return nil, nil, err
	}
	rd, err := dataformat.NewReader(ctx, ir.input, opts, nil)
	if err != nil {
		return nil, nil, err
	}
	return rd, func() {}, nil
}

func (ir *importRun) loadTable(ctx context.Context) transfer.Result {
	rd, closeReader, err := ir.openRows(ctx)
	if err != nil {
		return failedImport(err)
	}
	defer closeReader()
	fileColumns, err := rd.Columns(ctx)
	if err != nil {
		return failedImport(err)
	}
	ref, targetColumns, create, err := ir.tableTarget(ctx)
	if err != nil {
		return failedImport(err)
	}
	byName := ir.plan.format == transfer.JSON || ir.plan.format == transfer.NDJSON || ir.plan.format == transfer.Parquet
	mapper, mapErr := transfer.BuildMapper(fileColumns, ir.mappings(), targetColumns, byName)
	if mapErr != nil {
		return transfer.Result{Err: mapErr}
	}
	if create {
		if err := ir.createTable(ctx); err != nil {
			return failedImport(err)
		}
	}
	target := engine.LoadTarget{Database: ref.GetDatabase(), Schema: ref.GetSchema(), Table: ref.GetTable()}
	return ir.importer().ImportRows(ctx, rd, mapper, target)
}

// tableTarget returns the target table's columns. A new table that already
// exists is loaded into as it is, so a scheduled import can run more than once.
func (ir *importRun) tableTarget(ctx context.Context) (ref *queravuev1.TableRef, columns []engine.ColumnDef, create bool, err error) {
	newTable := ir.plan.spec.GetTarget().GetNewTable()
	if newTable != nil {
		ref = newTable.GetTable()
	} else {
		ref = ir.plan.spec.GetTarget().GetExistingTable()
	}
	inspector, canInspect := engine.As[engine.SchemaInspector](ir.conn)
	if canInspect {
		details, derr := inspector.DescribeTable(ctx, ref.GetDatabase(), ref.GetSchema(), ref.GetTable())
		switch {
		case derr == nil && len(details.Columns) > 0:
			if newTable != nil {
				ir.env.Log.Log(LevelInfo, "the table already exists; loading into it")
			}
			return ref, details.Columns, false, nil
		case derr != nil && (newTable == nil || engine.KindOf(derr) != engine.KindNotFound):
			return nil, nil, false, derr
		}
	}
	if newTable == nil {
		return ref, nil, false, nil
	}
	return ref, transfer.ColumnDefsOfNewTable(newTable), true, nil
}

func (ir *importRun) createTable(ctx context.Context) error {
	nt := ir.plan.spec.GetTarget().GetNewTable()
	ref := nt.GetTable()
	dialect, _ := sqldialect.Of(ir.conn)
	executor, canExecute := engine.As[engine.Executor](ir.conn)
	if dialect == nil || !canExecute {
		return &transfer.Error{Kind: transfer.KindUnsupported, Message: "this connection cannot create tables"}
	}
	script, err := transfer.CreateTableScript(dialect, sqldialect.Target{Database: ref.GetDatabase(), Schema: ref.GetSchema(), Table: ref.GetTable()}, transfer.DesignOfNewTable(nt))
	if err != nil {
		return err
	}
	for _, stmt := range script.Statements {
		if _, err := executor.Execute(ctx, engine.Statement{SQL: stmt.SQL}, &discardSink{}); err != nil {
			return fmt.Errorf("create table: %w", err)
		}
	}
	ir.env.Log.Log(LevelInfo, "created the table")
	return nil
}

func (ir *importRun) loadCollection(ctx context.Context, coll *queravuev1.CollectionRef) transfer.Result {
	im := ir.importer()
	if ir.plan.format == transfer.JSON || ir.plan.format == transfer.NDJSON {
		opts, err := ir.plan.opts.DataformatOptions(ir.plan.format)
		if err != nil {
			return failedImport(err)
		}
		rd, err := dataformat.NewDocumentReader(ctx, ir.input, opts, false)
		if err != nil {
			return failedImport(err)
		}
		return im.ImportDocuments(ctx, rd, coll.GetDatabase(), coll.GetCollection())
	}
	rd, closeReader, err := ir.openRows(ctx)
	if err != nil {
		return failedImport(err)
	}
	defer closeReader()
	fileColumns, err := rd.Columns(ctx)
	if err != nil {
		return failedImport(err)
	}
	mapper, mapErr := transfer.BuildFieldMapper(fileColumns, ir.mappings())
	if mapErr != nil {
		return transfer.Result{Err: mapErr}
	}
	return im.ImportRowsAsDocuments(ctx, rd, mapper, coll.GetDatabase(), coll.GetCollection())
}

func (ir *importRun) logRowErrors(res transfer.Result) {
	for i, e := range res.RowErrors {
		if i == maxLoggedRowErrors {
			ir.env.Log.Log(LevelWarn, fmt.Sprintf("%d more rejected rows are not listed", len(res.RowErrors)-maxLoggedRowErrors))
			return
		}
		where := fmt.Sprintf("line %d", e.Line)
		if e.Column != "" {
			where += ", column " + e.Column
		}
		ir.env.Log.Log(LevelWarn, fmt.Sprintf("rejected row at %s: %s", where, e.Message))
	}
}

func importRunError(ctx context.Context, e *transfer.Error) error {
	if errors.Is(ctx.Err(), context.Canceled) {
		return &RunError{Kind: ErrorCanceled, Message: "the import was canceled"}
	}
	return transferRunError(e)
}
