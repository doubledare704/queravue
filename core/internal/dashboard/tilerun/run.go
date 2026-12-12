package tilerun

import (
	"context"
	"errors"
	"time"

	"github.com/doubledare704/queravue/core/internal/dashboard"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

// Bounds caps one run (ADR 0038 §4).
type Bounds struct {
	Rows    int
	Bytes   int
	Timeout time.Duration
}

// BoundsFor applies a request's limits: it may lower the defaults, never raise them.
func BoundsFor(limitRows, timeoutMS uint32, production bool) Bounds {
	b := Bounds{Rows: dashboard.MaxRows, Bytes: dashboard.MaxResultBytes, Timeout: dashboard.DefaultTimeout}
	if production {
		b.Timeout = dashboard.ProductionTimeout
	}
	if limitRows > 0 && int(limitRows) < b.Rows {
		b.Rows = int(limitRows)
	}
	if asked := time.Duration(timeoutMS) * time.Millisecond; timeoutMS > 0 && asked < b.Timeout {
		b.Timeout = max(asked, dashboard.MinTimeout)
	}
	return b
}

// Target is the open connection a SQL tile runs on.
type Target struct {
	Conn       engine.Conn
	Lexer      sqlsplit.Dialect
	DialectID  string
	Production bool
}

// Engines whose read-only context code can escape, so production tiles also
// need a verified read-only account (ADR 0038 §3).
var contextEscapable = map[string]bool{"oracle": true}

type executeFunc func(context.Context, engine.Statement, engine.RowSink) (engine.Summary, error)

// RunSQL runs text as a tile on t.
func RunSQL(ctx context.Context, t Target, text string, b Bounds) (*queravuev1.ChartData, *queravuev1.DashboardError) {
	stmt, refusal := Guard(t.Lexer, text)
	if refusal != "" {
		return nil, Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_READ_ONLY, refusal, "Aggregate with a single SELECT; tiles never change data.")
	}
	runCtx, cancel := context.WithTimeout(ctx, b.Timeout)
	defer cancel()
	started := time.Now()
	execute, failure := executorFor(runCtx, t)
	if failure != nil {
		return nil, timeoutOr(runCtx, ctx, failure)
	}
	sink := newCappedSink(b)
	_, err := execute(runCtx, engine.Statement{SQL: stmt}, sink)
	if err != nil {
		return nil, timeoutOr(runCtx, ctx, queryFailure(err))
	}
	return sink.finish(started), nil
}

func executorFor(ctx context.Context, t Target) (executeFunc, *queravuev1.DashboardError) {
	readOnly, enforced := engine.As[engine.ReadOnlyExecutor](t.Conn)
	if t.Production && (!enforced || contextEscapable[t.DialectID]) && !accountVerified(ctx, t.Conn) {
		return nil, Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE,
			"this engine cannot enforce a read-only context and the connection's account is not verified read-only",
			"Connect with an account that can only read (SELECT and VIEW permissions).")
	}
	if enforced {
		return readOnly.ExecuteReadOnly, nil
	}
	ex, ok := engine.As[engine.Executor](t.Conn)
	if !ok {
		return nil, Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE, "this connection cannot run SQL", "")
	}
	return ex.Execute, nil
}

func accountVerified(ctx context.Context, c engine.Conn) bool {
	v, ok := engine.As[engine.ReadOnlyAccountVerifier](c)
	if !ok {
		return false
	}
	readOnly, err := v.AccountIsReadOnly(ctx)
	return err == nil && readOnly
}

// Failure builds an in-band error.
func Failure(kind queravuev1.DashboardErrorKind, message, hint string) *queravuev1.DashboardError {
	return &queravuev1.DashboardError{Kind: kind, Message: message, Hint: hint}
}

func queryFailure(err error) *queravuev1.DashboardError {
	msg := err.Error()
	if ee, ok := errors.AsType[*engine.Error](err); ok && ee.Msg != "" {
		msg = ee.Msg
	}
	return Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_QUERY_FAILED, msg, "")
}

func timeoutOr(runCtx, parent context.Context, failure *queravuev1.DashboardError) *queravuev1.DashboardError {
	if errors.Is(runCtx.Err(), context.DeadlineExceeded) && parent.Err() == nil {
		return Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TIMEOUT, "the tile query ran past its timeout and was cancelled", "Aggregate in SQL or raise the tile timeout.")
	}
	return failure
}
