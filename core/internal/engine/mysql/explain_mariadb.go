package mysql

import (
	"context"
	"database/sql"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

func (c *Conn) mariaPlan(ctx context.Context, conn *sql.Conn, stmt string, analyze bool) (engine.Plan, error) {
	prefix := "EXPLAIN FORMAT=JSON "
	if analyze {
		prefix = "ANALYZE FORMAT=JSON "
	}
	raw, err := c.queryText(ctx, conn, prefix+stmt)
	if err != nil {
		return engine.Plan{}, err
	}
	plan, err := parseLegacyJSON(raw)
	if err != nil {
		return engine.Plan{}, c.readError(err.Error(), err)
	}
	return c.withCurrentDatabase(ctx, conn, plan), nil
}

// withCurrentDatabase names the schema of every table the plan reads, because
// these servers print bare table names.
func (c *Conn) withCurrentDatabase(ctx context.Context, conn *sql.Conn, plan engine.Plan) engine.Plan {
	var current sql.NullString
	if err := conn.QueryRowContext(ctx, "SELECT DATABASE()").Scan(&current); err != nil || current.String == "" {
		return plan
	}
	explain.Walk(&plan.Root, func(n *engine.PlanNode) {
		if n.Object == "" {
			return
		}
		if _, has := explain.DetailValue(*n, explain.DetailSchema); !has {
			n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSchema, Label: "Schema", Value: current.String})
		}
	})
	return plan
}
