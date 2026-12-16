//go:build integration

package main

import (
	"context"
	"encoding/json"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/metadata"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/agent"
	"github.com/doubledare704/queravue/core/internal/connections"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/mcp"
)

type fakeTimer struct {
	d       time.Duration
	c       chan time.Time
	stopped atomic.Bool
}

func (f *fakeTimer) C() <-chan time.Time { return f.c }
func (f *fakeTimer) Stop() bool          { return !f.stopped.Swap(true) }

type fakeApprovalClock struct {
	mu     sync.Mutex
	timers []*fakeTimer
}

func (c *fakeApprovalClock) Now() time.Time { return time.Now() }

func (c *fakeApprovalClock) NewTimer(d time.Duration) mcp.Timer {
	t := &fakeTimer{d: d, c: make(chan time.Time, 1)}
	c.mu.Lock()
	c.timers = append(c.timers, t)
	c.mu.Unlock()
	return t
}

func (c *fakeApprovalClock) expire(t *testing.T, d time.Duration) {
	t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		c.mu.Lock()
		for _, tm := range c.timers {
			if tm.d == d && !tm.stopped.Load() {
				tm.c <- time.Now()
				c.mu.Unlock()
				return
			}
		}
		c.mu.Unlock()
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("no %v timer was started", d)
}

func toolText(res *mcpsdk.CallToolResult) string {
	var b strings.Builder
	for _, c := range res.Content {
		if tc, ok := c.(*mcpsdk.TextContent); ok {
			b.WriteString(tc.Text)
		}
	}
	return b.String()
}

func toolErrorKind(res *mcpsdk.CallToolResult) string {
	if !res.IsError {
		return ""
	}
	var body struct {
		Error struct{ Kind string } `json:"error"`
	}
	_ = json.Unmarshal([]byte(toolText(res)), &body)
	return body.Error.Kind
}

func TestE2EMcpOverStdio(t *testing.T) {
	h := newAgentHarness(t)
	cfgDir := filepath.Join(h.state, "cfg")
	if err := os.MkdirAll(cfgDir, 0o700); err != nil {
		t.Fatal(err)
	}
	// An API client cannot save READ on production, so the file is written directly.
	if err := connections.NewFileStore(cfgDir).Save([]connections.Connection{{
		ID: "prod-id", Name: "prod", EngineID: "postgres", Production: true, McpAccess: connections.McpAccessRead,
		Params: map[string]string{"host": "127.0.0.1", "port": getenvOr("PG_PORT", "5432"), "user": "x", "database": "x"},
	}}); err != nil {
		t.Fatal(err)
	}
	clock := &fakeApprovalClock{}
	approvalClock = clock
	t.Cleanup(func() { approvalClock = nil })

	t.Cleanup(func() {
		if t.Failed() {
			log, _ := os.ReadFile(h.dirs.Log())
			t.Logf("agent log:\n%s", log)
		}
	})
	agentDone := make(chan error, 1)
	go func() {
		agentDone <- runAgent([]string{"--state-dir", h.state, "--config-dir", cfgDir, "--secrets", "memory"}, os.Getenv, io.Discard)
	}()
	t.Cleanup(func() {
		_ = stopAgent(h.dirs, false, 5*time.Second)
		select {
		case err := <-agentDone:
			_ = err
		case <-time.After(10 * time.Second):
		}
	})
	if err := waitUntilRunning(h.dirs, 15*time.Second); err != nil {
		t.Fatal(err)
	}

	desc, err := agent.ReadDescriptor(h.dirs)
	if err != nil {
		t.Fatal(err)
	}
	token, err := agent.ReadToken(h.dirs)
	if err != nil {
		t.Fatal(err)
	}
	cc, err := grpc.NewClient("unix://"+desc.Socket, grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = cc.Close() })
	rpcCtx := metadata.AppendToOutgoingContext(t.Context(), "authorization", "Bearer "+token)

	password := getenvOr("PG_PASSWORD", "queravue")
	pgParams := map[string]string{
		"host": getenvOr("PG_HOST", "127.0.0.1"), "port": getenvOr("PG_PORT", "5432"),
		"user": getenvOr("PG_USER", "queravue"), "database": getenvOr("PG_DB", "queravue"), "sslmode": "disable",
	}
	connClient := queravuev1.NewConnectionServiceClient(cc)
	for name, access := range map[string]queravuev1.McpAccess{"dev": queravuev1.McpAccess_MCP_ACCESS_READ, "rw": queravuev1.McpAccess_MCP_ACCESS_READ_WRITE} {
		if _, err := connClient.CreateConnection(rpcCtx, &queravuev1.CreateConnectionRequest{
			Connection: &queravuev1.Connection{Name: name, EngineId: "postgres", Params: pgParams, McpAccess: access}, Password: &password,
		}); err != nil {
			t.Fatalf("create %s: %v", name, err)
		}
	}

	pgDSN := "postgres://" + pgParams["user"] + ":" + password + "@" + pgParams["host"] + ":" + pgParams["port"] + "/" + pgParams["database"] + "?sslmode=disable"
	direct, err := pgx.Connect(t.Context(), pgDSN)
	if err != nil {
		t.Fatalf("direct connect (docker compose -f dev/docker-compose.yml up -d --wait): %v", err)
	}
	t.Cleanup(func() {
		_, _ = direct.Exec(context.Background(), "DROP TABLE IF EXISTS qv_mcp_e2e")
		_ = direct.Close(context.Background())
	})
	_, _ = direct.Exec(t.Context(), "DROP TABLE IF EXISTS qv_mcp_e2e")
	orderCount := func() int {
		var n int
		if err := direct.QueryRow(t.Context(), "SELECT count(*) FROM orders").Scan(&n); err != nil {
			t.Fatal(err)
		}
		return n
	}
	ordersBefore := orderCount()

	cmd := exec.Command(h.bin, "mcp", "--state-dir", h.state, "--config-dir", cfgDir, "--secrets", "memory")
	client := mcpsdk.NewClient(&mcpsdk.Implementation{Name: "mcp-e2e", Version: "1"}, nil)
	connectCtx, cancelConnect := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancelConnect()
	session, err := client.Connect(connectCtx, &mcpsdk.CommandTransport{Command: cmd}, nil)
	if err != nil {
		t.Fatalf("connect through queravued mcp: %v", err)
	}
	defer func() { _ = session.Close() }()

	calls := 0
	call := func(tool string, args map[string]any) *mcpsdk.CallToolResult {
		t.Helper()
		calls++
		ctx, cancel := context.WithTimeout(t.Context(), 15*time.Second)
		defer cancel()
		res, err := session.CallTool(ctx, &mcpsdk.CallToolParams{Name: tool, Arguments: args})
		if err != nil {
			t.Errorf("%s: %v", tool, err)
			return &mcpsdk.CallToolResult{IsError: true}
		}
		return res
	}

	list := call("list_connections", nil)
	var listed struct{ Connections []struct{ Name string } }
	if err := json.Unmarshal([]byte(toolText(list)), &listed); err != nil || len(listed.Connections) != 2 {
		t.Fatalf("list_connections = %s (%v)", toolText(list), err)
	}
	for _, c := range listed.Connections {
		if c.Name != "dev" && c.Name != "rw" {
			t.Errorf("list_connections served %q", c.Name)
		}
	}

	schemaText := toolText(call("describe_schema", map[string]any{"connection": "dev", "pattern": "orders"}))
	if !strings.Contains(schemaText, `"orders"`) || !strings.Contains(schemaText, `"primary_key":true`) || !strings.Contains(schemaText, "foreign_keys") {
		t.Errorf("describe_schema = %s", schemaText)
	}

	rows := call("run_query", map[string]any{"connection": "dev", "sql": "SELECT id, customer_id, total_amount FROM orders ORDER BY id"})
	var queried struct {
		RowCount int `json:"row_count"`
	}
	if err := json.Unmarshal([]byte(toolText(rows)), &queried); err != nil || rows.IsError || queried.RowCount != ordersBefore {
		t.Fatalf("run_query = %s (%v)", toolText(rows), err)
	}

	if got := toolErrorKind(call("run_query", map[string]any{"connection": "dev", "sql": "DELETE FROM orders WHERE id = 1"})); got != "NOT_READ_ONLY" {
		t.Errorf("DELETE on dev: kind %q", got)
	}
	if n := orderCount(); n != ordersBefore {
		t.Fatalf("orders rows %d -> %d after the refused DELETE", ordersBefore, n)
	}

	for tool, args := range map[string]map[string]any{
		"describe_schema": {"connection": "prod"},
		"run_query":       {"connection": "prod", "sql": "SELECT 1"},
		"explain_query":   {"connection": "prod", "sql": "SELECT 1"},
		"execute":         {"connection": "prod", "sql": "DELETE FROM orders"},
	} {
		if got := toolErrorKind(call(tool, args)); got != "PRODUCTION_REFUSED" {
			t.Errorf("%s on prod: kind %q", tool, got)
		}
	}

	execute := func(sql string) *mcpsdk.CallToolResult {
		return call("execute", map[string]any{"connection": "rw", "sql": sql})
	}
	if got := toolErrorKind(execute("CREATE TABLE qv_mcp_e2e (id int)")); got != "NO_APPROVER" {
		t.Errorf("execute with no watcher: kind %q", got)
	}

	// The approver is the Go test, not the app: WatchApprovals/DecideApproval are the app's own RPCs.
	mcpClient := queravuev1.NewMcpServiceClient(cc)
	watchCtx, stopWatch := context.WithCancel(rpcCtx)
	defer stopWatch()
	watch, err := mcpClient.WatchApprovals(watchCtx, &queravuev1.WatchApprovalsRequest{})
	if err != nil {
		t.Fatal(err)
	}
	pending := make(chan *queravuev1.McpApproval, 8)
	go func() {
		for {
			ev, err := watch.Recv()
			if err != nil {
				return
			}
			if p := ev.GetPending(); p != nil {
				pending <- p
			}
		}
	}()
	nextPending := func() *queravuev1.McpApproval {
		t.Helper()
		select {
		case p := <-pending:
			return p
		case <-time.After(15 * time.Second):
			t.Fatal("no approval was queued")
			return nil
		}
	}
	decide := func(sql string, decision queravuev1.ApprovalDecision) *mcpsdk.CallToolResult {
		t.Helper()
		done := make(chan *mcpsdk.CallToolResult, 1)
		go func() { done <- execute(sql) }()
		p := nextPending()
		if p.GetStatement() != sql || p.GetClientName() != "mcp-e2e" {
			t.Errorf("approval = %q from %q", p.GetStatement(), p.GetClientName())
		}
		applied, err := mcpClient.DecideApproval(rpcCtx, &queravuev1.DecideApprovalRequest{Id: p.GetId(), Decision: decision})
		if err != nil || !applied.GetApplied() {
			t.Fatalf("decide %q: applied=%v err=%v", sql, applied.GetApplied(), err)
		}
		return <-done
	}

	if res := decide("CREATE TABLE qv_mcp_e2e (id int)", queravuev1.ApprovalDecision_APPROVAL_DECISION_APPROVE); res.IsError {
		t.Fatalf("approved CREATE: %s", toolText(res))
	}
	if res := decide("INSERT INTO qv_mcp_e2e VALUES (1)", queravuev1.ApprovalDecision_APPROVAL_DECISION_APPROVE); res.IsError {
		t.Fatalf("approved INSERT: %s", toolText(res))
	}
	if got := toolErrorKind(decide("INSERT INTO qv_mcp_e2e VALUES (2)", queravuev1.ApprovalDecision_APPROVAL_DECISION_DENY)); got != "DENIED" {
		t.Errorf("denied INSERT: kind %q", got)
	}

	timedOut := make(chan *mcpsdk.CallToolResult, 1)
	go func() { timedOut <- execute("INSERT INTO qv_mcp_e2e VALUES (3)") }()
	nextPending()
	clock.expire(t, mcp.ApprovalTimeout)
	if got := toolErrorKind(<-timedOut); got != "TIMEOUT" {
		t.Errorf("unanswered INSERT: kind %q", got)
	}
	var stored int
	if err := direct.QueryRow(t.Context(), "SELECT count(*) FROM qv_mcp_e2e").Scan(&stored); err != nil || stored != 1 {
		t.Errorf("qv_mcp_e2e has %d rows (%v), want only the approved one", stored, err)
	}

	auditResp, err := mcpClient.ListAudit(rpcCtx, &queravuev1.ListAuditRequest{Limit: 1000})
	if err != nil || len(auditResp.GetEntries()) != calls {
		t.Fatalf("audit has %d entries (%v) for %d calls", len(auditResp.GetEntries()), err, calls)
	}
	hist, err := queravuev1.NewHistoryServiceClient(cc).ListHistory(rpcCtx, &queravuev1.ListHistoryRequest{Limit: 500})
	if err != nil {
		t.Fatal(err)
	}
	var viaMcp []string
	for _, e := range hist.GetEntries() {
		if e.GetSource() == "mcp" && e.GetClientName() == "mcp-e2e" {
			viaMcp = append(viaMcp, e.GetQueryText())
		}
	}
	for _, want := range []string{"DELETE FROM orders WHERE id = 1", "INSERT INTO qv_mcp_e2e VALUES (1)", "INSERT INTO qv_mcp_e2e VALUES (2)"} {
		if !strings.Contains(strings.Join(viaMcp, "\n"), want) {
			t.Errorf("history lacks %q; mcp entries: %q", want, viaMcp)
		}
	}

	auditFile, err := os.ReadFile(filepath.Join(cfgDir, "mcp-audit.ndjson"))
	if err != nil {
		t.Fatal(err)
	}
	everything := string(auditFile) + strings.Join(viaMcp, "\n") + auditResp.String()
	for _, canary := range []string{"alice@example.com", "Alice Smith", "bob@example.com", "Bob Jones", password} {
		if strings.Contains(everything, canary) {
			t.Errorf("audit or history leaks %q", canary)
		}
	}
}
