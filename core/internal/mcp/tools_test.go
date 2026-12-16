package mcp

import (
	"context"
	"encoding/json"
	"fmt"
	"strings"
	"testing"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/history"
)

const (
	off  = connections.McpAccessOff
	read = connections.McpAccessRead
	rw   = connections.McpAccessReadWrite
)

func sqlHarness(t *testing.T, conn *sqlConn, access connections.McpAccess, readOnly bool) *harness {
	t.Helper()
	var c any = conn
	b := &fakeBackend{recs: []connections.Connection{record("c1", "postgres", access, false)}}
	if readOnly {
		b.conns = map[string]engineConn{"c1": readOnlySQLConn{conn}}
	} else {
		b.conns = map[string]engineConn{"c1": conn}
	}
	_ = c
	return newHarness(t, b)
}

func TestRunQueryGuardMatrix(t *testing.T) {
	refused := []string{
		"DELETE FROM t",
		"INSERT INTO t VALUES (1)",
		"UPDATE t SET a = 1",
		"DROP TABLE t",
		"SELECT 1; DELETE FROM t",
		"SELECT pg_terminate_backend(1)",
		"SELECT * FROM t FOR UPDATE",
		"SELECT * INTO copy FROM t",
		"",
	}
	for _, sql := range refused {
		conn := &sqlConn{rows: textRows("x")}
		h := sqlHarness(t, conn, read, true)
		res := h.call("run_query", map[string]any{"connection": "c1", "sql": sql})
		if got := errorKind(res); got != "NOT_READ_ONLY" && (sql != "" || got != "INVALID_ARGUMENTS") {
			t.Errorf("%q: kind %q (%s)", sql, got, text(res))
		}
		if strings.Contains(text(res), "tile") {
			t.Errorf("%q: refusal mentions a tile: %s", sql, text(res))
		}
		if ran := conn.executions(); len(ran) != 0 {
			t.Errorf("%q ran: %v", sql, ran)
		}
	}
	conn := &sqlConn{rows: textRows("x")}
	h := sqlHarness(t, conn, read, true)
	for _, sql := range []string{"SELECT 1", "WITH a AS (SELECT 1) SELECT * FROM a", "select v from t;"} {
		out := decode[runQueryOut](t, h.call("run_query", map[string]any{"connection": "c1", "sql": sql}))
		if out.RowCount != 1 || out.Rows[0][0] != "x" {
			t.Errorf("%q: %+v", sql, out)
		}
	}
	if ran := conn.executions(); len(ran) != 3 || ran[0] != "read-only" {
		t.Errorf("executed %v, want the read-only executor", ran)
	}
}

func TestAccessRefusalsFromEveryTool(t *testing.T) {
	tests := []struct {
		name       string
		access     connections.McpAccess
		production bool
		want       string
	}{
		{"production read", read, true, "PRODUCTION_REFUSED"},
		{"production hand-edited read_write", rw, true, "PRODUCTION_REFUSED"},
		{"production off", off, true, "PRODUCTION_REFUSED"},
		{"off", off, false, "ACCESS_DENIED"},
	}
	tools := map[string]map[string]any{
		"describe_schema": {"connection": "c1"},
		"run_query":       {"connection": "c1", "sql": "SELECT 1"},
		"explain_query":   {"connection": "c1", "sql": "SELECT 1"},
	}
	for _, tt := range tests {
		b := &fakeBackend{recs: []connections.Connection{record("c1", "postgres", tt.access, tt.production)}, conns: map[string]engineConn{"c1": readOnlySQLConn{&sqlConn{}}}}
		h := newHarness(t, b)
		for tool, args := range tools {
			if got := errorKind(h.call(tool, args)); got != tt.want {
				t.Errorf("%s on %s: kind %q, want %s", tool, tt.name, got, tt.want)
			}
		}
		if b.openCount() != 0 {
			t.Errorf("%s: a refused connection was opened", tt.name)
		}
	}
}

func TestListConnectionsHidesRefusedAndLeaksNothing(t *testing.T) {
	b := &fakeBackend{recs: []connections.Connection{
		record("dev", "postgres", read, false),
		record("rw", "postgres", rw, false),
		record("prod", "postgres", read, true),
		record("closed", "postgres", off, false),
		record("docs", "mongo", read, false),
		record("cache", "redis", read, false),
	}}
	h := newHarness(t, b)
	res := h.call("list_connections", nil)
	out := decode[listConnectionsOut](t, res)
	got := map[string]string{}
	for _, c := range out.Connections {
		got[c.ID] = c.Access + "/" + c.Kind
	}
	want := map[string]string{"dev": "read/sql", "rw": "read_write/sql", "docs": "read/document"}
	if fmt.Sprint(got) != fmt.Sprint(want) {
		t.Errorf("listed %v, want %v", got, want)
	}
	for _, secret := range []string{canaryHost, canaryUser, "prod", "closed", "cache"} {
		if strings.Contains(text(res), secret) {
			t.Errorf("reply holds %q: %s", secret, text(res))
		}
	}
}

func TestReadNeedsReadOnlyGuaranteeButReadWriteDoesNot(t *testing.T) {
	plain := &sqlConn{rows: textRows("x")}
	h := sqlHarness(t, plain, read, false)
	if got := errorKind(h.call("run_query", map[string]any{"connection": "c1", "sql": "SELECT 1"})); got != "READ_ONLY_UNAVAILABLE" {
		t.Errorf("READ without guarantee: %q", got)
	}
	h = sqlHarness(t, &sqlConn{rows: textRows("x")}, rw, false)
	if out := decode[runQueryOut](t, h.call("run_query", map[string]any{"connection": "c1", "sql": "SELECT 1"})); out.RowCount != 1 {
		t.Errorf("READ_WRITE: %+v", out)
	}
	if got := errorKind(h.call("run_query", map[string]any{"connection": "c1", "sql": "DELETE FROM t"})); got != "NOT_READ_ONLY" {
		t.Errorf("READ_WRITE delete: %q", got)
	}
}

func TestConnectionByNameAndUnknown(t *testing.T) {
	conn := &sqlConn{rows: textRows("x")}
	h := sqlHarness(t, conn, read, true)
	if out := decode[runQueryOut](t, h.call("run_query", map[string]any{"connection": "NAME-c1", "sql": "SELECT 1"})); out.RowCount != 1 {
		t.Errorf("by name: %+v", out)
	}
	if got := errorKind(h.call("run_query", map[string]any{"connection": "nope", "sql": "SELECT 1"})); got != "CONNECTION_NOT_FOUND" {
		t.Errorf("unknown: %q", got)
	}
}

func TestConnectFailureHidesHost(t *testing.T) {
	b := &fakeBackend{recs: []connections.Connection{record("c1", "postgres", read, false)}, conns: map[string]engineConn{}}
	res := newHarness(t, b).call("run_query", map[string]any{"connection": "c1", "sql": "SELECT 1"})
	if errorKind(res) != "QUERY_FAILED" || strings.Contains(text(res), canaryHost) {
		t.Errorf("%s", text(res))
	}
}

func TestRunQueryBounds(t *testing.T) {
	many := make([]string, 1500)
	for i := range many {
		many[i] = fmt.Sprint(i)
	}
	big := strings.Repeat("é", 5000)
	tests := []struct {
		name     string
		rows     []string
		args     map[string]any
		wantRows int
		truncate bool
		cellsCut bool
	}{
		{"default", many, map[string]any{}, DefaultRows, true, false},
		{"smaller", many, map[string]any{"limit": 5}, 5, true, false},
		{"never more than max", many, map[string]any{"limit": 100000}, MaxRows, true, false},
		{"fits", many[:3], map[string]any{}, 3, false, false},
		{"cells cut", []string{big}, map[string]any{}, 1, false, true},
	}
	for _, tt := range tests {
		h := sqlHarness(t, &sqlConn{rows: textRows(tt.rows...)}, read, true)
		args := map[string]any{"connection": "c1", "sql": "SELECT 1"}
		for k, v := range tt.args {
			args[k] = v
		}
		res := h.call("run_query", args)
		out := decode[runQueryOut](t, res)
		if out.RowCount != tt.wantRows || out.Truncated != tt.truncate || out.CellsCut != tt.cellsCut {
			t.Errorf("%s: rows=%d truncated=%v cut=%v", tt.name, out.RowCount, out.Truncated, out.CellsCut)
		}
		if tt.cellsCut {
			if cell := out.Rows[0][0].(string); len(cell) > MaxCellBytes+len("…") || !strings.HasSuffix(cell, "…") {
				t.Errorf("%s: cell is %d bytes", tt.name, len(cell))
			}
		}
	}
}

func TestReplyStaysWithinByteCap(t *testing.T) {
	cell := strings.Repeat("x", MaxCellBytes)
	rows := make([]string, 300)
	for i := range rows {
		rows[i] = cell
	}
	h := sqlHarness(t, &sqlConn{rows: textRows(rows...)}, read, true)
	res := h.call("run_query", map[string]any{"connection": "c1", "sql": "SELECT 1", "limit": 300})
	out := decode[runQueryOut](t, res)
	raw, _ := json.Marshal(out)
	if len(raw) > MaxReplyBytes || !out.Truncated || out.RowCount == 0 || out.RowCount >= 300 {
		t.Errorf("reply %d bytes, rows=%d truncated=%v", len(raw), out.RowCount, out.Truncated)
	}
}

func TestQueryTimeoutIsClamped(t *testing.T) {
	b, terr := boundsFor(0, 3600)
	if terr != nil || b.Timeout != MaxTimeout {
		t.Errorf("timeout %v %v", b.Timeout, terr)
	}
	if b, _ = boundsFor(0, 2); b.Timeout.Seconds() != 2 {
		t.Errorf("asked for less: %v", b.Timeout)
	}
	if _, terr = boundsFor(-1, 0); terr == nil {
		t.Error("negative limit accepted")
	}
}

func TestDescribeSchemaPages(t *testing.T) {
	var names []string
	for i := range 250 {
		names = append(names, fmt.Sprintf("t%03d", i))
	}
	h := sqlHarness(t, &sqlConn{tables: names}, read, true)
	var seen []string
	cursor := ""
	for range 5 {
		args := map[string]any{"connection": "c1"}
		if cursor != "" {
			args["cursor"] = cursor
		}
		out := decode[describeSchemaOut](t, h.call("describe_schema", args))
		for _, tbl := range out.Tables {
			seen = append(seen, tbl.Name)
		}
		if out.Total != 250 || len(out.Tables) > tablesPerPage {
			t.Fatalf("total=%d page=%d", out.Total, len(out.Tables))
		}
		if cursor = out.NextCursor; cursor == "" {
			break
		}
	}
	if len(seen) != 250 || seen[0] != "t000" || seen[249] != "t249" {
		t.Errorf("saw %d tables", len(seen))
	}
	out := decode[describeSchemaOut](t, h.call("describe_schema", map[string]any{"connection": "c1", "pattern": "T24"}))
	if len(out.Tables) != 10 || out.NextCursor != "" || out.Tables[0].Columns[0].Name != "id" || !out.Tables[0].Columns[0].PrimaryKey ||
		out.Tables[0].ForeignKeys[0].References != "public.other(id)" {
		t.Errorf("filtered: %+v", out.Tables[0])
	}
	if got := errorKind(h.call("describe_schema", map[string]any{"connection": "c1", "cursor": "abc"})); got != "INVALID_ARGUMENTS" {
		t.Errorf("bad cursor: %q", got)
	}
}

func TestExplainQuery(t *testing.T) {
	conn := &sqlConn{plan: "Seq Scan on t"}
	h := sqlHarness(t, conn, read, true)
	out := decode[explainQueryOut](t, h.call("explain_query", map[string]any{"connection": "c1", "sql": "SELECT * FROM t"}))
	if out.Plan != "Seq Scan on t" || out.Format != "text" {
		t.Errorf("%+v", out)
	}
	if got := errorKind(h.call("explain_query", map[string]any{"connection": "c1", "sql": "DELETE FROM t"})); got != "NOT_READ_ONLY" {
		t.Errorf("explain write: %q", got)
	}
}

func mongoHarness(t *testing.T, access connections.McpAccess, docs ...string) (*harness, *docConn) {
	t.Helper()
	conn := &docConn{docs: docs}
	b := &fakeBackend{recs: []connections.Connection{record("m1", "mongo", access, false)}, conns: map[string]engineConn{"m1": conn}}
	return newHarness(t, b), conn
}

func TestMongoRunQuery(t *testing.T) {
	h, conn := mongoHarness(t, read, `{"_id":1,"name":"Ada"}`, `{"_id":2,"name":"Grace"}`)
	out := decode[runQueryOut](t, h.call("run_query", map[string]any{"connection": "m1", "collection": "users", "command": "find",
		"filter": map[string]any{"active": true}, "sort": map[string]any{"name": 1}}))
	if out.RowCount != 2 || len(out.Columns) != 2 {
		t.Errorf("find: %+v", out)
	}
	spec := conn.opened()[0]
	if spec.Database != "app" || spec.Collection != "users" || spec.Filter != `{"active":true}` || spec.Sort != `{"name":1}` || spec.Limit != DefaultRows+1 {
		t.Errorf("spec %+v", spec)
	}
	out = decode[runQueryOut](t, h.call("run_query", map[string]any{"connection": "m1", "collection": "users", "command": "aggregate",
		"pipeline": []any{map[string]any{"$match": map[string]any{"a": 1}}, map[string]any{"$limit": 5}}}))
	if out.RowCount != 2 {
		t.Errorf("aggregate: %+v", out)
	}
	out = decode[runQueryOut](t, h.call("run_query", map[string]any{"connection": "m1", "sql": "SELECT name FROM users"}))
	if out.RowCount != 2 {
		t.Errorf("sql mode: %+v", out)
	}
}

func TestMongoExplain(t *testing.T) {
	h, _ := mongoHarness(t, read)
	out := decode[explainQueryOut](t, h.call("explain_query", map[string]any{"connection": "m1", "collection": "c", "command": "find"}))
	if out.Format != "json" || out.Plan != `{"command":"find"}` {
		t.Errorf("%+v", out)
	}
}

func TestMongoStageAllowlist(t *testing.T) {
	pipelines := map[string][]any{
		"$out":                   {map[string]any{"$out": "x"}},
		"$merge":                 {map[string]any{"$match": map[string]any{}}, map[string]any{"$merge": map[string]any{"into": "x"}}},
		"$function nested":       {map[string]any{"$addFields": map[string]any{"a": map[string]any{"$function": map[string]any{"body": "x", "args": []any{}, "lang": "js"}}}}},
		"$accumulator in $group": {map[string]any{"$group": map[string]any{"_id": 1, "a": map[string]any{"$accumulator": map[string]any{}}}}},
		"$where in $match":       {map[string]any{"$match": map[string]any{"$where": "this.a"}}},
		"$out in $facet":         {map[string]any{"$facet": map[string]any{"a": []any{map[string]any{"$out": "x"}}}}},
		"$merge in $lookup":      {map[string]any{"$lookup": map[string]any{"from": "y", "pipeline": []any{map[string]any{"$merge": "x"}}, "as": "z"}}},
	}
	h, conn := mongoHarness(t, read, `{"a":1}`)
	for name, pipeline := range pipelines {
		if got := errorKind(h.call("run_query", map[string]any{"connection": "m1", "collection": "c", "command": "aggregate", "pipeline": pipeline})); got != "NOT_READ_ONLY" {
			t.Errorf("%s: %q", name, got)
		}
		if got := errorKind(h.call("explain_query", map[string]any{"connection": "m1", "collection": "c", "command": "aggregate", "pipeline": pipeline})); got != "NOT_READ_ONLY" {
			t.Errorf("explain %s: %q", name, got)
		}
	}
	if got := errorKind(h.call("run_query", map[string]any{"connection": "m1", "collection": "c", "command": "find", "filter": map[string]any{"$where": "1"}})); got != "NOT_READ_ONLY" {
		t.Errorf("find $where: %q", got)
	}
	if got := errorKind(h.call("run_query", map[string]any{"connection": "m1", "collection": "c", "command": "update"})); got != "INVALID_ARGUMENTS" {
		t.Errorf("update command: %q", got)
	}
	if got := errorKind(h.call("run_query", map[string]any{"connection": "m1", "sql": "SELECT 1", "collection": "c", "command": "find"})); got != "INVALID_ARGUMENTS" {
		t.Errorf("sql and command: %q", got)
	}
	if n := len(conn.opened()); n != 0 {
		t.Errorf("%d cursors opened for refused commands", n)
	}
}

func TestMongoProductionRefused(t *testing.T) {
	conn := &docConn{}
	b := &fakeBackend{recs: []connections.Connection{record("m1", "mongo", read, true)}, conns: map[string]engineConn{"m1": conn}}
	h := newHarness(t, b)
	if got := errorKind(h.call("run_query", map[string]any{"connection": "m1", "sql": "SELECT 1"})); got != "PRODUCTION_REFUSED" {
		t.Errorf("%q", got)
	}
}

func TestAuditAndHistoryCanary(t *testing.T) {
	store, err := history.NewStore(":memory:", 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	conn := &sqlConn{rows: textRows(canaryRow)}
	b := &fakeBackend{recs: []connections.Connection{record("c1", "postgres", read, false)}, conns: map[string]engineConn{"c1": readOnlySQLConn{conn}}}
	h := &harness{t: t, backend: b}
	h.audit = new(bytesBuffer)
	srv := NewServer(Config{Backend: b, Audit: h.audit, History: store})
	h.session = connect(t, srv, "claude-code")

	stmt := "SELECT v FROM t WHERE name = '" + canaryStmt + "'"
	reply := h.call("run_query", map[string]any{"connection": "c1", "sql": stmt})
	if !strings.Contains(text(reply), canaryRow) {
		t.Fatal("run_query rows must reach the client")
	}
	h.call("run_query", map[string]any{"connection": "c1", "sql": "DELETE FROM t WHERE x = '" + canaryStmt + "'"})
	h.call("list_connections", nil)
	h.call("describe_schema", map[string]any{"connection": "nope"})

	audit := h.audit.String()
	for _, secret := range []string{canaryRow, canaryStmt, canaryHost, canaryUser, canaryPassword, "SELECT", "DELETE"} {
		if strings.Contains(audit, secret) {
			t.Errorf("audit holds %q:\n%s", secret, audit)
		}
	}
	lines := strings.Split(strings.TrimSpace(audit), "\n")
	if len(lines) != 4 {
		t.Fatalf("%d audit lines:\n%s", len(lines), audit)
	}
	var first, second auditLine
	_ = json.Unmarshal([]byte(lines[0]), &first)
	_ = json.Unmarshal([]byte(lines[1]), &second)
	if first.Client != "claude-code" || first.Tool != "run_query" || first.ConnectionID != "c1" || first.Classification != "read" ||
		first.Rows != 1 || first.ErrorKind != "" || first.Fingerprint == "" {
		t.Errorf("first: %+v", first)
	}
	if second.ErrorKind != "NOT_READ_ONLY" || second.Classification != "write" {
		t.Errorf("second: %+v", second)
	}

	entries, _, err := store.List(context.Background(), "", "", 10, 0)
	if err != nil || len(entries) != 2 {
		t.Fatalf("history %v %d", err, len(entries))
	}
	for _, e := range entries {
		if e.Source != "mcp" || e.ClientName != "claude-code" || e.ConnectionID != "c1" || !strings.Contains(e.QueryText, canaryStmt) {
			t.Errorf("history entry %+v", e)
		}
	}
	if strings.Contains(entries[0].Error+entries[1].Error, canaryRow) {
		t.Error("history error holds a row value")
	}
}

func TestClientNameFromInitializeWhenMetaIsAbsent(t *testing.T) {
	req := &mcpsdk.CallToolRequest{Params: &mcpsdk.CallToolParamsRaw{}}
	if got := clientName(req); got != "unknown" {
		t.Errorf("no session: %q", got)
	}
	req.Params.Meta = mcpsdk.Meta{mcpsdk.MetaKeyClientInfo: map[string]any{"name": "cursor"}}
	if got := clientName(req); got != "cursor" {
		t.Errorf("meta: %q", got)
	}
}

func TestPanicIsRecoveredAndServerKeepsServing(t *testing.T) {
	b := &fakeBackend{recs: []connections.Connection{record("c1", "postgres", read, false)}, panicOnList: true}
	h := newHarness(t, b)
	if _, err := h.session.CallTool(t.Context(), &mcpsdk.CallToolParams{Name: "list_connections"}); err == nil {
		t.Fatal("a panicking tool must fail the call")
	}
	b.panicOnList = false
	if out := decode[listConnectionsOut](t, h.call("list_connections", nil)); len(out.Connections) != 1 {
		t.Errorf("after the panic: %+v", out)
	}
}
