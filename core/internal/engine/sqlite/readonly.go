package sqlite

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
)

var _ engine.ReadOnlyExecutor = (*Conn)(nil)

// ExecuteReadOnly implements engine.ReadOnlyExecutor with PRAGMA query_only.
// The pool holds one connection, so the pragma covers the statement.
func (c *Conn) ExecuteReadOnly(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	return sqlutil.ExecuteBetween(ctx, c, []string{"PRAGMA query_only = ON"}, "PRAGMA query_only = OFF", stmt, sink)
}
