package clickhouse

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.Explainer = (*Conn)(nil)

// ExplainOptions implements engine.Explainer. ClickHouse cannot roll back a
// write, and EXPLAIN ANALYZE does not exist, so only the estimate is offered.
func (c *Conn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate}}
}

// Explain implements engine.Explainer with EXPLAIN json = 1, indexes = 1,
// which plans the query and evaluates indexes without reading data.
func (c *Conn) Explain(ctx context.Context, req engine.ExplainRequest) (plan engine.Plan, err error) {
	defer func() {
		if r := recover(); r != nil {
			slog.Error("clickhouse: explain panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("clickhouse: explain panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: ID, Op: "explain", Msg: "internal error while reading the plan"}
		}
	}()
	if req.SQL == nil {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, ID, "explain", "only SQL statements can be explained")
	}
	if req.Mode == engine.ExplainAnalyze {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, ID, "explain", "ClickHouse cannot report actual figures; use the estimated plan")
	}
	db, err := c.live("explain")
	if err != nil {
		return engine.Plan{}, err
	}
	conn, err := db.Conn(ctx)
	if err != nil {
		return engine.Plan{}, c.explainError(ctx, err)
	}
	defer func() { _ = conn.Close() }()

	raw, err := c.explainText(ctx, conn, "EXPLAIN json = 1, indexes = 1 "+req.SQL.Text)
	if err != nil {
		return engine.Plan{}, err
	}
	if plan, err = parsePlanJSON(raw); err != nil {
		return engine.Plan{}, &engine.Error{Kind: engine.KindServer, Engine: ID, Op: "explain", Msg: "the plan could not be read: " + err.Error(), Err: err}
	}
	if reads, err := tableReads(ctx, conn, req.SQL.Text); err == nil {
		applyTableRows(&plan.Root, reads)
	}
	return plan, nil
}

func (c *Conn) explainText(ctx context.Context, conn *sql.Conn, query string) (string, error) {
	rows, err := conn.QueryContext(ctx, query)
	if err != nil {
		return "", c.explainError(ctx, err)
	}
	defer func() { _ = rows.Close() }()
	var lines []string
	for rows.Next() {
		var line string
		if err := rows.Scan(&line); err != nil {
			return "", c.explainError(ctx, err)
		}
		lines = append(lines, line)
	}
	if err := rows.Err(); err != nil {
		return "", c.explainError(ctx, err)
	}
	return strings.Join(lines, "\n"), nil
}

// tableReads is best effort: a plan without row counts is still a plan.
func tableReads(ctx context.Context, conn *sql.Conn, stmt string) ([]tableRead, error) {
	rows, err := conn.QueryContext(ctx, "EXPLAIN ESTIMATE "+stmt)
	if err != nil {
		return nil, fmt.Errorf("clickhouse: explain estimate: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var out []tableRead
	for rows.Next() {
		var r tableRead
		var parts, rowCount, marks uint64
		if err := rows.Scan(&r.database, &r.table, &parts, &rowCount, &marks); err != nil {
			return nil, fmt.Errorf("clickhouse: explain estimate: %w", err)
		}
		r.rows = float64(rowCount)
		out = append(out, r)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("clickhouse: explain estimate: %w", err)
	}
	return out, nil
}

func (c *Conn) explainError(ctx context.Context, err error) error {
	e := c.execError(ctx, err)
	var typed *engine.Error
	if errors.As(e, &typed) {
		typed.Op = "explain"
	}
	return e
}
