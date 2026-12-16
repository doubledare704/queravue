package mcp

import (
	"context"
	"strings"
	"sync"
	"testing"
	"time"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/connections"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

type fakeClock struct {
	mu     sync.Mutex
	now    time.Time
	timers []*fakeTimer
}

type fakeTimer struct {
	c        chan time.Time
	deadline time.Time
	stopped  bool
	clock    *fakeClock
}

func (c *fakeClock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.now
}

func (c *fakeClock) NewTimer(d time.Duration) Timer {
	c.mu.Lock()
	defer c.mu.Unlock()
	t := &fakeTimer{c: make(chan time.Time, 1), deadline: c.now.Add(d), clock: c}
	c.timers = append(c.timers, t)
	return t
}

func (t *fakeTimer) C() <-chan time.Time { return t.c }
func (t *fakeTimer) Stop() bool {
	t.clock.mu.Lock()
	defer t.clock.mu.Unlock()
	was := !t.stopped
	t.stopped = true
	return was
}

func (c *fakeClock) advance(d time.Duration) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.now = c.now.Add(d)
	for _, t := range c.timers {
		if !t.stopped && !t.now().Before(t.deadline) {
			t.stopped = true
			t.c <- c.now
		}
	}
}

func (t *fakeTimer) now() time.Time { return t.clock.now }

func (c *fakeClock) active() int {
	c.mu.Lock()
	defer c.mu.Unlock()
	n := 0
	for _, t := range c.timers {
		if !t.stopped {
			n++
		}
	}
	return n
}

type fakeNotifier struct {
	mu sync.Mutex
	ns []tasks.Notification
}

func (f *fakeNotifier) Notify(_ context.Context, n tasks.Notification) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.ns = append(f.ns, n)
	return nil
}

func (f *fakeNotifier) count() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.ns)
}

func (f *fakeNotifier) snapshot() []tasks.Notification {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]tasks.Notification(nil), f.ns...)
}

type approvalRig struct {
	t         *testing.T
	backend   *fakeBackend
	conn      *sqlConn
	clock     *fakeClock
	approvals *Approvals
	notifier  *fakeNotifier
	session   *mcpsdk.ClientSession
	audit     *bytesBuffer
}

func newApprovalRig(t *testing.T, access connections.McpAccess, production bool) *approvalRig {
	t.Helper()
	r := &approvalRig{t: t, conn: &sqlConn{}, clock: &fakeClock{now: time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)}, notifier: &fakeNotifier{}, audit: &bytesBuffer{}}
	r.backend = &fakeBackend{recs: []connections.Connection{record("c1", "postgres", access, production)}, conns: map[string]engineConn{"c1": r.conn}}
	r.approvals = NewApprovals(ApprovalsConfig{Clock: r.clock, Notifier: r.notifier})
	t.Cleanup(r.approvals.Close)
	r.session = connect(t, NewServer(Config{Backend: r.backend, Audit: r.audit, Approvals: r.approvals}), "rig-client")
	t.Cleanup(func() { _ = r.session.Close() })
	return r
}

func (r *approvalRig) executeAsync(sql string) <-chan *mcpsdk.CallToolResult {
	return r.executeAsyncCtx(r.t.Context(), sql)
}

func (r *approvalRig) executeAsyncCtx(ctx context.Context, sql string) <-chan *mcpsdk.CallToolResult {
	out := make(chan *mcpsdk.CallToolResult, 1)
	go func() {
		res, err := r.session.CallTool(ctx, &mcpsdk.CallToolParams{Name: "execute", Arguments: map[string]any{"connection": "c1", "sql": sql}})
		if err != nil {
			res = &mcpsdk.CallToolResult{IsError: true, Content: []mcpsdk.Content{&mcpsdk.TextContent{Text: err.Error()}}}
		}
		out <- res
	}()
	return out
}

func (r *approvalRig) next(events <-chan *queravuev1.WatchApprovalsResponse) *queravuev1.WatchApprovalsResponse {
	r.t.Helper()
	select {
	case ev := <-events:
		return ev
	case <-time.After(5 * time.Second):
		r.t.Fatal("no approval event")
		return nil
	}
}

// waitWaiting returns once the tool call holds its expiry and revoke timers.
func (r *approvalRig) waitWaiting() {
	r.t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for r.clock.active() < 2 {
		if time.Now().After(deadline) {
			r.t.Fatal("the call never started waiting")
		}
		time.Sleep(time.Millisecond)
	}
}

func (r *approvalRig) result(ch <-chan *mcpsdk.CallToolResult) *mcpsdk.CallToolResult {
	r.t.Helper()
	select {
	case res := <-ch:
		return res
	case <-time.After(5 * time.Second):
		r.t.Fatal("execute never returned")
		return nil
	}
}

func (r *approvalRig) pendingOne(events <-chan *queravuev1.WatchApprovalsResponse) *queravuev1.McpApproval {
	r.t.Helper()
	p := r.next(events).GetPending()
	if p == nil {
		r.t.Fatal("expected a pending approval")
	}
	r.waitWaiting()
	return p
}

const writeSQL = "UPDATE t SET note = 'x' WHERE id = 1"

func TestExecuteApproved(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	events, stop := r.approvals.Watch()
	defer stop()
	done := r.executeAsync(writeSQL)
	p := r.pendingOne(events)
	if p.GetClientName() != "rig-client" || p.GetConnectionId() != "c1" || p.GetStatement() != writeSQL || p.GetClassification() != "write" {
		t.Fatalf("pending: %+v", p)
	}
	if got := p.GetExpiresAt().AsTime().Sub(p.GetCreatedAt().AsTime()); got != ApprovalTimeout {
		t.Errorf("expiry window %v", got)
	}
	if !r.approvals.Decide(p.GetId(), queravuev1.ApprovalDecision_APPROVAL_DECISION_APPROVE) {
		t.Fatal("decision not applied")
	}
	if res := r.result(done); res.IsError {
		t.Fatalf("approved write failed: %s", text(res))
	}
	if ran := r.conn.executions(); len(ran) != 1 || ran[0] != "plain" {
		t.Errorf("executions: %v", ran)
	}
	r.approvals.notifyGroup.Wait()
	ns := r.notifier.snapshot()
	if len(ns) != 1 {
		t.Fatalf("notifications: %d", len(ns))
	}
	if n := ns[0]; strings.Contains(n.Title+n.Detail, "UPDATE") {
		t.Errorf("notification holds statement text: %+v", n)
	}
	assertAudited(t, r, "execute", "", "write")
}

func assertAudited(t *testing.T, r *approvalRig, tool, errKind, class string) {
	t.Helper()
	line := r.audit.String()
	if !strings.Contains(line, `"tool":"`+tool+`"`) || class != "" && !strings.Contains(line, `"classification":"`+class+`"`) {
		t.Errorf("audit: %s", line)
	}
	if errKind != "" && !strings.Contains(line, `"error_kind":"`+errKind+`"`) {
		t.Errorf("audit lacks %s: %s", errKind, line)
	}
	if strings.Contains(line, "UPDATE") || strings.Contains(line, "note =") {
		t.Errorf("audit holds statement text: %s", line)
	}
}

func TestExecuteDenied(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	events, stop := r.approvals.Watch()
	defer stop()
	done := r.executeAsync(writeSQL)
	p := r.pendingOne(events)
	r.approvals.Decide(p.GetId(), queravuev1.ApprovalDecision_APPROVAL_DECISION_DENY)
	if got := errorKind(r.result(done)); got != "DENIED" {
		t.Errorf("kind %q", got)
	}
	if len(r.conn.executions()) != 0 {
		t.Error("a denied write ran")
	}
	assertAudited(t, r, "execute", "DENIED", "write")
}

func TestExecuteTimesOut(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	events, stop := r.approvals.Watch()
	defer stop()
	done := r.executeAsync(writeSQL)
	p := r.pendingOne(events)
	r.clock.advance(ApprovalTimeout - time.Second)
	select {
	case <-done:
		t.Fatal("returned before 120 s")
	case <-time.After(20 * time.Millisecond):
	}
	r.clock.advance(time.Second)
	if got := errorKind(r.result(done)); got != "TIMEOUT" {
		t.Errorf("kind %q", got)
	}
	ev := r.next(events).GetResolved()
	if ev.GetId() != p.GetId() || ev.GetOutcome() != queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_TIMED_OUT {
		t.Errorf("resolved: %+v", ev)
	}
	if len(r.conn.executions()) != 0 {
		t.Error("a timed out write ran")
	}
}

func TestExecuteNoApprover(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	if got := errorKind(r.result(r.executeAsync(writeSQL))); got != "NO_APPROVER" {
		t.Errorf("kind %q", got)
	}
	assertAudited(t, r, "execute", "NO_APPROVER", "")
}

func TestExecuteRevokedWhileWaiting(t *testing.T) {
	for name, set := range map[string]func(*fakeBackend){
		"access off": func(b *fakeBackend) { b.setAccess("c1", connections.McpAccessOff, false) },
		"read only":  func(b *fakeBackend) { b.setAccess("c1", connections.McpAccessRead, false) },
		"production": func(b *fakeBackend) { b.setAccess("c1", connections.McpAccessReadWrite, true) },
	} {
		t.Run(name, func(t *testing.T) {
			r := newApprovalRig(t, connections.McpAccessReadWrite, false)
			events, stop := r.approvals.Watch()
			defer stop()
			done := r.executeAsync(writeSQL)
			p := r.pendingOne(events)
			set(r.backend)
			r.clock.advance(revokeCheckPeriod)
			if got := errorKind(r.result(done)); got != "REVOKED" {
				t.Errorf("kind %q", got)
			}
			ev := r.next(events).GetResolved()
			if ev.GetId() != p.GetId() || ev.GetOutcome() != queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_REVOKED {
				t.Errorf("resolved: %+v", ev)
			}
			if len(r.conn.executions()) != 0 {
				t.Error("a revoked write ran")
			}
		})
	}
}

func TestExecuteApprovalAfterRevokeDoesNotRun(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	events, stop := r.approvals.Watch()
	defer stop()
	done := r.executeAsync(writeSQL)
	p := r.pendingOne(events)
	r.backend.setAccess("c1", connections.McpAccessRead, false)
	r.approvals.Decide(p.GetId(), queravuev1.ApprovalDecision_APPROVAL_DECISION_APPROVE)
	if got := errorKind(r.result(done)); got != "REVOKED" {
		t.Errorf("kind %q, want REVOKED", got)
	}
	if r.backend.openCount() != 1 {
		t.Errorf("openCount = %d, want 1", r.backend.openCount())
	}
	if len(r.conn.executions()) != 0 {
		t.Error("the write ran after access was lowered")
	}
}

func TestExecuteClientCancel(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	events, stop := r.approvals.Watch()
	defer stop()
	ctx, cancel := context.WithCancel(t.Context())
	done := r.executeAsyncCtx(ctx, writeSQL)
	p := r.pendingOne(events)
	cancel()
	r.result(done)
	ev := r.next(events).GetResolved()
	if ev.GetId() != p.GetId() || ev.GetOutcome() != queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_CANCELLED {
		t.Errorf("resolved: %+v", ev)
	}
	if len(r.conn.executions()) != 0 {
		t.Error("a cancelled write ran")
	}
}

func TestFirstDecisionWinsAcrossWatchers(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	a, stopA := r.approvals.Watch()
	defer stopA()
	b, stopB := r.approvals.Watch()
	defer stopB()
	done := r.executeAsync(writeSQL)
	pa, pb := r.pendingOne(a), r.next(b).GetPending()
	if pa.GetId() != pb.GetId() {
		t.Fatalf("watchers saw different approvals")
	}
	if !r.approvals.Decide(pa.GetId(), queravuev1.ApprovalDecision_APPROVAL_DECISION_DENY) {
		t.Fatal("first decision not applied")
	}
	if r.approvals.Decide(pa.GetId(), queravuev1.ApprovalDecision_APPROVAL_DECISION_APPROVE) {
		t.Error("second decision applied")
	}
	if got := errorKind(r.result(done)); got != "DENIED" {
		t.Errorf("kind %q", got)
	}
	for _, ch := range []<-chan *queravuev1.WatchApprovalsResponse{a, b} {
		if ev := r.next(ch).GetResolved(); ev.GetOutcome() != queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_DENIED {
			t.Errorf("watcher saw %+v", ev)
		}
	}
}

func TestWatchSendsPendingOnAttach(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	first, stopFirst := r.approvals.Watch()
	defer stopFirst()
	done := r.executeAsync(writeSQL)
	p := r.pendingOne(first)
	late, stopLate := r.approvals.Watch()
	defer stopLate()
	if got := r.next(late).GetPending(); got.GetId() != p.GetId() {
		t.Errorf("late watcher got %+v", got)
	}
	r.approvals.Decide(p.GetId(), queravuev1.ApprovalDecision_APPROVAL_DECISION_APPROVE)
	r.result(done)
}

func TestExecuteRefusedBeforeQueueing(t *testing.T) {
	for name, tt := range map[string]struct {
		access     connections.McpAccess
		production bool
		sql        string
		want       string
	}{
		"production": {connections.McpAccessReadWrite, true, writeSQL, "PRODUCTION_REFUSED"},
		"read":       {connections.McpAccessRead, false, writeSQL, "ACCESS_DENIED"},
		"off":        {connections.McpAccessOff, false, writeSQL, "ACCESS_DENIED"},
		"two":        {connections.McpAccessReadWrite, false, "DELETE FROM t; DELETE FROM u", "INVALID_ARGUMENTS"},
		"empty":      {connections.McpAccessReadWrite, false, "", "INVALID_ARGUMENTS"},
	} {
		t.Run(name, func(t *testing.T) {
			r := newApprovalRig(t, tt.access, tt.production)
			events, stop := r.approvals.Watch()
			defer stop()
			if got := errorKind(r.result(r.executeAsync(tt.sql))); got != tt.want {
				t.Errorf("kind %q, want %s", got, tt.want)
			}
			select {
			case ev := <-events:
				t.Errorf("queued: %+v", ev)
			default:
			}
			if len(r.conn.executions()) != 0 {
				t.Error("ran")
			}
		})
	}
}

func TestQueueIsBounded(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	_, stop := r.approvals.Watch()
	defer stop()
	for i := range maxPending {
		if _, _, ok := r.approvals.enqueue(queued{statement: string(rune('a' + i))}); !ok {
			t.Fatalf("enqueue %d refused", i)
		}
	}
	if _, _, ok := r.approvals.enqueue(queued{}); ok {
		t.Error("queue grew past its bound")
	}
}

func TestNotificationsAreRateLimited(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	_, stop := r.approvals.Watch()
	defer stop()
	r.approvals.enqueue(queued{client: "c", connectionName: "n"})
	r.approvals.enqueue(queued{client: "c", connectionName: "n"})
	r.clock.advance(notifyInterval)
	r.approvals.enqueue(queued{client: "c", connectionName: "n"})
	r.approvals.notifyGroup.Wait()
	if got := r.notifier.count(); got != 2 {
		t.Errorf("notifications: %d, want 2", got)
	}
}

func TestExecuteAdvertisedOnlyWithWritableConnection(t *testing.T) {
	toolNames := func(t *testing.T, session *mcpsdk.ClientSession) map[string]bool {
		t.Helper()
		res, err := session.ListTools(t.Context(), nil)
		if err != nil {
			t.Fatalf("ListTools: %v", err)
		}
		names := make(map[string]bool, len(res.Tools))
		for _, tool := range res.Tools {
			names[tool.Name] = true
		}
		return names
	}

	r := newApprovalRig(t, connections.McpAccessRead, false)
	if names := toolNames(t, r.session); len(names) != 4 || names["execute"] {
		t.Fatalf("read-only tools = %v", names)
	}

	r.backend.setAccess("c1", connections.McpAccessReadWrite, true)
	if names := toolNames(t, r.session); len(names) != 4 || names["execute"] {
		t.Fatalf("production read_write tools = %v", names)
	}

	r.backend.setAccess("c1", connections.McpAccessReadWrite, false)
	if names := toolNames(t, r.session); len(names) != 5 || !names["execute"] {
		t.Fatalf("non-production read_write tools = %v", names)
	}

	r.backend.setAccess("c1", connections.McpAccessRead, false)
	if names := toolNames(t, r.session); len(names) != 4 || names["execute"] {
		t.Fatalf("downgraded tools = %v", names)
	}
}

func TestApprovalsCloseUnblocksPendingExecute(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	events, stop := r.approvals.Watch()
	defer stop()
	done := r.executeAsync(writeSQL)
	r.pendingOne(events)
	r.approvals.Close()
	if got := errorKind(r.result(done)); got == "" {
		t.Error("expected error after Close")
	}
	if len(r.conn.executions()) != 0 {
		t.Error("a closed write ran")
	}
}

func TestExecuteRefusesTSQLBatchWithoutSemicolon(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	r.conn.dialect = sqldialect.For(sqlsplit.MSSQL)
	r.backend.mu.Lock()
	r.backend.recs[0].EngineID = "mssql"
	r.backend.mu.Unlock()
	events, stop := r.approvals.Watch()
	defer stop()

	for _, sql := range []string{"SELECT 1 DROP TABLE users", "UPDATE t SET a = 1 DROP TABLE users"} {
		if got := errorKind(r.result(r.executeAsync(sql))); got != "INVALID_ARGUMENTS" {
			t.Errorf("execute(%q) kind = %q, want INVALID_ARGUMENTS", sql, got)
		}
		select {
		case ev := <-events:
			t.Errorf("queued %q: %+v", sql, ev)
		default:
		}
	}
}

func TestExecuteCancelDuringRevokePoll(t *testing.T) {
	r := newApprovalRig(t, connections.McpAccessReadWrite, false)
	events, stop := r.approvals.Watch()
	defer stop()
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	done := r.executeAsyncCtx(ctx, writeSQL)
	p := r.pendingOne(events)

	r.backend.mu.Lock()
	r.backend.onList = func(listCtx context.Context) error {
		cancel()
		<-listCtx.Done()
		return listCtx.Err()
	}
	r.backend.mu.Unlock()

	r.clock.advance(revokeCheckPeriod)
	r.result(done)
	ev := r.next(events).GetResolved()
	if ev.GetId() != p.GetId() || ev.GetOutcome() != queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_CANCELLED {
		t.Errorf("resolved: %+v, want CANCELLED", ev)
	}
}
