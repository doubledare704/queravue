package tasks

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"sync/atomic"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/shell"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

const maxInlineScriptBytes = 1 << 20

// ScriptConnections is what the script runner needs from saved connections.
type ScriptConnections interface {
	Get(ctx context.Context, id string) (connections.Connection, error)
	Engines() []engine.Descriptor
	OpenReleasing(ctx context.Context, id string) (engine.Conn, engine.Descriptor, func(), error)
}

// ScriptFiles reads workspace files.
type ScriptFiles interface {
	Read(rootID, rel string) (*workspace.File, error)
}

// ScriptRunner runs SCRIPT jobs: SQL statement by statement on one
// connection, Mongo scripts in the shell runtime (ADR 0031).
type ScriptRunner struct {
	conns ScriptConnections
	files ScriptFiles
}

// NewScriptRunner returns the SCRIPT runner.
func NewScriptRunner(conns ScriptConnections, files ScriptFiles) *ScriptRunner {
	return &ScriptRunner{conns: conns, files: files}
}

// Kind implements Runner.
func (r *ScriptRunner) Kind() Kind { return KindScript }

type scriptSource struct {
	text string
	hash string
}

func (r *ScriptRunner) load(spec *queravuev1.ScriptSpec) (scriptSource, *RunError) {
	if f := spec.GetFile(); f != nil {
		file, err := r.files.Read(f.GetRootId(), f.GetPath())
		if err != nil {
			return scriptSource{}, &RunError{Kind: ErrorUnsupported, Message: "the script file cannot be read: " + workspaceReason(err)}
		}
		return scriptSource{text: file.Content, hash: HashText(file.Content)}, nil
	}
	text := spec.GetInlineText()
	if strings.TrimSpace(text) == "" {
		return scriptSource{}, &RunError{Message: "a script job needs a workspace file or script text"}
	}
	if len(text) > maxInlineScriptBytes {
		return scriptSource{}, &RunError{Message: "inline script text is at most 1 MiB; use a workspace file"}
	}
	return scriptSource{text: text, hash: HashText(text)}, nil
}

func workspaceReason(err error) string {
	var we *workspace.Error
	if errors.As(err, &we) {
		return we.Error()
	}
	return "unreadable"
}

type scriptTarget struct {
	production bool
	mongo      bool
	lexer      sqlsplit.Dialect
}

func (r *ScriptRunner) target(ctx context.Context, connectionID string) (scriptTarget, error) {
	c, err := r.conns.Get(ctx, connectionID)
	if err != nil {
		return scriptTarget{}, &RunError{Message: "the connection of this job no longer exists"}
	}
	t := scriptTarget{production: c.Production, lexer: sqlsplit.Postgres}
	for _, d := range r.conns.Engines() {
		if d.ID != c.EngineID {
			continue
		}
		t.mongo = d.HasCapability(engine.CapShell)
		if l, ok := lexerOfFamily[d.Family]; ok {
			t.lexer = l
		}
	}
	return t, nil
}

var lexerOfFamily = map[string]sqlsplit.Dialect{
	"postgres": sqlsplit.Postgres, "sqlite": sqlsplit.SQLite, "mysql": sqlsplit.MySQL, "mssql": sqlsplit.MSSQL,
	"clickhouse": sqlsplit.ClickHouse, "oracle": sqlsplit.Oracle, "duckdb": sqlsplit.DuckDB,
}

func scriptSpecOf(job *queravuev1.Job) *queravuev1.ScriptSpec { return job.GetScript() }

// Validate implements Runner: the source must be readable.
func (r *ScriptRunner) Validate(ctx context.Context, job Job) error {
	spec, ok := job.Spec.(*queravuev1.ScriptSpec)
	if !ok || spec == nil {
		return &RunError{Message: "a script job needs its script settings"}
	}
	if _, err := r.load(spec); err != nil {
		return err
	}
	if _, err := r.target(ctx, job.ConnectionID); err != nil {
		return err
	}
	return nil
}

// Assess implements Assessor: what the script would do, and whether saving it
// on this connection needs a confirmation.
func (r *ScriptRunner) Assess(ctx context.Context, job *queravuev1.Job) (Assessment, error) {
	spec := scriptSpecOf(job)
	if spec == nil {
		return Assessment{}, &RunError{Message: "a script job needs its script settings"}
	}
	src, lerr := r.load(spec)
	if lerr != nil {
		return Assessment{}, lerr
	}
	t, err := r.target(ctx, job.GetConnectionId())
	if err != nil {
		return Assessment{}, err
	}
	a := Assessment{ContentHash: src.hash}
	canWrite := true
	if t.mongo {
		a.Classes = []string{ClassMongo}
		a.Effects = []string{"a Mongo script, which can always write"}
	} else {
		c := ClassifyScript(t.lexer, src.text)
		a.Classes, a.Effects, canWrite = c.Classes(), c.Effects(), c.CanWrite()
	}
	switch {
	case canWrite && !spec.GetAllowWrites():
		a.Effects = append(a.Effects, "writes are not allowed for this job, so a writing statement stops the run")
	case canWrite && t.production:
		a.NeedsConfirmation = true
	}
	return a, nil
}

// Run implements Runner.
func (r *ScriptRunner) Run(ctx context.Context, job Job, env *RunEnv) (RunResult, error) {
	spec, ok := job.Spec.(*queravuev1.ScriptSpec)
	if !ok || spec == nil {
		return RunResult{}, &RunError{Kind: ErrorInternal, Message: "the job has no script settings"}
	}
	src, lerr := r.load(spec)
	if lerr != nil {
		return RunResult{}, lerr
	}
	t, err := r.target(ctx, job.ConnectionID)
	if err != nil {
		return RunResult{}, err
	}
	if t.production && spec.GetAllowWrites() && (t.mongo || ClassifyScript(t.lexer, src.text).CanWrite()) {
		if perr := PinProblem(job.Pin, src.hash); perr != nil {
			return RunResult{}, perr
		}
	}
	conn, desc, release, oerr := r.conns.OpenReleasing(ctx, job.ConnectionID)
	if oerr != nil {
		return RunResult{}, mapEngineError(ctx, oerr, "connect")
	}
	defer func() {
		_ = conn.Close()
		if release != nil {
			release()
		}
	}()
	env.Log.Log(LevelInfo, fmt.Sprintf("connected to %s", desc.DisplayName))
	if t.mongo {
		return r.runMongo(ctx, conn, job, spec, src, t, env)
	}
	return r.runSQL(ctx, conn, spec, src, t, env)
}

type discardSink struct{ rows uint64 }

func (s *discardSink) Columns([]engine.Column) error { return nil }

func (s *discardSink) Batch(rows [][]engine.Value) error {
	s.rows += uint64(len(rows))
	return nil
}

func (r *ScriptRunner) runSQL(ctx context.Context, conn engine.Conn, spec *queravuev1.ScriptSpec, src scriptSource, t scriptTarget, env *RunEnv) (RunResult, error) {
	exec, ok := engine.As[engine.Executor](conn)
	if !ok {
		return RunResult{}, &RunError{Kind: ErrorUnsupported, Message: "this connection cannot run SQL"}
	}
	lexer := t.lexer
	if d, ok := sqldialect.Of(conn); ok {
		lexer = d.Lexer()
	}
	ranges := sqlsplit.Split(lexer, src.text)
	env.Log.Log(LevelInfo, fmt.Sprintf("script has %d statements", len(ranges)))
	var summary RunSummary
	for i, rg := range ranges {
		if err := ctx.Err(); err != nil {
			return RunResult{Summary: summary}, mapContextError(err)
		}
		stmt := rg.Text(src.text)
		if !spec.GetAllowWrites() && classifyStatement(lexer, stmt) != ClassRead {
			env.Log.Log(LevelError, fmt.Sprintf("statement %d would write; stopped before running it", i+1))
			return RunResult{Summary: summary}, &RunError{Kind: ErrorWriteNotAllowed,
				Message: fmt.Sprintf("statement %d of %d would write, and writes are not allowed for this job", i+1, len(ranges))}
		}
		sink := &discardSink{}
		started := time.Now()
		res, err := exec.Execute(ctx, engine.Statement{SQL: stmt}, sink)
		if err != nil {
			env.Log.Log(LevelError, fmt.Sprintf("statement %d of %d failed after %s", i+1, len(ranges), time.Since(started).Round(time.Millisecond)))
			return RunResult{Summary: summary}, mapEngineError(ctx, err, fmt.Sprintf("statement %d of %d", i+1, len(ranges)))
		}
		summary.Statements++
		rows := sink.rows + uint64(max(res.RowsAffected, 0))
		summary.Rows += rows
		env.Log.Log(LevelInfo, fmt.Sprintf("statement %d of %d ok: %d rows, %s", i+1, len(ranges), rows, time.Since(started).Round(time.Millisecond)))
	}
	return RunResult{Summary: summary}, nil
}

func classifyStatement(d sqlsplit.Dialect, stmt string) string {
	c := ClassifyScript(d, stmt)
	switch {
	case c.DDL > 0:
		return ClassDDL
	case c.Write > 0:
		return ClassWrite
	}
	return ClassRead
}

type shellCounter struct {
	results uint64
	prints  uint64
}

func (s *shellCounter) Print(shell.Level, string) { s.prints++ }
func (s *shellCounter) Result(shell.Result)       { s.results++ }

func (r *ScriptRunner) runMongo(ctx context.Context, conn engine.Conn, job Job, spec *queravuev1.ScriptSpec, src scriptSource, t scriptTarget, env *RunEnv) (RunResult, error) {
	backend, ok := engine.As[engine.ShellBackend](conn)
	if !ok {
		return RunResult{}, &RunError{Kind: ErrorUnsupported, Message: "this connection cannot run shell scripts"}
	}
	guard := &readOnlyBackend{inner: backend}
	if !spec.GetAllowWrites() {
		backend = guard
	}
	database := ""
	if c, err := r.conns.Get(ctx, job.ConnectionID); err == nil {
		database = c.Params["database"]
	}
	sh, err := shell.New(backend, shell.Options{Database: database, Production: t.production, OutputCap: -1})
	if err != nil {
		return RunResult{}, &RunError{Kind: ErrorInternal, Message: "the shell runtime did not start"}
	}
	defer sh.Close()
	sink := &shellCounter{}
	env.Log.Log(LevelInfo, "script started")
	dur, serr := sh.Eval(ctx, src.text, true, sink)
	summary := RunSummary{Rows: sink.results}
	if guard.blocked.Load() {
		env.Log.Log(LevelError, "a write was attempted and stopped before it ran")
		return RunResult{Summary: summary}, &RunError{Kind: ErrorWriteNotAllowed, Message: "the script tried to write, and writes are not allowed for this job"}
	}
	if serr != nil {
		env.Log.Log(LevelError, fmt.Sprintf("script failed after %s", dur.Round(time.Millisecond)))
		return RunResult{Summary: summary}, mapShellError(ctx, serr)
	}
	env.Log.Log(LevelInfo, fmt.Sprintf("script finished in %s: %d results, %d printed lines", dur.Round(time.Millisecond), sink.results, sink.prints))
	return RunResult{Summary: summary}, nil
}

func mapContextError(err error) *RunError {
	if errors.Is(err, context.DeadlineExceeded) {
		return &RunError{Kind: ErrorTimeout, Message: "the script timed out"}
	}
	return &RunError{Kind: ErrorCanceled, Message: "the run was canceled"}
}

func mapShellError(ctx context.Context, e *shell.Error) error {
	if err := ctx.Err(); err != nil {
		return mapContextError(err)
	}
	if e.Kind == shell.KindCanceled {
		return &RunError{Kind: ErrorCanceled, Message: "the run was canceled"}
	}
	where := ""
	if e.Line > 0 {
		where = fmt.Sprintf(" at line %d", e.Line)
	}
	switch e.Kind {
	case shell.KindSyntax:
		return &RunError{Kind: ErrorParse, Message: "the script has a syntax error" + where}
	case shell.KindTimeout:
		return &RunError{Kind: ErrorTimeout, Message: "the script timed out"}
	case shell.KindServer:
		return &RunError{Kind: ErrorServer, Message: "the server rejected a command" + where}
	case shell.KindUnsupported:
		return &RunError{Kind: ErrorUnsupported, Message: "the script uses something this connection does not support" + where}
	}
	return &RunError{Kind: ErrorInternal, Message: "the script failed" + where}
}

func mapEngineError(ctx context.Context, err error, what string) error {
	if cerr := ctx.Err(); cerr != nil {
		return mapContextError(cerr)
	}
	var ee *engine.Error
	if !errors.As(err, &ee) {
		return &RunError{Kind: ErrorServer, Message: what + " failed"}
	}
	kind := ErrorServer
	switch ee.Kind {
	case engine.KindAuth:
		kind = ErrorAuth
	case engine.KindNetwork, engine.KindTLS, engine.KindConnectionLost:
		kind = ErrorNetwork
	case engine.KindSSHHostKeyUnknown, engine.KindSSHHostKeyChanged, engine.KindSSHAuth:
		kind = ErrorTunnelLost
	case engine.KindTimeout:
		kind = ErrorTimeout
	case engine.KindCanceled:
		kind = ErrorCanceled
	case engine.KindSQL, engine.KindParse, engine.KindConflict, engine.KindNotFound, engine.KindInvalidConfig, engine.KindUnsupported:
		kind = ErrorConstraint
	}
	return &RunError{Kind: kind, Message: what + " failed (" + string(kind) + ")"}
}

var readCommands = map[string]bool{
	"find": true, "aggregate": true, "count": true, "distinct": true, "getmore": true, "killcursors": true,
	"listcollections": true, "listindexes": true, "listdatabases": true, "ping": true, "dbstats": true,
	"collstats": true, "buildinfo": true, "hello": true, "ismaster": true, "serverstatus": true, "explain": true,
}

type readOnlyBackend struct {
	inner   engine.ShellBackend
	blocked atomic.Bool
}

func (b *readOnlyBackend) refuse(what string) error {
	b.blocked.Store(true)
	return engine.Errorf(engine.KindUnsupported, "script", what, "writes are not allowed for this job")
}

func firstKey(command engine.Document) string {
	s := strings.TrimLeft(command, " \t\r\n{")
	if !strings.HasPrefix(s, `"`) {
		return ""
	}
	end := strings.Index(s[1:], `"`)
	if end < 0 {
		return ""
	}
	return strings.ToLower(s[1 : 1+end])
}

func writesInPipeline(text string) bool {
	return strings.Contains(text, `"$out"`) || strings.Contains(text, `"$merge"`)
}

func (b *readOnlyBackend) RunCommand(ctx context.Context, database string, command engine.Document) (engine.Document, error) {
	if !readCommands[firstKey(command)] || writesInPipeline(command) {
		return "", b.refuse("command")
	}
	return b.inner.RunCommand(ctx, database, command)
}

func (b *readOnlyBackend) OpenCursor(ctx context.Context, spec engine.CursorSpec) (engine.DocCursor, error) {
	if writesInPipeline(spec.Pipeline) {
		return nil, b.refuse("cursor")
	}
	return b.inner.OpenCursor(ctx, spec)
}
