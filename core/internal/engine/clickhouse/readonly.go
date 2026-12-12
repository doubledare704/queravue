package clickhouse

import (
	"context"

	chdriver "github.com/ClickHouse/clickhouse-go/v2"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.ReadOnlyExecutor = (*Conn)(nil)

// ExecuteReadOnly implements engine.ReadOnlyExecutor with the query setting
// readonly = 1, which also forbids changing settings from the statement.
func (c *Conn) ExecuteReadOnly(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	return c.Execute(chdriver.Context(ctx, chdriver.WithSettings(chdriver.Settings{"readonly": 1})), stmt, sink)
}
