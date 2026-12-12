package sqlite

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
)

var _ engine.ReadOnlyExecutor = (*Conn)(nil)

// ExecuteReadOnly implements engine.ReadOnlyExecutor with PRAGMA query_only.
// The pool holds one connection, so the pragma covers the statement; a
// session that already set it keeps it.
func (c *Conn) ExecuteReadOnly(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	db, err := c.live("execute read-only")
	if err != nil {
		return engine.Summary{}, err
	}
	var queryOnly bool
	if err := db.QueryRowContext(ctx, "PRAGMA query_only").Scan(&queryOnly); err != nil {
		return engine.Summary{}, execError(ctx, err)
	}
	if queryOnly {
		return c.Execute(ctx, stmt, sink)
	}
	return sqlutil.ExecuteBetween(ctx, c, []string{"PRAGMA query_only = ON"}, "PRAGMA query_only = OFF", stmt, sink)
}
