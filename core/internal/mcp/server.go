// Package mcp serves Queravue's MCP tools (ADR 0041). It builds a server and
// leaves the transport to the caller.
package mcp

import (
	"context"
	"fmt"
	"io"
	"log/slog"
	"runtime/debug"
	"time"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/history"
)

// Bounds of one reply (ADR 0041 §3).
const (
	DefaultRows     = 200
	MaxRows         = 1000
	MaxReplyBytes   = 256 << 10
	MaxCellBytes    = 4 << 10
	MaxTimeout      = 30 * time.Second
	minTimeout      = time.Second
	tablesPerPage   = 100
	serverName      = "queravue"
	serverVersion   = "1"
	serverInstructs = "Queravue gives read-only access to databases the user enabled for MCP. " +
		"Call list_connections first, then describe_schema, then run_query."
)

// Config wires the tools to core. History and Audit may be nil.
type Config struct {
	Backend Backend
	History *history.Store
	// Audit receives one NDJSON line per call; it never carries statement text or values.
	Audit io.Writer
	Log   *slog.Logger
	Now   func() time.Time
	// Approvals, when set, adds the execute tool; each write waits for a person.
	Approvals *Approvals
}

type server struct {
	backend   Backend
	history   *history.Store
	audit     io.Writer
	log       *slog.Logger
	now       func() time.Time
	approvals *Approvals
}

// NewServer returns an MCP server with the read tools; attach a transport with Connect.
func NewServer(cfg Config) *mcpsdk.Server {
	s := &server{backend: cfg.Backend, history: cfg.History, audit: cfg.Audit, log: cfg.Log, now: cfg.Now, approvals: cfg.Approvals}
	if s.log == nil {
		s.log = slog.Default()
	}
	if s.now == nil {
		s.now = time.Now
	}
	srv := mcpsdk.NewServer(&mcpsdk.Implementation{Name: serverName, Version: serverVersion}, &mcpsdk.ServerOptions{Instructions: serverInstructs})
	srv.AddReceivingMiddleware(s.recoverPanics)
	if s.approvals != nil {
		srv.AddReceivingMiddleware(s.filterExecuteTool)
	}
	mcpsdk.AddTool(srv, &mcpsdk.Tool{Name: "list_connections",
		Description: "List the connections you may use: id, name, engine and access level."}, s.listConnections)
	mcpsdk.AddTool(srv, &mcpsdk.Tool{Name: "describe_schema",
		Description: "Describe tables or collections with columns, keys and indexes, 100 per page. Pass next_cursor as cursor for the next page."}, s.describeSchema)
	mcpsdk.AddTool(srv, &mcpsdk.Tool{Name: "run_query", OutputSchema: runQuerySchema(),
		Description: "Run one read-only query and return up to 200 rows (1,000 max). SQL, or on MongoDB SQL Mode text or a find/aggregate command. It never changes data."}, s.runQuery)
	mcpsdk.AddTool(srv, &mcpsdk.Tool{Name: "explain_query",
		Description: "Show the estimated plan of one read query without running it."}, s.explainQuery)
	if s.approvals != nil {
		mcpsdk.AddTool(srv, &mcpsdk.Tool{Name: "execute",
			Description: "Run one statement that changes data or schema, on a read_write connection. A person approves the exact statement in Queravue first; this call waits up to 120 seconds for the answer."}, s.execute)
	}
	return srv
}

// The SDK recovers no panics, and one would end core (AGENTS.md rule 6).
func (s *server) recoverPanics(next mcpsdk.MethodHandler) mcpsdk.MethodHandler {
	return func(ctx context.Context, method string, req mcpsdk.Request) (res mcpsdk.Result, err error) {
		defer func() {
			if r := recover(); r != nil {
				s.log.Error("mcp: handler panic", "method", method, "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
				crashreport.Record("mcp: handler panic", r)
				res, err = nil, fmt.Errorf("internal error in %s", method)
			}
		}()
		return next(ctx, method, req)
	}
}

func (s *server) filterExecuteTool(next mcpsdk.MethodHandler) mcpsdk.MethodHandler {
	return func(ctx context.Context, method string, req mcpsdk.Request) (mcpsdk.Result, error) {
		res, err := next(ctx, method, req)
		if err != nil || method != "tools/list" {
			return res, err
		}
		listRes, ok := res.(*mcpsdk.ListToolsResult)
		if !ok || s.hasWritableConnection(ctx) {
			return res, err
		}
		filtered := *listRes
		filtered.Tools = make([]*mcpsdk.Tool, 0, len(listRes.Tools))
		for _, t := range listRes.Tools {
			if t.Name != "execute" {
				filtered.Tools = append(filtered.Tools, t)
			}
		}
		return &filtered, nil
	}
}

func (s *server) hasWritableConnection(ctx context.Context) bool {
	all, err := s.backend.List(ctx)
	if err != nil {
		s.log.Error("mcp: list connections", "err", err)
		return false
	}
	for _, rec := range all {
		if !rec.Production && rec.McpAccess == connections.McpAccessReadWrite && s.served(rec) {
			return true
		}
	}
	return false
}

type call struct {
	s         *server
	tool      string
	client    string
	started   time.Time
	connID    string
	class     string
	statement string
	rows      uint64
}

func (s *server) begin(tool string, req *mcpsdk.CallToolRequest) *call {
	return &call{s: s, tool: tool, client: clientName(req), started: s.now()}
}

// clientName reads per-request _meta first: clients on protocol 2026-07-28 send no initialize.
func clientName(req *mcpsdk.CallToolRequest) string {
	if info, ok := req.Params.Meta[mcpsdk.MetaKeyClientInfo]; ok {
		switch v := info.(type) {
		case map[string]any:
			if name, _ := v["name"].(string); name != "" {
				return name
			}
		case *mcpsdk.Implementation:
			if v != nil && v.Name != "" {
				return v.Name
			}
		case mcpsdk.Implementation:
			if v.Name != "" {
				return v.Name
			}
		}
	}
	if req.Session != nil {
		if p := req.Session.InitializeParams(); p != nil && p.ClientInfo != nil {
			return p.ClientInfo.Name
		}
	}
	return "unknown"
}

func reply[Out any](c *call, out Out, terr *toolError) (*mcpsdk.CallToolResult, Out, error) {
	c.done(terr)
	if terr != nil {
		var zero Out
		return terr.result(), zero, nil
	}
	return nil, out, nil
}
