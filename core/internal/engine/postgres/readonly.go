package postgres

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
)

var _ engine.ReadOnlyExecutor = (*Conn)(nil)

// ExecuteReadOnly implements engine.ReadOnlyExecutor with BEGIN READ ONLY.
func (c *Conn) ExecuteReadOnly(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	conn, err := c.live("execute read-only")
	if err != nil {
		return engine.Summary{}, err
	}
	// The closing ROLLBACK would end a transaction the user opened.
	if conn.PgConn().TxStatus() != txStatusIdle {
		return engine.Summary{}, engine.Errorf(engine.KindUnsupported, c.id, "execute read-only", "a transaction is open on this session")
	}
	enter := []string{"BEGIN READ ONLY"}
	if c.variant == VariantCockroach {
		// CockroachDB otherwise commits the transaction and runs DDL outside it.
		enter = append(enter, "SET LOCAL autocommit_before_ddl = false")
	}
	return sqlutil.ExecuteBetween(ctx, c, enter, "ROLLBACK", stmt, sink)
}
