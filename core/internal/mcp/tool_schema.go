package mcp

import (
	"context"
	"fmt"
	"strconv"
	"strings"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type describeSchemaIn struct {
	Connection string `json:"connection" jsonschema:"connection id or name from list_connections"`
	Database   string `json:"database,omitempty" jsonschema:"database; empty for the connection's own"`
	Schema     string `json:"schema,omitempty" jsonschema:"schema; empty for all schemas"`
	Pattern    string `json:"pattern,omitempty" jsonschema:"keep tables whose name contains this text, ignoring case"`
	Cursor     string `json:"cursor,omitempty" jsonschema:"next_cursor of the previous page"`
}

type columnInfo struct {
	Name       string `json:"name"`
	Type       string `json:"type"`
	Nullable   bool   `json:"nullable"`
	PrimaryKey bool   `json:"primary_key,omitempty"`
}

type indexInfo struct {
	Name    string   `json:"name"`
	Columns []string `json:"columns"`
	Unique  bool     `json:"unique,omitempty"`
}

type foreignKeyInfo struct {
	Columns    []string `json:"columns"`
	References string   `json:"references"`
}

type tableInfo struct {
	Schema        string           `json:"schema,omitempty"`
	Name          string           `json:"name"`
	Type          string           `json:"type"`
	EstimatedRows int64            `json:"estimated_rows"`
	Columns       []columnInfo     `json:"columns"`
	Indexes       []indexInfo      `json:"indexes,omitempty"`
	ForeignKeys   []foreignKeyInfo `json:"foreign_keys,omitempty"`
}

type describeSchemaOut struct {
	Tables     []tableInfo `json:"tables"`
	Total      int         `json:"total" jsonschema:"tables matching in all pages"`
	NextCursor string      `json:"next_cursor,omitempty"`
}

type objectRef struct {
	schema string
	engine.SchemaObject
}

func (s *server) describeSchema(ctx context.Context, req *mcpsdk.CallToolRequest, in describeSchemaIn) (*mcpsdk.CallToolResult, describeSchemaOut, error) {
	c := s.begin("describe_schema", req)
	out, terr := s.describe(ctx, c, in)
	return reply(c, out, terr)
}

func (s *server) describe(ctx context.Context, c *call, in describeSchemaIn) (describeSchemaOut, *toolError) {
	out := describeSchemaOut{Tables: []tableInfo{}}
	offset := 0
	if in.Cursor != "" {
		n, err := strconv.Atoi(in.Cursor)
		if err != nil || n < 0 {
			return out, invalid("cursor is not a next_cursor from a previous page")
		}
		offset = n
	}
	ctx, cancel := context.WithTimeout(ctx, MaxTimeout)
	defer cancel()
	t, terr := s.open(ctx, c, in.Connection, false)
	if terr != nil {
		return out, terr
	}
	defer t.close()
	inspector, ok := engine.As[engine.SchemaInspector](t.conn)
	if !ok {
		return out, invalid("this connection cannot describe its schema")
	}
	objects, err := listObjects(ctx, inspector, in)
	if err != nil {
		return out, s.failure(ctx, "list objects", err)
	}
	out.Total = len(objects)
	end := min(offset+tablesPerPage, len(objects))
	for i := min(offset, end); i < end; i++ {
		out.Tables = append(out.Tables, describeObject(ctx, inspector, in.Database, objects[i]))
	}
	if end < len(objects) {
		out.NextCursor = strconv.Itoa(end)
	}
	c.rows = uint64(len(out.Tables))
	return out, nil
}

func listObjects(ctx context.Context, inspector engine.SchemaInspector, in describeSchemaIn) ([]objectRef, error) {
	schemas := []string{in.Schema}
	if in.Schema == "" {
		listed, err := inspector.ListSchemas(ctx, in.Database)
		if err != nil {
			return nil, fmt.Errorf("list schemas: %w", err)
		}
		if len(listed) > 0 {
			schemas = listed
		}
	}
	pattern := strings.ToLower(in.Pattern)
	var all []objectRef
	for _, schema := range schemas {
		objs, err := inspector.ListObjects(ctx, in.Database, schema)
		if err != nil {
			return nil, fmt.Errorf("list objects: %w", err)
		}
		for _, o := range objs {
			if strings.HasPrefix(o.Name, "system.") || !strings.Contains(strings.ToLower(o.Name), pattern) {
				continue
			}
			all = append(all, objectRef{schema: schema, SchemaObject: o})
		}
	}
	return all, nil
}

func describeObject(ctx context.Context, inspector engine.SchemaInspector, database string, o objectRef) tableInfo {
	info := tableInfo{Schema: o.schema, Name: o.Name, Type: string(o.Type), EstimatedRows: o.EstimatedRows, Columns: []columnInfo{}}
	d, err := inspector.DescribeTable(ctx, database, o.schema, o.Name)
	if err != nil {
		return info
	}
	for _, col := range d.Columns {
		info.Columns = append(info.Columns, columnInfo{Name: col.Name, Type: col.TypeName, Nullable: col.Nullable, PrimaryKey: col.IsPrimaryKey})
	}
	for _, ix := range d.Indexes {
		info.Indexes = append(info.Indexes, indexInfo{Name: ix.Name, Columns: ix.Columns, Unique: ix.IsUnique})
	}
	for _, fk := range d.ForeignKeys {
		ref := fk.ReferencedTable
		if fk.ReferencedSchema != "" {
			ref = fk.ReferencedSchema + "." + ref
		}
		info.ForeignKeys = append(info.ForeignKeys, foreignKeyInfo{Columns: fk.Columns, References: ref + "(" + strings.Join(fk.ReferencedColumns, ", ") + ")"})
	}
	return info
}

// failure maps an engine error to a tool error; engine messages can name hosts, so only its class and a database message reach the client.
func (s *server) failure(ctx context.Context, op string, err error) *toolError {
	if ctx.Err() != nil {
		return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_TIMEOUT, op+" was cancelled or ran past its timeout", "")
	}
	msg := op + " failed"
	if ee, ok := errorsAsEngine(err); ok && ee.Msg != "" {
		msg = ee.Msg
	}
	s.log.Warn("mcp: "+op, "err_kind", engine.KindOf(err).String())
	return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_QUERY_FAILED, msg, "")
}
