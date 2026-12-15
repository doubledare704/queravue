package readonly

import (
	"context"
	"errors"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
)

// Refusals of an MCP call (ADR 0042).
var (
	ErrMcpOff            = errors.New("readonly: MCP access is off for this connection")
	ErrProductionRefused = errors.New("readonly: production connections are never served over MCP")
)

// McpDecision is what an MCP call on a connection may do.
type McpDecision struct {
	// Execute runs reads; it is read-only for READ.
	Execute ExecuteFunc
	// Writes is true for READ_WRITE, where each write still needs approval.
	Writes bool
}

// McpPolicy resolves the effective access from the live connection record, so
// production wins over whatever mcp_access is stored.
func McpPolicy(ctx context.Context, conn connections.Connection, c engine.Conn) (McpDecision, error) {
	switch {
	case conn.Production:
		return McpDecision{}, ErrProductionRefused
	case conn.McpAccess == connections.McpAccessRead:
		// production=true demands an enforced read-only context or a verified read-only account.
		ex, err := ExecutorFor(ctx, c, conn.EngineID, true)
		return McpDecision{Execute: ex}, err
	case conn.McpAccess == connections.McpAccessReadWrite:
		ex, err := ExecutorFor(ctx, c, conn.EngineID, false)
		return McpDecision{Execute: ex, Writes: true}, err
	}
	return McpDecision{}, ErrMcpOff
}
