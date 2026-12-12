package mysql

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
)

var _ engine.ReadOnlyExecutor = (*Conn)(nil)

// ExecuteReadOnly implements engine.ReadOnlyExecutor with START TRANSACTION
// READ ONLY. START TRANSACTION would commit a transaction the session has
// open, so a session with one is refused (ADR 0038 §6).
func (c *Conn) ExecuteReadOnly(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	const op = "execute read-only"
	conn, err := c.live(op)
	if err != nil {
		return engine.Summary{}, err
	}
	open, err := c.transactionOpen(ctx, conn)
	if err != nil {
		return engine.Summary{}, err
	}
	if open {
		return engine.Summary{}, engine.Errorf(engine.KindUnsupported, c.id, op, "a transaction is open on this session")
	}
	return sqlutil.ExecuteBetween(ctx, c, []string{"START TRANSACTION READ ONLY"}, "ROLLBACK", stmt, sink)
}
