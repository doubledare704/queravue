package tasks

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/dataformat"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/transfer"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

const maxClashSuffix = 1000

// RunnerDeps are what the built-in runners need from the rest of core.
type RunnerDeps struct {
	Connections *connections.Service
	Roots       *OutputRoots
	Workspace   *workspace.Service
	Parquet     transfer.ParquetConfig
}

type exportRunner struct{ RunnerDeps }

// NewExportRunner returns the EXPORT runner.
func NewExportRunner(d RunnerDeps) Runner { return &exportRunner{d} }

func (r *exportRunner) Kind() Kind { return KindExport }

func (r *exportRunner) Validate(ctx context.Context, job Job) error {
	spec, format, _, err := exportSpecOf(job)
	if err != nil {
		return err
	}
	if err := checkNameTemplate(spec.GetNameTemplate()); err != nil {
		return &RunError{Kind: ErrorMapping, Message: err.Error()}
	}
	if _, err := r.Roots.root(spec.GetOutputRootId()); err != nil {
		return err
	}
	if err := r.checkConnection(ctx, job.ConnectionID, spec); err != nil {
		return err
	}
	if spec.GetSource().GetCollection() != nil {
		src := collectionExport(spec, format, transfer.Options{}, transfer.ParquetConfig{})
		if bad := src.Check(); bad != nil {
			return transferRunError(bad)
		}
	}
	return nil
}

func exportSpecOf(job Job) (*queravuev1.ExportSpec, transfer.Format, transfer.Options, error) {
	spec, ok := job.Spec.(*queravuev1.ExportSpec)
	if !ok || spec == nil {
		return nil, 0, transfer.Options{}, &RunError{Kind: ErrorInternal, Message: "the job has no export settings"}
	}
	if spec.GetSource() == nil || spec.GetSource().GetSource() == nil {
		return nil, 0, transfer.Options{}, &RunError{Kind: ErrorMapping, Message: "choose what to export"}
	}
	format, ok := transfer.FormatFromProto(spec.GetOptions().GetFormat())
	if !ok {
		return nil, 0, transfer.Options{}, &RunError{Kind: ErrorMapping, Message: "an export format is required"}
	}
	opts := transfer.OptionsFromProto(spec.GetOptions().GetFormatOptions())
	if format == transfer.Parquet && !transfer.ParquetAvailable {
		return nil, 0, transfer.Options{}, &RunError{Kind: ErrorUnsupported, Message: "Parquet needs a core built with DuckDB"}
	}
	if _, err := opts.DataformatOptions(format); err != nil {
		return nil, 0, transfer.Options{}, transferRunError(transfer.Classify(err))
	}
	return spec, format, opts, nil
}

func (r *exportRunner) checkConnection(ctx context.Context, id string, spec *queravuev1.ExportSpec) error {
	conn, err := r.Connections.Get(ctx, id)
	if err != nil {
		return &RunError{Kind: ErrorMapping, Message: "the job's connection no longer exists"}
	}
	for _, d := range r.Connections.Engines() {
		if d.ID != conn.EngineID {
			continue
		}
		needed := engine.CapExecute
		if spec.GetSource().GetCollection() != nil {
			needed = engine.CapDocumentStore
		}
		if !d.HasCapability(needed) {
			return &RunError{Kind: ErrorUnsupported, Message: "this connection cannot run that export"}
		}
	}
	return nil
}

func collectionExport(spec *queravuev1.ExportSpec, format transfer.Format, opts transfer.Options, parquet transfer.ParquetConfig) transfer.CollectionExport {
	src := spec.GetSource().GetCollection()
	return transfer.CollectionExport{
		Collection: src.GetCollection(), Filter: src.GetFilterEjson(), Sort: src.GetSortEjson(),
		Projection: src.GetProjectionEjson(), FieldPaths: src.GetFieldPaths(),
		Format: format, Options: opts, Parquet: parquet,
	}
}

func (r *exportRunner) Run(ctx context.Context, job Job, env *RunEnv) (RunResult, error) {
	spec, format, opts, err := exportSpecOf(job)
	if err != nil {
		return RunResult{}, err
	}
	conn, _, release, err := r.Connections.OpenReleasing(ctx, job.ConnectionID)
	if err != nil {
		return RunResult{}, exportRunError(ctx, err)
	}
	defer func() {
		_ = conn.Close()
		if release != nil {
			release()
		}
	}()
	env.Log.Log(LevelInfo, "connected")

	dir, base, err := r.outputTarget(spec, job, env, format)
	if err != nil {
		return RunResult{}, err
	}
	tmp, err := os.CreateTemp(dir, "."+base+".*.part")
	if err != nil {
		return RunResult{}, &RunError{Kind: ErrorFileMissing, Message: "the output file cannot be created"}
	}
	keep := false
	defer func() {
		if !keep {
			_ = tmp.Close()
			_ = os.Remove(tmp.Name())
		}
	}()
	run := transfer.NewExportRun(
		func(chunk []byte) error {
			if _, err := tmp.Write(chunk); err != nil {
				return fmt.Errorf("write output file: %w", err)
			}
			return nil
		},
		func(rows, bytes uint64) error {
			env.Log.Log(LevelInfo, fmt.Sprintf("exported %d rows, %d bytes", rows, bytes))
			return nil
		},
	)
	err = r.write(ctx, conn, spec, format, opts, run)
	var rows, bytes uint64
	if err == nil {
		rows, bytes, err = run.Finish()
	} else {
		rows, bytes = run.Totals()
	}
	partial := RunSummary{Rows: rows, Bytes: bytes}
	if err == nil {
		err = tmp.Sync()
	}
	if cerr := tmp.Close(); err == nil && cerr != nil {
		err = cerr
	}
	if err != nil {
		return RunResult{Summary: partial}, exportRunError(ctx, err)
	}
	final, err := moveIntoPlace(tmp.Name(), dir, base)
	if err != nil {
		return RunResult{Summary: partial}, err
	}
	keep = true
	rel, ok := r.Roots.Relative(spec.GetOutputRootId(), final)
	if !ok {
		_ = os.Remove(final)
		return RunResult{Summary: partial}, &RunError{Kind: ErrorPathEscapesRoot, Message: "the path leaves the output folder"}
	}
	partial.OutputPath = rel
	env.Log.Log(LevelInfo, fmt.Sprintf("wrote %s (%d rows, %d bytes)", rel, rows, bytes))
	r.pruneOlder(ctx, spec, job, env, rel)
	return RunResult{Summary: partial}, nil
}

func (r *exportRunner) outputTarget(spec *queravuev1.ExportSpec, job Job, env *RunEnv, format transfer.Format) (dir, base string, err error) {
	zone := time.UTC
	if job.TimeZone != "" {
		if loc, lerr := time.LoadLocation(job.TimeZone); lerr == nil {
			zone = loc
		}
	}
	name, nerr := expandName(spec.GetNameTemplate(), nameParts{job: job.Name, run: env.RunID, ext: format.Extension(), at: env.Clock.Now().In(zone)})
	if nerr != nil {
		return "", "", &RunError{Kind: ErrorMapping, Message: nerr.Error()}
	}
	abs, err := r.Roots.Resolve(spec.GetOutputRootId(), name)
	if err != nil {
		return "", "", err
	}
	return filepath.Dir(abs), name, nil
}

func (r *exportRunner) write(ctx context.Context, conn engine.Conn, spec *queravuev1.ExportSpec, format transfer.Format, opts transfer.Options, run *transfer.ExportRun) error {
	switch src := spec.GetSource().GetSource().(type) {
	case *queravuev1.ExportSource_Table:
		dialect, _ := sqldialect.Of(conn)
		e := transfer.TableExport{
			Table: src.Table.GetTable(), Filter: src.Table.GetFilter(), Sort: src.Table.GetSort(), Columns: src.Table.GetColumns(),
			Format: format, Options: opts, Parquet: r.Parquet,
		}
		stmt, err := e.Statement(dialect)
		if err != nil {
			return err
		}
		return transfer.ExportTable(ctx, conn, dialect, e, stmt, run)
	case *queravuev1.ExportSource_Collection:
		return transfer.ExportCollection(ctx, conn, collectionExport(spec, format, opts, r.Parquet), run)
	case *queravuev1.ExportSource_SavedQuery:
		return r.exportSavedQuery(ctx, conn, src.SavedQuery, format, opts, run)
	}
	return &RunError{Kind: ErrorMapping, Message: "choose what to export"}
}

func (r *exportRunner) exportSavedQuery(ctx context.Context, conn engine.Conn, ref *queravuev1.WorkspaceFileRef, format transfer.Format, opts transfer.Options, run *transfer.ExportRun) error {
	file, err := r.Workspace.Read(ref.GetRootId(), ref.GetPath())
	if err != nil {
		var werr *workspace.Error
		if errors.As(err, &werr) && werr.Kind == workspace.KindPathEscapesRoot {
			return &RunError{Kind: ErrorPathEscapesRoot, Message: "the saved query path leaves its folder"}
		}
		return &RunError{Kind: ErrorFileMissing, Message: "the saved query cannot be read"}
	}
	dialect, _ := sqldialect.Of(conn)
	ex, ok := engine.As[engine.Executor](conn)
	if !ok || dialect == nil {
		return &RunError{Kind: ErrorUnsupported, Message: "this connection cannot execute statements"}
	}
	text := strings.TrimSpace(strings.TrimRight(strings.TrimSpace(file.Content), ";"))
	var sink *transfer.RowsToWriter
	defer func() { sink.Abort() }()
	sink = &transfer.RowsToWriter{Ctx: ctx, Run: run, NewFile: func(cols []engine.Column) (dataformat.Writer, error) {
		return transfer.NewRowWriter(run.Output(), transfer.RowFormat{
			Format: format, Options: opts, Dialect: dialect, Target: sqldialect.Target{Table: "export"},
			Design: transfer.DesignOfColumns(cols), Parquet: r.Parquet,
		})
	}}
	if _, err := ex.Execute(ctx, engine.Statement{SQL: text}, sink); err != nil {
		return err
	}
	return sink.Close()
}

func moveIntoPlace(tmpPath, dir, base string) (string, error) {
	for n := 1; n <= maxClashSuffix; n++ {
		name := base
		if n > 1 {
			name = clashName(base, n)
		}
		final := filepath.Join(dir, name)
		if _, err := os.Lstat(final); err == nil {
			continue
		}
		if err := os.Rename(tmpPath, final); err != nil {
			return "", &RunError{Kind: ErrorFileMissing, Message: "the output file cannot be moved into place"}
		}
		return final, nil
	}
	return "", &RunError{Kind: ErrorFileMissing, Message: "too many files share the output name"}
}

// pruneOlder deletes this job's older outputs beyond keep_last_n. Only paths
// recorded by the job's own runs are touched, and only regular files that still
// resolve inside the root.
func (r *exportRunner) pruneOlder(ctx context.Context, spec *queravuev1.ExportSpec, job Job, env *RunEnv, current string) {
	limit := int(spec.GetKeepLastN())
	if limit == 0 || env.Outputs == nil {
		return
	}
	recorded, err := env.Outputs.OutputPaths(ctx, job.ID)
	if err != nil {
		env.Log.Log(LevelWarn, "could not list earlier outputs to prune")
		return
	}
	kept, deleted := 1, 0
	seen := map[string]bool{current: true}
	for _, rel := range recorded {
		if seen[rel] {
			continue
		}
		seen[rel] = true
		abs, err := r.Roots.Resolve(spec.GetOutputRootId(), rel)
		if err != nil {
			continue
		}
		info, err := os.Lstat(abs)
		if err != nil || !info.Mode().IsRegular() {
			continue
		}
		if kept < limit {
			kept++
			continue
		}
		if os.Remove(abs) == nil {
			deleted++
		}
	}
	if deleted > 0 {
		env.Log.Log(LevelInfo, fmt.Sprintf("removed %d older outputs (keeping the newest %d)", deleted, limit))
	}
}

func exportRunError(ctx context.Context, err error) error {
	var runErr *RunError
	switch {
	case errors.As(err, &runErr):
		return runErr
	case errors.Is(err, context.Canceled) || ctx.Err() != nil && errors.Is(ctx.Err(), context.Canceled):
		return &RunError{Kind: ErrorCanceled, Message: "the export was canceled"}
	case errors.Is(err, context.DeadlineExceeded):
		return &RunError{Kind: ErrorTimeout, Message: "the export timed out"}
	}
	var engineErr *engine.Error
	if errors.As(err, &engineErr) {
		return transferRunError(transfer.Classify(err))
	}
	var typed *transfer.Error
	if errors.As(err, &typed) {
		return transferRunError(typed)
	}
	return &RunError{Kind: ErrorServer, Message: "the export failed"}
}

var transferErrorKinds = map[transfer.ErrorKind]ErrorKind{
	transfer.KindServer: ErrorServer, transfer.KindParse: ErrorParse, transfer.KindMapping: ErrorMapping,
	transfer.KindConstraint: ErrorConstraint, transfer.KindConfirmationRequired: ErrorConfirmationRequired,
	transfer.KindAuth: ErrorAuth, transfer.KindNetwork: ErrorNetwork, transfer.KindTimeout: ErrorTimeout,
	transfer.KindCanceled: ErrorCanceled, transfer.KindUnsupported: ErrorUnsupported,
}

func transferRunError(e *transfer.Error) *RunError {
	return &RunError{Kind: transferErrorKinds[e.Kind], Message: e.Message}
}
