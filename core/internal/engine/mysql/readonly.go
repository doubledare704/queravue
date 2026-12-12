package mysql

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
)

var _ engine.ReadOnlyExecutor = (*Conn)(nil)

// ExecuteReadOnly implements engine.ReadOnlyExecutor with START TRANSACTION
// READ ONLY. The server does not report an open transaction to the driver, so
// callers use a session of their own (ADR 0038 §6): START TRANSACTION commits
// one that is open.
func (c *Conn) ExecuteReadOnly(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	return sqlutil.ExecuteBetween(ctx, c, []string{"START TRANSACTION READ ONLY"}, "ROLLBACK", stmt, sink)
}
