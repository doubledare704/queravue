package api

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/session"
)

// ExplainService implements queravuev1.ExplainServiceServer.
type ExplainService struct {
	queravuev1.UnimplementedExplainServiceServer

	sessions    *session.Manager
	connections *connections.Service
	history     *history.Store
	log         *slog.Logger
}

// NewExplainService returns a ExplainService backed by s and c. connections may be
// nil, in which case no connection counts as production.
func NewExplainService(s *session.Manager, c *connections.Service, log *slog.Logger) *ExplainService {
	if log == nil {
		log = slog.Default()
	}
	return &ExplainService{sessions: s, connections: c, log: log}
}

// SetHistory records analysed statements in the query history.
func (e *ExplainService) SetHistory(h *history.Store) { e.history = h }

// GetExplainOptions implements the RPC.
func (e *ExplainService) GetExplainOptions(_ context.Context, req *queravuev1.GetExplainOptionsRequest) (*queravuev1.GetExplainOptionsResponse, error) {
	_, ex, err := e.explainer(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	opts := ex.ExplainOptions()
	out := &queravuev1.GetExplainOptionsResponse{AnalyzeWrites: opts.AnalyzeWrites}
	modes := opts.Modes
	if !slices.Contains(modes, engine.ExplainEstimate) {
		modes = append([]engine.ExplainMode{engine.ExplainEstimate}, modes...)
	}
	for _, m := range modes {
		out.Modes = append(out.Modes, queravuev1.ExplainMode(m)) //nolint:gosec // engine modes mirror the proto numbers
	}
	return out, nil
}

// Explain implements the RPC.
func (e *ExplainService) Explain(ctx context.Context, req *queravuev1.ExplainRequest) (*queravuev1.ExplainResponse, error) {
	sess, ex, err := e.explainer(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	mode := engine.ExplainMode(req.GetMode())
	if mode == 0 {
		mode = engine.ExplainEstimate
	}
	opts := ex.ExplainOptions()
	if !slices.Contains(opts.Modes, mode) {
		return explainFailure(queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_UNSUPPORTED, "this connection cannot explain in that mode", ""), nil
	}
	call, bad := e.prepare(sess, req.GetTarget())
	if bad != nil {
		return &queravuev1.ExplainResponse{Result: &queravuev1.ExplainResponse_Error{Error: bad}}, nil
	}
	call.request.Mode = mode
	if mode == engine.ExplainAnalyze {
		if bad := e.checkAnalyze(ctx, sess, opts, call, req.GetConfirmed()); bad != nil {
			return &queravuev1.ExplainResponse{Result: &queravuev1.ExplainResponse_Error{Error: bad}}, nil
		}
	}

	runCtx, finish, err := sess.Begin(ctx)
	switch {
	case errors.Is(err, session.ErrBusy):
		return nil, status.Error(codes.FailedPrecondition, "the session is already running a statement")
	case err != nil:
		return nil, status.Error(codes.NotFound, "session not found")
	}
	defer finish()

	started := time.Now()
	plan, err := ex.Explain(runCtx, call.request)
	if mode == engine.ExplainAnalyze {
		e.record(sess, call.historyText, started, err)
	}
	if err != nil {
		if ctx.Err() != nil {
			return nil, status.FromContextError(ctx.Err()).Err()
		}
		return &queravuev1.ExplainResponse{Result: &queravuev1.ExplainResponse_Error{Error: e.explainError(runCtx, err)}}, nil
	}
	result := explain.Analyze(runCtx, plan, e.lookups(sess, call.database))
	return &queravuev1.ExplainResponse{Result: &queravuev1.ExplainResponse_Plan{Plan: explain.ToProto(result)}}, nil
}

func (e *ExplainService) explainer(sessionID string) (*session.Session, engine.Explainer, error) {
	sess, err := e.sessions.Get(sessionID)
	if err != nil {
		return nil, nil, status.Error(codes.NotFound, "session not found")
	}
	ex, ok := engine.As[engine.Explainer](sess.Conn)
	if !ok || !sess.Desc.HasCapability(engine.CapExplain) {
		return nil, nil, status.Error(codes.FailedPrecondition, "this connection cannot explain statements")
	}
	return sess, ex, nil
}

type explainCall struct {
	request     engine.ExplainRequest
	class       explain.StatementClass
	keyword     string
	database    string
	historyText string
}

func (e *ExplainService) prepare(sess *session.Session, target *queravuev1.ExplainTarget) (explainCall, *queravuev1.ExplainError) {
	switch t := target.GetTarget().(type) {
	case *queravuev1.ExplainTarget_Sql:
		return prepareSQL(sess, t.Sql)
	case *queravuev1.ExplainTarget_Mongo:
		return prepareMongo(t.Mongo)
	default:
		return explainCall{}, explainInvalid("name a SQL statement or a Mongo command to explain")
	}
}

func prepareSQL(sess *session.Session, t *queravuev1.SqlExplainTarget) (explainCall, *queravuev1.ExplainError) {
	if sess.Dialect == nil {
		return explainCall{}, explainInvalid("this connection does not run SQL")
	}
	lexer := sess.Dialect.Lexer()
	stmt, err := explain.SingleStatement(lexer, t.GetText())
	if err != nil {
		return explainCall{}, explainInvalid(err.Error())
	}
	return explainCall{
		request:     engine.ExplainRequest{SQL: &engine.SQLExplainTarget{Text: stmt, Database: t.GetDatabase()}},
		class:       explain.ClassifySQL(lexer, stmt),
		keyword:     explain.FirstWord(lexer, stmt),
		database:    t.GetDatabase(),
		historyText: stmt,
	}, nil
}

func prepareMongo(t *queravuev1.MongoExplainTarget) (explainCall, *queravuev1.ExplainError) {
	if !explain.IsMongoExplainCommand(t.GetCommand()) {
		return explainCall{}, explainInvalid(fmt.Sprintf("%q cannot be explained; use find, aggregate, count, distinct, update or delete", t.GetCommand()))
	}
	if t.GetCollection() == "" {
		return explainCall{}, explainInvalid("name the collection to explain")
	}
	return explainCall{
		request: engine.ExplainRequest{Mongo: &engine.MongoExplainTarget{
			Database: t.GetDatabase(), Collection: t.GetCollection(), Command: t.GetCommand(), BodyJSON: t.GetBodyJson(),
		}},
		class:       explain.ClassRead,
		database:    t.GetDatabase(),
		historyText: mongoHistoryText(t),
	}, nil
}

func mongoHistoryText(t *queravuev1.MongoExplainTarget) string {
	body := t.GetBodyJson()
	if t.GetCommand() == "update" || t.GetCommand() == "delete" {
		body = "…"
	}
	return fmt.Sprintf("db.%s.%s(%s)", t.GetCollection(), t.GetCommand(), body)
}

func (e *ExplainService) checkAnalyze(ctx context.Context, sess *session.Session, opts engine.ExplainOptions, call explainCall, confirmed bool) *queravuev1.ExplainError {
	if call.class == explain.ClassDDL {
		return explainFailureError(queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_UNSUPPORTED, "schema changes are never run to measure them; use the estimated plan", "")
	}
	write := call.class == explain.ClassWrite
	if write && !opts.AnalyzeWrites {
		return explainFailureError(queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_UNSUPPORTED, "this connection cannot measure a statement that writes; use the estimated plan", "")
	}
	production := isProduction(ctx, e.connections, sess)
	if confirmed || !write && !production {
		return nil
	}
	statement := "the statement"
	if call.keyword != "" {
		statement = "the " + call.keyword + " statement"
	}
	operation := "run " + statement
	if production {
		operation += " on a production connection"
	}
	if write {
		operation += " inside a transaction that is rolled back"
	}
	return explainFailureError(queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED, "Analysing runs the statement. Confirm to continue.", operation)
}

func (e *ExplainService) lookups(sess *session.Session, database string) explain.Lookups {
	l := explain.Lookups{Database: database}
	l.Stats, _ = engine.As[engine.StatsProvider](sess.Conn)
	l.Indexes, _ = engine.As[engine.IndexManager](sess.Conn)
	return l
}

func (e *ExplainService) record(sess *session.Session, text string, started time.Time, err error) {
	if e.history == nil {
		return
	}
	entry := history.Entry{ConnectionID: sess.ConnectionID, QueryText: text, StartedAt: started, Duration: time.Since(started)}
	if err != nil {
		entry.Error = "failed"
		var ee *engine.Error
		if errors.As(err, &ee) {
			entry.Error = ee.Msg
		}
	}
	_, _ = e.history.Append(context.Background(), entry)
}

func (e *ExplainService) explainError(ctx context.Context, err error) *queravuev1.ExplainError {
	if errors.Is(ctx.Err(), context.DeadlineExceeded) {
		return explainFailureError(queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_TIMEOUT, "the explain took too long", "")
	}
	var ee *engine.Error
	if !errors.As(err, &ee) {
		e.log.Error("explain", "err", err)
		if ctx.Err() != nil {
			return explainFailureError(queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_CANCELED, "the explain was cancelled", "")
		}
		return explainFailureError(queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_SERVER, "the explain failed", "")
	}
	kinds := map[engine.Kind]queravuev1.ExplainErrorKind{
		engine.KindCanceled:             queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_CANCELED,
		engine.KindTimeout:              queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_TIMEOUT,
		engine.KindUnsupported:          queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_UNSUPPORTED,
		engine.KindParse:                queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_INVALID,
		engine.KindInvalidConfig:        queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_INVALID,
		engine.KindConfirmationRequired: queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED,
	}
	kind, ok := kinds[ee.Kind]
	if !ok {
		kind = queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_SERVER
	}
	return explainFailureError(kind, ee.Msg, "")
}

func explainInvalid(msg string) *queravuev1.ExplainError {
	return explainFailureError(queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_INVALID, msg, "")
}

func explainFailureError(kind queravuev1.ExplainErrorKind, msg, operation string) *queravuev1.ExplainError {
	return &queravuev1.ExplainError{Kind: kind, Message: msg, Operation: operation}
}

func explainFailure(kind queravuev1.ExplainErrorKind, msg, operation string) *queravuev1.ExplainResponse {
	return &queravuev1.ExplainResponse{Result: &queravuev1.ExplainResponse_Error{Error: explainFailureError(kind, msg, operation)}}
}
