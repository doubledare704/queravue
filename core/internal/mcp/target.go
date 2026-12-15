package mcp

import (
	"context"
	"errors"
	"strings"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/readonly"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

type target struct {
	rec     connections.Connection
	conn    engine.Conn
	dialect sqldialect.Dialect
	// writes is true for READ_WRITE, where the read-only context is not demanded.
	writes bool
	close  func()
}

func (s *server) served(rec connections.Connection) bool {
	desc, ok := s.backend.Descriptor(rec.EngineID)
	return ok && (desc.HasCapability(engine.CapExecute) || desc.HasCapability(engine.CapShell))
}

func (s *server) resolve(ctx context.Context, ref string) (connections.Connection, *toolError) {
	all, err := s.backend.List(ctx)
	if err != nil {
		s.log.Error("mcp: list connections", "err", err)
		return connections.Connection{}, refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_UNSPECIFIED, "could not read the connections", "")
	}
	var byName []connections.Connection
	for _, rec := range all {
		if rec.ID == ref {
			return s.checkAccess(ctx, rec)
		}
		if strings.EqualFold(rec.Name, ref) {
			byName = append(byName, rec)
		}
	}
	if len(byName) != 1 {
		return connections.Connection{}, refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_CONNECTION_NOT_FOUND,
			"no such connection", "Use an id from list_connections.")
	}
	return s.checkAccess(ctx, byName[0])
}

// checkAccess refuses off and production connections before anything connects.
func (s *server) checkAccess(ctx context.Context, rec connections.Connection) (connections.Connection, *toolError) {
	_, err := readonly.McpPolicy(ctx, rec, nil)
	if errors.Is(err, readonly.ErrProductionRefused) || errors.Is(err, readonly.ErrMcpOff) {
		return rec, accessError(err)
	}
	if !s.served(rec) {
		return rec, invalid("this engine is not served over MCP")
	}
	return rec, nil
}

// open connects to ref. With needExecutor the connection must also hold a
// read-only guarantee, which SQL engines prove through the policy; document
// engines read only through find and aggregate, which the tools restrict.
func (s *server) open(ctx context.Context, c *call, ref string, needExecutor bool) (*target, *toolError) {
	rec, terr := s.resolve(ctx, ref)
	c.connID = rec.ID
	if terr != nil {
		return nil, terr
	}
	conn, closeConn, err := s.backend.Open(ctx, rec.ID)
	if err != nil {
		// Engine errors can name hosts and users, which never reach a client.
		s.log.Warn("mcp: open connection", "connection_id", rec.ID, "err_kind", engine.KindOf(err).String())
		return nil, refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_QUERY_FAILED, "could not connect", "Check the connection in Queravue.")
	}
	t := &target{rec: rec, conn: conn, close: closeConn}
	t.dialect, _ = sqldialect.Of(conn)
	if needExecutor && t.dialect != nil {
		decision, err := readonly.McpPolicy(ctx, rec, conn)
		if err != nil {
			closeConn()
			return nil, accessError(err)
		}
		t.writes = decision.Writes
	}
	return t, nil
}
