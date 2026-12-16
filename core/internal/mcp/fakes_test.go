package mcp

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"sync"
	"testing"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

const (
	canaryRow      = "CANARY-ROW-VALUE"
	canaryStmt     = "CANARY-STATEMENT-VALUE"
	canaryHost     = "canary-host.internal"
	canaryUser     = "canary_user"
	canaryPassword = "canary-password"
)

type sqlConn struct {
	mu      sync.Mutex
	cols    []engine.Column
	rows    [][]engine.Value
	ran     []string
	tables  []string
	plan    string
	dialect sqldialect.Dialect
}

func (*sqlConn) Ping(context.Context) error { return nil }
func (*sqlConn) ServerInfo(context.Context) (engine.ServerInfo, error) {
	return engine.ServerInfo{}, nil
}
func (*sqlConn) Close() error { return nil }
func (c *sqlConn) Dialect() sqldialect.Dialect {
	if c.dialect != nil {
		return c.dialect
	}
	return sqldialect.For(sqlsplit.Postgres)
}

func (c *sqlConn) Execute(_ context.Context, _ engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	c.record("plain")
	return c.stream(sink)
}

func (c *sqlConn) record(kind string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.ran = append(c.ran, kind)
}

func (c *sqlConn) executions() []string {
	c.mu.Lock()
	defer c.mu.Unlock()
	return append([]string(nil), c.ran...)
}

func (c *sqlConn) stream(sink engine.RowSink) (engine.Summary, error) {
	cols := c.cols
	if cols == nil {
		cols = []engine.Column{{Name: "v", TypeName: "text", Kind: engine.VText}}
	}
	if err := sink.Columns(cols); err != nil {
		return engine.Summary{}, err
	}
	for start := 0; start < len(c.rows); start += engine.MaxBatchRows {
		err := sink.Batch(c.rows[start:min(start+engine.MaxBatchRows, len(c.rows))])
		if errors.Is(err, engine.ErrStop) {
			break
		}
		if err != nil {
			return engine.Summary{}, err
		}
	}
	return engine.Summary{HasRows: true}, nil
}

func (c *sqlConn) ListDatabases(context.Context) ([]string, error) { return []string{"app"}, nil }
func (c *sqlConn) ListSchemas(context.Context, string) ([]string, error) {
	return []string{"public"}, nil
}
func (c *sqlConn) ListObjects(context.Context, string, string) ([]engine.SchemaObject, error) {
	var out []engine.SchemaObject
	for _, name := range c.tables {
		out = append(out, engine.SchemaObject{Name: name, Type: engine.ObjectTypeTable, EstimatedRows: 7})
	}
	return out, nil
}
func (c *sqlConn) DescribeTable(_ context.Context, _, schema, table string) (engine.TableDetails, error) {
	return engine.TableDetails{Schema: schema, Table: table,
		Columns:     []engine.ColumnDef{{Name: "id", TypeName: "int4", IsPrimaryKey: true}, {Name: "note", TypeName: "text", Nullable: true}},
		Indexes:     []engine.IndexDef{{Name: table + "_pkey", Columns: []string{"id"}, IsUnique: true}},
		ForeignKeys: []engine.ForeignKeyDef{{Columns: []string{"id"}, ReferencedSchema: "public", ReferencedTable: "other", ReferencedColumns: []string{"id"}}}}, nil
}

func (c *sqlConn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate}}
}
func (c *sqlConn) Explain(context.Context, engine.ExplainRequest) (engine.Plan, error) {
	c.record("explain")
	return engine.Plan{Raw: c.plan, RawFormat: engine.PlanRawText, Warnings: []string{"estimate"}}, nil
}

type readOnlySQLConn struct{ *sqlConn }

func (c readOnlySQLConn) ExecuteReadOnly(_ context.Context, _ engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	c.record("read-only")
	return c.stream(sink)
}

type docConn struct {
	mu    sync.Mutex
	docs  []string
	specs []engine.CursorSpec
}

func (*docConn) Ping(context.Context) error { return nil }
func (*docConn) ServerInfo(context.Context) (engine.ServerInfo, error) {
	return engine.ServerInfo{}, nil
}
func (*docConn) Close() error            { return nil }
func (*docConn) DefaultDatabase() string { return "app" }
func (*docConn) RunCommand(context.Context, string, engine.Document) (engine.Document, error) {
	return "{}", nil
}
func (c *docConn) OpenCursor(_ context.Context, spec engine.CursorSpec) (engine.DocCursor, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.specs = append(c.specs, spec)
	return &docCursor{docs: c.docs}, nil
}
func (c *docConn) opened() []engine.CursorSpec {
	c.mu.Lock()
	defer c.mu.Unlock()
	return append([]engine.CursorSpec(nil), c.specs...)
}

type docCursor struct {
	docs []string
	i    int
}

func (c *docCursor) Next(context.Context) (engine.Document, bool, error) {
	if c.i == len(c.docs) {
		return "", false, nil
	}
	c.i++
	return c.docs[c.i-1], true, nil
}
func (*docCursor) Close() error { return nil }

type fakeBackend struct {
	mu          sync.Mutex
	recs        []connections.Connection
	conns       map[string]engine.Conn
	opened      []string
	panicOnList bool
	onList      func(context.Context) error
}

var descriptors = map[string]engine.Descriptor{
	"postgres": {ID: "postgres", Capabilities: []engine.Capability{engine.CapConnect, engine.CapExecute, engine.CapSchemaInspector, engine.CapExplain}},
	"mssql":    {ID: "mssql", Capabilities: []engine.Capability{engine.CapConnect, engine.CapExecute, engine.CapSchemaInspector, engine.CapExplain}},
	"mongo":    {ID: "mongo", Capabilities: []engine.Capability{engine.CapConnect, engine.CapSchemaInspector, engine.CapShell}},
	"redis":    {ID: "redis", Capabilities: []engine.Capability{engine.CapConnect, engine.CapKeyValueStore}},
}

func (b *fakeBackend) List(ctx context.Context) ([]connections.Connection, error) {
	if b.panicOnList {
		panic("boom")
	}
	b.mu.Lock()
	onList := b.onList
	recs := append([]connections.Connection(nil), b.recs...)
	b.mu.Unlock()
	if onList != nil {
		if err := onList(ctx); err != nil {
			return nil, err
		}
	}
	return recs, nil
}

func (b *fakeBackend) setAccess(id string, access connections.McpAccess, production bool) {
	b.mu.Lock()
	defer b.mu.Unlock()
	for i := range b.recs {
		if b.recs[i].ID == id {
			b.recs[i].McpAccess, b.recs[i].Production = access, production
		}
	}
}
func (b *fakeBackend) Descriptor(id string) (engine.Descriptor, bool) {
	d, ok := descriptors[id]
	return d, ok
}
func (b *fakeBackend) Open(_ context.Context, id string) (engine.Conn, func(), error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.opened = append(b.opened, id)
	conn, ok := b.conns[id]
	if !ok {
		return nil, nil, fmt.Errorf("dial tcp %s: refused", canaryHost)
	}
	return conn, func() {}, nil
}
func (b *fakeBackend) openCount() int {
	b.mu.Lock()
	defer b.mu.Unlock()
	return len(b.opened)
}

func record(id, engineID string, access connections.McpAccess, production bool) connections.Connection {
	return connections.Connection{ID: id, Name: "name-" + id, EngineID: engineID, McpAccess: access, Production: production,
		Params: map[string]string{"host": canaryHost, "user": canaryUser}}
}

type harness struct {
	t       *testing.T
	backend *fakeBackend
	audit   *bytesBuffer
	session *mcpsdk.ClientSession
}

func newHarness(t *testing.T, backend *fakeBackend) *harness {
	t.Helper()
	h := &harness{t: t, backend: backend, audit: &bytesBuffer{}}
	h.session = connect(t, NewServer(Config{Backend: backend, Audit: h.audit}), "test-client")
	return h
}

func (h *harness) call(tool string, args map[string]any) *mcpsdk.CallToolResult {
	h.t.Helper()
	res, err := h.session.CallTool(h.t.Context(), &mcpsdk.CallToolParams{Name: tool, Arguments: args})
	if err != nil {
		h.t.Fatalf("%s: %v", tool, err)
	}
	return res
}

func text(res *mcpsdk.CallToolResult) string {
	var sb strings.Builder
	for _, c := range res.Content {
		if tc, ok := c.(*mcpsdk.TextContent); ok {
			sb.WriteString(tc.Text)
		}
	}
	return sb.String()
}

func errorKind(res *mcpsdk.CallToolResult) string {
	if !res.IsError {
		return ""
	}
	var body struct{ Error struct{ Kind string } }
	_ = json.Unmarshal([]byte(text(res)), &body)
	return body.Error.Kind
}

func decode[T any](t *testing.T, res *mcpsdk.CallToolResult) T {
	t.Helper()
	if res.IsError {
		t.Fatalf("tool error: %s", text(res))
	}
	var out T
	raw, _ := json.Marshal(res.StructuredContent)
	if err := json.Unmarshal(raw, &out); err != nil {
		t.Fatal(err)
	}
	return out
}

func textRows(values ...string) [][]engine.Value {
	rows := make([][]engine.Value, len(values))
	for i, v := range values {
		rows[i] = []engine.Value{engine.Text(v)}
	}
	return rows
}

type engineConn = engine.Conn

type bytesBuffer struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (w *bytesBuffer) Write(p []byte) (int, error) {
	w.mu.Lock()
	defer w.mu.Unlock()
	return w.b.Write(p)
}

func (w *bytesBuffer) String() string {
	w.mu.Lock()
	defer w.mu.Unlock()
	return w.b.String()
}

func connect(t *testing.T, srv *mcpsdk.Server, clientName string) *mcpsdk.ClientSession {
	t.Helper()
	ct, st := mcpsdk.NewInMemoryTransports()
	serverSession, err := srv.Connect(t.Context(), st, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = serverSession.Close() })
	session, err := mcpsdk.NewClient(&mcpsdk.Implementation{Name: clientName, Version: "1"}, nil).Connect(t.Context(), ct, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = session.Close() })
	return session
}

func (*docConn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate}}
}
func (c *docConn) Explain(_ context.Context, req engine.ExplainRequest) (engine.Plan, error) {
	return engine.Plan{Raw: `{"command":"` + req.Mongo.Command + `"}`, RawFormat: engine.PlanRawJSON}, nil
}
