//go:build duckdb

package duckdb

import (
	"context"
	"database/sql"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var _ engine.Explainer = (*Conn)(nil)

const (
	rolledBackWarning = "The statement ran inside a transaction that was rolled back, so its changes were not kept."
	rollbackTimeout   = 10 * time.Second
)

// ExplainOptions implements engine.Explainer.
func (c *Conn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}, AnalyzeWrites: true}
}

// Explain implements engine.Explainer on the work connection, so it sees the
// session's settings. ANALYZE always runs inside a transaction that is rolled back.
func (c *Conn) Explain(ctx context.Context, req engine.ExplainRequest) (plan engine.Plan, err error) {
	defer func() {
		if r := recover(); r != nil {
			slog.Error("duckdb: explain panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("duckdb: explain panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: ID, Op: "explain", Msg: "internal error while reading the plan"}
		}
	}()
	if req.SQL == nil {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, ID, "explain", "only SQL statements can be explained")
	}
	work, _, err := c.pools("explain")
	if err != nil {
		return engine.Plan{}, err
	}
	conn, err := work.Conn(ctx)
	if err != nil {
		return engine.Plan{}, explainError(ctx, err)
	}
	defer func() { _ = conn.Close() }()

	stmt := req.SQL.Text
	if req.Mode != engine.ExplainAnalyze {
		raw, err := explainText(ctx, conn, "EXPLAIN (FORMAT JSON) "+stmt)
		if err != nil {
			return engine.Plan{}, err
		}
		return readPlan(raw, parseEstimateJSON)
	}
	raw, err := analyzeInRolledBackTransaction(ctx, conn, stmt)
	if err != nil {
		return engine.Plan{}, err
	}
	if plan, err = readPlan(raw, parseAnalyzeJSON); err != nil {
		return engine.Plan{}, err
	}
	if explain.ClassifySQL(sqlsplit.DuckDB, stmt) != explain.ClassRead {
		plan.Warnings = append(plan.Warnings, rolledBackWarning)
	}
	return plan, nil
}

func analyzeInRolledBackTransaction(ctx context.Context, conn *sql.Conn, stmt string) (string, error) {
	open, err := transactionOpen(ctx, conn)
	if err != nil {
		return "", err
	}
	if open {
		return "", engine.Errorf(engine.KindUnsupported, ID, "explain", "a transaction is open on this connection; commit or roll it back before analysing")
	}
	if _, err := conn.ExecContext(ctx, "BEGIN TRANSACTION"); err != nil {
		return "", explainError(ctx, err)
	}
	defer func() {
		rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), rollbackTimeout)
		defer cancel()
		_, _ = conn.ExecContext(rctx, "ROLLBACK")
	}()
	return explainText(ctx, conn, "EXPLAIN ANALYZE (FORMAT JSON) "+stmt)
}

// transactionOpen asks without a failing BEGIN, because a failed statement
// aborts the user's open transaction. In autocommit each statement gets a new
// transaction id.
func transactionOpen(ctx context.Context, conn *sql.Conn) (bool, error) {
	var first, second int64
	if err := conn.QueryRowContext(ctx, "SELECT current_transaction_id()").Scan(&first); err != nil {
		return false, explainError(ctx, err)
	}
	if err := conn.QueryRowContext(ctx, "SELECT current_transaction_id()").Scan(&second); err != nil {
		return false, explainError(ctx, err)
	}
	return first == second, nil
}

// explainText reads the plan column; DuckDB returns (explain_key, explain_value) rows.
func explainText(ctx context.Context, conn *sql.Conn, query string) (string, error) {
	rows, err := conn.QueryContext(ctx, query)
	if err != nil {
		return "", explainError(ctx, err)
	}
	defer func() { _ = rows.Close() }()
	var parts []string
	for rows.Next() {
		var key, value sql.NullString
		if err := rows.Scan(&key, &value); err != nil {
			return "", explainError(ctx, err)
		}
		parts = append(parts, value.String)
	}
	if err := rows.Err(); err != nil {
		return "", explainError(ctx, err)
	}
	return strings.Join(parts, "\n"), nil
}

func readPlan(raw string, parse func(string) (engine.Plan, error)) (engine.Plan, error) {
	plan, err := parse(raw)
	if err != nil {
		return engine.Plan{}, &engine.Error{Kind: engine.KindServer, Engine: ID, Op: "explain", Msg: "the plan could not be read: " + err.Error(), Err: err}
	}
	return plan, nil
}

func explainError(ctx context.Context, err error) error {
	if ctx.Err() != nil {
		return &engine.Error{Kind: engine.KindCanceled, Engine: ID, Op: "explain", Msg: "statement cancelled", Err: err}
	}
	return classify("explain", err)
}
