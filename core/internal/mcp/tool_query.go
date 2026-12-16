package mcp

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/google/jsonschema-go/jsonschema"
	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/dashboard/tilerun"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/readonly"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

type runQueryIn struct {
	Connection     string           `json:"connection" jsonschema:"connection id or name from list_connections"`
	SQL            string           `json:"sql,omitempty" jsonschema:"one read statement; on MongoDB, SQL Mode text"`
	Database       string           `json:"database,omitempty" jsonschema:"MongoDB database; empty for the connection's default"`
	Collection     string           `json:"collection,omitempty" jsonschema:"MongoDB collection for a find or aggregate command"`
	Command        string           `json:"command,omitempty" jsonschema:"MongoDB only: find or aggregate, instead of sql"`
	Filter         map[string]any   `json:"filter,omitempty" jsonschema:"find filter"`
	Projection     map[string]any   `json:"projection,omitempty" jsonschema:"find projection"`
	Sort           map[string]any   `json:"sort,omitempty" jsonschema:"find sort"`
	Pipeline       []map[string]any `json:"pipeline,omitempty" jsonschema:"aggregate stages; $out, $merge, $function, $accumulator and $where are refused"`
	Limit          int              `json:"limit,omitempty" jsonschema:"rows to return; default 200, at most 1000"`
	TimeoutSeconds int              `json:"timeout_seconds,omitempty" jsonschema:"at most 30"`
}

type columnOut struct {
	Name string `json:"name"`
	Type string `json:"type,omitempty"`
}

type runQueryOut struct {
	Columns   []columnOut `json:"columns"`
	Rows      [][]any     `json:"rows"`
	RowCount  int         `json:"row_count"`
	Truncated bool        `json:"truncated" jsonschema:"more rows exist than were returned"`
	CellsCut  bool        `json:"cells_cut,omitempty" jsonschema:"some text cells were cut to 4 KiB"`
	ElapsedMS uint32      `json:"elapsed_ms"`
}

func runQuerySchema() *jsonschema.Schema {
	schema, err := jsonschema.For[runQueryOut](nil)
	if err != nil {
		panic(fmt.Sprintf("mcp: run_query output schema: %v", err))
	}
	return schema
}

// The reply is encoded once here: returning a typed output would have the SDK encode it, parse it back to validate it, and encode it again.
func (s *server) runQuery(ctx context.Context, req *mcpsdk.CallToolRequest, in runQueryIn) (*mcpsdk.CallToolResult, any, error) {
	c := s.begin("run_query", req)
	out, terr := s.query(ctx, c, in)
	if res, _, _ := reply(c, out, terr); res != nil {
		return res, nil, nil
	}
	raw, err := json.Marshal(out)
	if err != nil {
		return nil, nil, fmt.Errorf("marshaling output: %w", err)
	}
	return &mcpsdk.CallToolResult{
		Content:           []mcpsdk.Content{&mcpsdk.TextContent{Text: string(raw)}},
		StructuredContent: json.RawMessage(raw),
	}, nil, nil
}

func boundsFor(limit, timeoutSeconds int) (tilerun.Bounds, *toolError) {
	if limit < 0 || timeoutSeconds < 0 {
		return tilerun.Bounds{}, invalid("limit and timeout_seconds cannot be negative")
	}
	rows, timeout := DefaultRows, MaxTimeout
	if limit > 0 {
		rows = min(limit, MaxRows)
	}
	if timeoutSeconds > 0 {
		timeout = min(max(time.Duration(timeoutSeconds)*time.Second, minTimeout), MaxTimeout)
	}
	// Cells are cut after the read, so the read budget is wider than the reply.
	return tilerun.Bounds{Rows: rows, Bytes: 4 * MaxReplyBytes, Timeout: timeout}, nil
}

func (s *server) query(ctx context.Context, c *call, in runQueryIn) (runQueryOut, *toolError) {
	b, terr := boundsFor(in.Limit, in.TimeoutSeconds)
	if terr != nil {
		return runQueryOut{}, terr
	}
	native := in.Command != "" || in.Collection != ""
	if in.SQL != "" && native || in.SQL == "" && !native {
		return runQueryOut{}, invalid("give either sql, or collection with command find or aggregate")
	}
	t, terr := s.open(ctx, c, in.Connection, true)
	if terr != nil {
		return runQueryOut{}, terr
	}
	defer t.close()
	var (
		data    *queravuev1.ChartData
		failure *queravuev1.DashboardError
	)
	if t.dialect != nil {
		if native {
			return runQueryOut{}, invalid("collection and command are for MongoDB; this connection takes sql")
		}
		c.statement = in.SQL
		c.class = classify(t.dialect.Lexer(), in.SQL)
		data, failure = tilerun.RunSQL(ctx, tilerun.Target{Conn: t.conn, Lexer: t.dialect.Lexer(), DialectID: t.dialect.ID(), Production: !t.writes}, in.SQL, b)
	} else {
		data, terr = s.runDocument(ctx, c, t.conn, in, b)
		if terr != nil {
			return runQueryOut{}, terr
		}
	}
	if failure != nil {
		return runQueryOut{}, queryError(failure)
	}
	out := replyFromChart(data)
	c.rows = uint64(out.RowCount) //nolint:gosec // RowCount is non-negative
	return out, nil
}

func classify(d sqlsplit.Dialect, text string) string {
	stmt, err := explain.SingleStatement(d, text)
	if err != nil {
		return ""
	}
	switch explain.ClassifySQL(d, stmt) {
	case explain.ClassRead:
		return "read"
	case explain.ClassDDL:
		return "ddl"
	}
	return "write"
}

type mongoCommand struct {
	collection string
	command    string
	body       map[string]any
}

// body is the find or aggregate command in the form the explain target takes.
func mongoBody(in runQueryIn) (mongoCommand, *toolError) {
	if in.Collection == "" || (in.Command != "find" && in.Command != "aggregate") {
		return mongoCommand{}, invalid("a MongoDB command needs a collection and command find or aggregate")
	}
	m := mongoCommand{collection: in.Collection, command: in.Command, body: map[string]any{}}
	set := func(key string, v any, present bool) {
		if present {
			m.body[key] = v
		}
	}
	if in.Command == "find" {
		set("filter", in.Filter, len(in.Filter) > 0)
		set("projection", in.Projection, len(in.Projection) > 0)
		set("sort", in.Sort, len(in.Sort) > 0)
	} else {
		if len(in.Pipeline) == 0 {
			return mongoCommand{}, invalid("an aggregate needs a pipeline")
		}
		set("pipeline", in.Pipeline, true)
	}
	return m, nil
}

func forbiddenOperator(body map[string]any) *toolError {
	raw, err := json.Marshal(body)
	if err != nil {
		return invalid("the command is not valid JSON")
	}
	if op := readonly.ForbiddenMongoOperator(string(raw)); op != "" {
		return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_NOT_READ_ONLY, "the command uses "+op, "run_query reads with find and aggregate; it never writes or runs server-side code.")
	}
	return nil
}

func mongoDatabase(conn engine.Conn, asked string) (string, *toolError) {
	if asked != "" {
		return asked, nil
	}
	if d, ok := engine.As[engine.DefaultDatabaser](conn); ok && d.DefaultDatabase() != "" {
		return d.DefaultDatabase(), nil
	}
	return "", invalid("the connection has no default database; pass database")
}

func (s *server) runDocument(ctx context.Context, c *call, conn engine.Conn, in runQueryIn, b tilerun.Bounds) (*queravuev1.ChartData, *toolError) {
	backend, ok := engine.As[engine.ShellBackend](conn)
	if !ok {
		return nil, invalid("this connection cannot run queries")
	}
	database, terr := mongoDatabase(conn, in.Database)
	if terr != nil {
		return nil, terr
	}
	var data *queravuev1.ChartData
	var failure *queravuev1.DashboardError
	if in.SQL != "" {
		c.statement, c.class = in.SQL, "read"
		data, failure = tilerun.RunMongoSQL(ctx, backend, database, in.SQL, b)
	} else {
		m, terr := mongoBody(in)
		if terr != nil {
			return nil, terr
		}
		c.class = "read"
		if terr := forbiddenOperator(m.body); terr != nil {
			return nil, terr
		}
		c.statement = mongoText(m)
		data, failure = tilerun.RunMongoCursor(ctx, backend, cursorSpec(database, m, b), b)
	}
	if failure != nil {
		return nil, queryError(failure)
	}
	return data, nil
}

func mongoText(m mongoCommand) string {
	raw, _ := json.Marshal(m.body)
	return fmt.Sprintf("db.%s.%s(%s)", m.collection, m.command, raw)
}

func cursorSpec(database string, m mongoCommand, b tilerun.Bounds) engine.CursorSpec {
	spec := engine.CursorSpec{
		Database: database, Collection: m.collection, Limit: uint64(b.Rows) + 1, BatchSize: b.Rows + 1, //nolint:gosec // Rows is at most MaxRows
		MaxTimeMS: uint32(b.Timeout.Milliseconds()), //nolint:gosec // at most 30 s
	}
	field := func(key string) string {
		if v, ok := m.body[key]; ok {
			raw, _ := json.Marshal(v)
			return string(raw)
		}
		return ""
	}
	if m.command == "aggregate" {
		spec.Kind, spec.Pipeline = engine.CursorAggregate, field("pipeline")
		return spec
	}
	spec.Kind, spec.Filter, spec.Projection, spec.Sort = engine.CursorFind, field("filter"), field("projection"), field("sort")
	return spec
}
