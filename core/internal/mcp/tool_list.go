package mcp

import (
	"context"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type listConnectionsIn struct{}

type connectionInfo struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Engine string `json:"engine"`
	Kind   string `json:"kind" jsonschema:"sql or document"`
	Access string `json:"access" jsonschema:"read, or read_write when changes need a person's approval"`
}

type listConnectionsOut struct {
	Connections []connectionInfo `json:"connections"`
}

func (s *server) listConnections(ctx context.Context, req *mcpsdk.CallToolRequest, _ listConnectionsIn) (*mcpsdk.CallToolResult, listConnectionsOut, error) {
	c := s.begin("list_connections", req)
	out := listConnectionsOut{Connections: []connectionInfo{}}
	all, err := s.backend.List(ctx)
	if err != nil {
		s.log.Error("mcp: list connections", "err", err)
		return reply(c, out, refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_UNSPECIFIED, "could not read the connections", ""))
	}
	for _, rec := range all {
		if rec.Production || rec.McpAccess == connections.McpAccessOff || !s.served(rec) {
			continue
		}
		info := connectionInfo{ID: rec.ID, Name: rec.Name, Engine: rec.EngineID, Kind: "sql", Access: "read"}
		if desc, _ := s.backend.Descriptor(rec.EngineID); !desc.HasCapability(engine.CapExecute) {
			info.Kind = "document"
		}
		if rec.McpAccess == connections.McpAccessReadWrite {
			info.Access = "read_write"
		}
		out.Connections = append(out.Connections, info)
	}
	c.rows = uint64(len(out.Connections))
	return reply(c, out, nil)
}
