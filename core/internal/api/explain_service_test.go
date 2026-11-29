package api_test

import (
	"context"
	"errors"
	"log/slog"
	"sync"
	"testing"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/results"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

type fakeExplainer struct {
	opts    engine.ExplainOptions
	plan    engine.Plan
	err     error
	started chan struct{}

	mu       sync.Mutex
	requests []engine.ExplainRequest
}

func (*fakeExplainer) Ping(context.Context) error { return nil }
func (*fakeExplainer) ServerInfo(context.Context) (engine.ServerInfo, error) {
	return engine.ServerInfo{}, nil
}
func (*fakeExplainer) Close() error { return nil }

func (f *fakeExplainer) ExplainOptions() engine.ExplainOptions { return f.opts }

func (f *fakeExplainer) Explain(ctx context.Context, req engine.ExplainRequest) (engine.Plan, error) {
	f.mu.Lock()
	f.requests = append(f.requests, req)
	f.mu.Unlock()
	if f.started != nil {
		close(f.started)
		<-ctx.Done()
		return engine.Plan{}, &engine.Error{Kind: engine.KindCanceled, Msg: "statement cancelled"}
	}
	return f.plan, f.err
}

func (f *fakeExplainer) ran() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.requests)
}

type fakeSQLExplainer struct{ *fakeExplainer }

func (fakeSQLExplainer) Dialect() sqldialect.Dialect { return sqldialect.Postgres }

type explainOpener struct {
	conn engine.Conn
	caps []engine.Capability
}

func (o explainOpener) Open(context.Context, string) (engine.Conn, engine.Descriptor, error) {
	return o.conn, engine.Descriptor{ID: "fake", Capabilities: o.caps}, nil
}

type explainEnv struct {
	svc     *api.ExplainService
	query   *api.QueryService
	sess    *session.Session
	history *history.Store
}

var explainCaps = []engine.Capability{engine.CapConnect, engine.CapExplain}

func setupExplainEnv(t *testing.T, conn engine.Conn, caps []engine.Capability, production bool) explainEnv {
	t.Helper()
	mgr := session.NewManager(explainOpener{conn: conn, caps: caps})
	t.Cleanup(mgr.Shutdown)
	sess, err := mgr.Open(context.Background(), "test-conn")
	if err != nil {
		t.Fatal(err)
	}
	hist, err := history.NewStore(":memory:", 100, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = hist.Close() })
	reg, err := engine.NewRegistry(sqlite.New())
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	store := connections.NewFileStore(dir)
	_ = store.Save([]connections.Connection{{ID: "test-conn", Name: "T", EngineID: "sqlite", Production: production}})
	connSvc := connections.NewService(reg, store, secrets.NewMemory())
	res, err := results.NewManager(t.TempDir(), 0, slog.Default())
	if err != nil {
		t.Fatal(err)
	}
	svc := api.NewExplainService(mgr, connSvc, nil)
	svc.SetHistory(hist)
	return explainEnv{svc: svc, query: api.NewQueryService(mgr, res, slog.Default()), sess: sess, history: hist}
}

func sqlRequest(e explainEnv, text string, mode queravuev1.ExplainMode, confirmed bool) *queravuev1.ExplainRequest {
	return &queravuev1.ExplainRequest{
		SessionId: e.sess.ID, Mode: mode, Confirmed: confirmed,
		Target: &queravuev1.ExplainTarget{Target: &queravuev1.ExplainTarget_Sql{Sql: &queravuev1.SqlExplainTarget{Text: text}}},
	}
}

func mongoRequest(e explainEnv, command string, mode queravuev1.ExplainMode, confirmed bool) *queravuev1.ExplainRequest {
	return &queravuev1.ExplainRequest{
		SessionId: e.sess.ID, Mode: mode, Confirmed: confirmed,
		Target: &queravuev1.ExplainTarget{Target: &queravuev1.ExplainTarget_Mongo{Mongo: &queravuev1.MongoExplainTarget{
			Database: "app", Collection: "orders", Command: command, BodyJson: `{"filter": {}}`,
		}}},
	}
}

func explainErrorOf(t *testing.T, resp *queravuev1.ExplainResponse, err error) *queravuev1.ExplainError {
	t.Helper()
	if err != nil {
		t.Fatalf("Explain: %v", err)
	}
	if resp.GetError() == nil {
		t.Fatalf("want an error, got plan %v", resp.GetPlan())
	}
	return resp.GetError()
}

func historyCount(t *testing.T, h *history.Store) int {
	t.Helper()
	_, total, err := h.List(context.Background(), "", "", 10, 0)
	if err != nil {
		t.Fatal(err)
	}
	return int(total)
}

func analyzedPlan() engine.Plan {
	ms := func(v float64) *float64 { return &v }
	return engine.Plan{
		Root: engine.PlanNode{Label: "Sort", Operation: engine.PlanSort, ActualTotalMs: ms(100), ActualLoops: ms(1), Children: []engine.PlanNode{
			{Label: "Seq Scan", Operation: engine.PlanScan, Object: "t", EstimatedRows: ms(1), ActualRows: ms(500), ActualTotalMs: ms(90), ActualLoops: ms(1)},
		}},
		Mode: engine.ExplainAnalyze,
	}
}

func TestExplainServiceRejectsUnknownSessionAndMissingCapability(t *testing.T) {
	e := setupExplainEnv(t, fakeSQLExplainer{&fakeExplainer{}}, explainCaps, false)
	ctx := context.Background()
	_, err := e.svc.Explain(ctx, &queravuev1.ExplainRequest{SessionId: "nope"})
	if status.Code(err) != codes.NotFound {
		t.Errorf("unknown session: %v", err)
	}
	_, err = e.svc.GetExplainOptions(ctx, &queravuev1.GetExplainOptionsRequest{SessionId: "nope"})
	if status.Code(err) != codes.NotFound {
		t.Errorf("unknown session options: %v", err)
	}
	bare := setupExplainEnv(t, fakeSQLExplainer{&fakeExplainer{}}, []engine.Capability{engine.CapConnect}, false)
	_, err = bare.svc.Explain(ctx, sqlRequest(bare, "SELECT 1", queravuev1.ExplainMode_EXPLAIN_MODE_ESTIMATE, false))
	if status.Code(err) != codes.FailedPrecondition {
		t.Errorf("no capability: %v", err)
	}
	_, err = bare.svc.GetExplainOptions(ctx, &queravuev1.GetExplainOptionsRequest{SessionId: bare.sess.ID})
	if status.Code(err) != codes.FailedPrecondition {
		t.Errorf("no capability options: %v", err)
	}
}

func TestExplainServiceReportsOptions(t *testing.T) {
	f := &fakeExplainer{opts: engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainAnalyze}, AnalyzeWrites: true}}
	e := setupExplainEnv(t, fakeSQLExplainer{f}, explainCaps, false)
	resp, err := e.svc.GetExplainOptions(context.Background(), &queravuev1.GetExplainOptionsRequest{SessionId: e.sess.ID})
	if err != nil {
		t.Fatal(err)
	}
	want := []queravuev1.ExplainMode{queravuev1.ExplainMode_EXPLAIN_MODE_ESTIMATE, queravuev1.ExplainMode_EXPLAIN_MODE_ANALYZE}
	if len(resp.GetModes()) != 2 || resp.GetModes()[0] != want[0] || resp.GetModes()[1] != want[1] || !resp.GetAnalyzeWrites() {
		t.Errorf("options = %v", resp)
	}
}

func TestExplainServiceAnalyzeSafety(t *testing.T) {
	both := engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}, AnalyzeWrites: true}
	readOnly := engine.ExplainOptions{Modes: both.Modes}
	analyze, estimate := queravuev1.ExplainMode_EXPLAIN_MODE_ANALYZE, queravuev1.ExplainMode_EXPLAIN_MODE_ESTIMATE
	const (
		confirmation = queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED
		unsupported  = queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_UNSUPPORTED
		invalid      = queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_INVALID
	)
	tests := []struct {
		name       string
		opts       engine.ExplainOptions
		production bool
		sql        string
		mode       queravuev1.ExplainMode
		confirmed  bool
		wantKind   queravuev1.ExplainErrorKind
		wantRuns   bool
	}{
		{"estimate of a write runs unasked", both, true, "UPDATE t SET a = 1", estimate, false, 0, true},
		{"estimate of DDL runs unasked", both, false, "CREATE TABLE t (a int)", estimate, false, 0, true},
		{"analyze a read", both, false, "SELECT * FROM t", analyze, false, 0, true},
		{"analyze a write needs confirmation", both, false, "UPDATE t SET a = 1", analyze, false, confirmation, false},
		{"analyze a confirmed write", both, false, "UPDATE t SET a = 1", analyze, true, 0, true},
		{"analyze a delete in a CTE needs confirmation", both, false, "WITH d AS (DELETE FROM t RETURNING *) SELECT * FROM d", analyze, false, confirmation, false},
		{"production read needs confirmation", both, true, "SELECT * FROM t", analyze, false, confirmation, false},
		{"production read confirmed", both, true, "SELECT * FROM t", analyze, true, 0, true},
		{"DDL is never analysed", both, false, "DROP TABLE t", analyze, true, unsupported, false},
		{"write without transactional DML", readOnly, false, "DELETE FROM t", analyze, true, unsupported, false},
		{"two statements", both, false, "SELECT 1; SELECT 2", estimate, false, invalid, false},
		{"empty statement", both, false, "  ", estimate, false, invalid, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := &fakeExplainer{opts: tt.opts, plan: analyzedPlan()}
			e := setupExplainEnv(t, fakeSQLExplainer{f}, explainCaps, tt.production)
			resp, err := e.svc.Explain(context.Background(), sqlRequest(e, tt.sql, tt.mode, tt.confirmed))
			if tt.wantKind == 0 {
				if err != nil || resp.GetPlan() == nil {
					t.Fatalf("want a plan, got %v, %v", resp, err)
				}
			} else if got := explainErrorOf(t, resp, err); got.GetKind() != tt.wantKind {
				t.Errorf("kind = %v (%s), want %v", got.GetKind(), got.GetMessage(), tt.wantKind)
			} else if tt.wantKind == confirmation && got.GetOperation() == "" {
				t.Error("confirmation names no operation")
			}
			if (f.ran() == 1) != tt.wantRuns {
				t.Errorf("explainer ran %d times, want runs = %v", f.ran(), tt.wantRuns)
			}
		})
	}
}

func TestExplainServiceConfirmationNamesTheOperation(t *testing.T) {
	f := &fakeExplainer{opts: engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}, AnalyzeWrites: true}}
	e := setupExplainEnv(t, fakeSQLExplainer{f}, explainCaps, true)
	resp, err := e.svc.Explain(context.Background(), sqlRequest(e, "update t set a = 1", queravuev1.ExplainMode_EXPLAIN_MODE_ANALYZE, false))
	got := explainErrorOf(t, resp, err)
	if want := "run the UPDATE statement on a production connection inside a transaction that is rolled back"; got.GetOperation() != want {
		t.Errorf("operation = %q, want %q", got.GetOperation(), want)
	}
}

func TestExplainServiceMongoTargets(t *testing.T) {
	f := &fakeExplainer{opts: engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}}, plan: analyzedPlan()}
	analyze := queravuev1.ExplainMode_EXPLAIN_MODE_ANALYZE

	local := setupExplainEnv(t, f, explainCaps, false)
	for _, command := range []string{"find", "aggregate", "update", "delete"} {
		resp, err := local.svc.Explain(context.Background(), mongoRequest(local, command, analyze, false))
		if err != nil || resp.GetPlan() == nil {
			t.Errorf("%s: want a plan, got %v, %v", command, resp, err)
		}
	}
	resp, err := local.svc.Explain(context.Background(), mongoRequest(local, "drop", analyze, true))
	if got := explainErrorOf(t, resp, err); got.GetKind() != queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_INVALID {
		t.Errorf("unknown command: %v", got)
	}

	prod := setupExplainEnv(t, &fakeExplainer{opts: f.opts, plan: analyzedPlan()}, explainCaps, true)
	resp, err = prod.svc.Explain(context.Background(), mongoRequest(prod, "delete", analyze, false))
	if got := explainErrorOf(t, resp, err); got.GetKind() != queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Errorf("production analyze: %v", got)
	}
}

func TestExplainServiceAddsDerivedFiguresAndFindings(t *testing.T) {
	f := &fakeExplainer{opts: engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}}, plan: analyzedPlan()}
	e := setupExplainEnv(t, fakeSQLExplainer{f}, explainCaps, false)
	resp, err := e.svc.Explain(context.Background(), sqlRequest(e, "SELECT * FROM t", queravuev1.ExplainMode_EXPLAIN_MODE_ANALYZE, false))
	if err != nil || resp.GetPlan() == nil {
		t.Fatalf("Explain: %v, %v", resp, err)
	}
	scan := resp.GetPlan().GetRoot().GetChildren()[0]
	if scan.GetId() == "" || scan.GetSelfMs() != 90 || scan.GetMisestimateFactor() != 500 || scan.GetTimeShare() < 0.89 {
		t.Errorf("scan = %v", scan)
	}
	kinds := map[queravuev1.PlanFindingKind]string{}
	for _, f := range resp.GetPlan().GetFindings() {
		kinds[f.GetKind()] = f.GetNodeId()
	}
	if kinds[queravuev1.PlanFindingKind_PLAN_FINDING_KIND_HOTTEST_NODE] != scan.GetId() ||
		kinds[queravuev1.PlanFindingKind_PLAN_FINDING_KIND_MISESTIMATE] != scan.GetId() {
		t.Errorf("findings = %v", resp.GetPlan().GetFindings())
	}
}

func TestExplainServiceMapsEngineErrors(t *testing.T) {
	tests := []struct {
		err  error
		want queravuev1.ExplainErrorKind
		msg  string
	}{
		{&engine.Error{Kind: engine.KindSQL, Msg: "syntax error at or near \"selec\""}, queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_SERVER, "syntax error at or near \"selec\""},
		{&engine.Error{Kind: engine.KindUnsupported, Msg: "no"}, queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_UNSUPPORTED, "no"},
		{&engine.Error{Kind: engine.KindParse, Msg: "bad body"}, queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_INVALID, "bad body"},
		{&engine.Error{Kind: engine.KindTimeout, Msg: "slow"}, queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_TIMEOUT, "slow"},
		{&engine.Error{Kind: engine.KindCanceled, Msg: "stop"}, queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_CANCELED, "stop"},
		{errors.New("password=hunter2 leaked"), queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_SERVER, "the explain failed"},
	}
	for _, tt := range tests {
		f := &fakeExplainer{opts: engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate}}, err: tt.err}
		e := setupExplainEnv(t, fakeSQLExplainer{f}, explainCaps, false)
		resp, err := e.svc.Explain(context.Background(), sqlRequest(e, "SELECT 1", queravuev1.ExplainMode_EXPLAIN_MODE_ESTIMATE, false))
		if got := explainErrorOf(t, resp, err); got.GetKind() != tt.want || got.GetMessage() != tt.msg {
			t.Errorf("%v: got %v %q, want %v %q", tt.err, got.GetKind(), got.GetMessage(), tt.want, tt.msg)
		}
	}
}

func TestExplainServiceRecordsAnalyzedStatementsInHistory(t *testing.T) {
	f := &fakeExplainer{opts: engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}}, plan: analyzedPlan()}
	e := setupExplainEnv(t, fakeSQLExplainer{f}, explainCaps, false)
	ctx := context.Background()
	if _, err := e.svc.Explain(ctx, sqlRequest(e, "SELECT 1", queravuev1.ExplainMode_EXPLAIN_MODE_ESTIMATE, false)); err != nil {
		t.Fatal(err)
	}
	if n := historyCount(t, e.history); n != 0 {
		t.Fatalf("an estimate was recorded: %d entries", n)
	}
	if _, err := e.svc.Explain(ctx, sqlRequest(e, "SELECT 2;", queravuev1.ExplainMode_EXPLAIN_MODE_ANALYZE, false)); err != nil {
		t.Fatal(err)
	}
	entries, _, err := e.history.List(ctx, "test-conn", "", 10, 0)
	if err != nil || len(entries) != 1 || entries[0].QueryText != "SELECT 2" {
		t.Errorf("history = %+v, %v", entries, err)
	}
}

func TestExplainServiceCancelStopsAnalyze(t *testing.T) {
	f := &fakeExplainer{opts: engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}}, started: make(chan struct{})}
	e := setupExplainEnv(t, fakeSQLExplainer{f}, explainCaps, false)
	type outcome struct {
		resp *queravuev1.ExplainResponse
		err  error
	}
	done := make(chan outcome, 1)
	go func() {
		resp, err := e.svc.Explain(context.Background(), sqlRequest(e, "SELECT pg_sleep(60)", queravuev1.ExplainMode_EXPLAIN_MODE_ANALYZE, false))
		done <- outcome{resp, err}
	}()
	<-f.started

	_, err := e.svc.Explain(context.Background(), sqlRequest(e, "SELECT 1", queravuev1.ExplainMode_EXPLAIN_MODE_ESTIMATE, false))
	if status.Code(err) != codes.FailedPrecondition {
		t.Errorf("second statement on a busy session: %v", err)
	}
	if _, err := e.query.Cancel(context.Background(), &queravuev1.CancelRequest{SessionId: e.sess.ID}); err != nil {
		t.Fatal(err)
	}
	select {
	case out := <-done:
		if got := explainErrorOf(t, out.resp, out.err); got.GetKind() != queravuev1.ExplainErrorKind_EXPLAIN_ERROR_KIND_CANCELED {
			t.Errorf("kind = %v", got.GetKind())
		}
	case <-time.After(5 * time.Second):
		t.Fatal("cancel did not stop the explain")
	}
}

func TestExplainServiceStopsWhenTheCallIsCancelled(t *testing.T) {
	f := &fakeExplainer{opts: engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate}}, started: make(chan struct{})}
	e := setupExplainEnv(t, fakeSQLExplainer{f}, explainCaps, false)
	ctx, cancel := context.WithCancel(context.Background())
	errs := make(chan error, 1)
	go func() {
		_, err := e.svc.Explain(ctx, sqlRequest(e, "SELECT 1", queravuev1.ExplainMode_EXPLAIN_MODE_ESTIMATE, false))
		errs <- err
	}()
	<-f.started
	cancel()
	select {
	case err := <-errs:
		if status.Code(err) != codes.Canceled {
			t.Errorf("err = %v", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("cancelling the call did not stop the explain")
	}
}
