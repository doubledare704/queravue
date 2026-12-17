package postgres

import (
	"context"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var _ engine.Explainer = (*Conn)(nil)

const rolledBackWarning = "The statement ran inside a transaction that was rolled back, so its changes were not kept."

// ExplainOptions implements engine.Explainer.
func (c *Conn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}, AnalyzeWrites: true}
}

// Explain implements engine.Explainer. ANALYZE always runs inside a
// transaction that is rolled back.
func (c *Conn) Explain(ctx context.Context, req engine.ExplainRequest) (plan engine.Plan, err error) {
	defer func() {
		if r := recover(); r != nil {
			slog.Error("postgres: explain panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("postgres: explain panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: c.id, Op: "explain", Msg: "internal error while reading the plan"}
		}
	}()
	if req.SQL == nil {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, c.id, "explain", "only SQL statements can be explained")
	}
	conn, err := c.live("explain")
	if err != nil {
		return engine.Plan{}, err
	}
	if db := req.SQL.Database; db != "" && db != conn.Config().Database {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, c.id, "explain", "explain runs in the session's database %q", conn.Config().Database)
	}
	stmt := req.SQL.Text
	analyze := req.Mode == engine.ExplainAnalyze

	lines, err := c.explainLines(ctx, conn, stmt, analyze)
	if err != nil {
		return engine.Plan{}, err
	}
	if c.variant == VariantCockroach {
		plan = parseCockroachPlan(lines)
		c.resolveSchemas(ctx, conn, &plan)
	} else if plan, err = parsePlanJSON(strings.Join(lines, "\n")); err != nil {
		return engine.Plan{}, &engine.Error{Kind: engine.KindServer, Engine: c.id, Op: "explain", Msg: "the plan could not be read: " + err.Error(), Err: err}
	}
	plan.Mode = req.Mode
	if analyze && explain.ClassifySQL(sqlsplit.Postgres, stmt) != explain.ClassRead {
		plan.Warnings = append(plan.Warnings, rolledBackWarning)
	}
	return plan, nil
}

func (c *Conn) explainLines(ctx context.Context, conn *pgx.Conn, stmt string, analyze bool) ([]string, error) {
	if !analyze {
		return c.queryLines(ctx, conn, c.explainPrefix(false)+stmt)
	}
	if conn.PgConn().TxStatus() != txStatusIdle {
		return nil, engine.Errorf(engine.KindUnsupported, c.id, "explain", "a transaction is open on this connection; commit or roll it back before analysing")
	}
	tx, err := conn.Begin(ctx)
	if err != nil {
		return nil, c.execError(ctx, err)
	}
	defer func() {
		rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), rollbackTimeout)
		defer cancel()
		_ = tx.Rollback(rctx)
	}()
	return c.queryLines(ctx, tx, c.explainPrefix(true)+stmt)
}

func (c *Conn) explainPrefix(analyze bool) string {
	switch {
	case c.variant == VariantCockroach && analyze:
		return "EXPLAIN ANALYZE "
	case c.variant == VariantCockroach:
		return "EXPLAIN (VERBOSE) "
	case analyze:
		return "EXPLAIN (ANALYZE, VERBOSE, BUFFERS, FORMAT JSON) "
	default:
		return "EXPLAIN (FORMAT JSON, VERBOSE) "
	}
}

type querier interface {
	Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error)
}

func (c *Conn) queryLines(ctx context.Context, q querier, sql string) ([]string, error) {
	rows, err := q.Query(ctx, sql)
	if err != nil {
		return nil, c.execError(ctx, err)
	}
	defer rows.Close()
	var lines []string
	for rows.Next() {
		raw := rows.RawValues()
		if len(raw) > 0 {
			lines = append(lines, string(raw[0]))
		}
	}
	if err := rows.Err(); err != nil {
		return nil, c.execError(ctx, err)
	}
	return lines, nil
}

// resolveSchemas names the schema of each table the plan reads, because
// CockroachDB prints bare table names. Only a name held by exactly one user
// schema is resolved; for any other the plan cannot say which table was read,
// so the node is marked and findings skip its metadata lookups.
func (c *Conn) resolveSchemas(ctx context.Context, conn *pgx.Conn, plan *engine.Plan) {
	resolved := map[string]string{}
	explain.Walk(&plan.Root, func(n *engine.PlanNode) {
		if n.Object == "" || hasDetail(*n, explain.DetailSchema) {
			return
		}
		schema, seen := resolved[n.Object]
		if !seen {
			schema = c.onlySchemaWith(ctx, conn, n.Object)
			resolved[n.Object] = schema
		}
		if schema == "" {
			n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSchemaUnknown, Label: "Schema unknown", Value: "true"})
			return
		}
		n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSchema, Label: "Schema", Value: schema})
	})
}

func (c *Conn) onlySchemaWith(ctx context.Context, conn *pgx.Conn, table string) string {
	rows, err := conn.Query(ctx, `SELECT n.nspname FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace WHERE c.relname = $1 AND n.nspname NOT IN ('pg_catalog', 'information_schema', 'crdb_internal', 'pg_extension')`, table)
	if err != nil {
		return ""
	}
	defer rows.Close()
	var have []string
	for rows.Next() {
		var schema string
		if rows.Scan(&schema) != nil {
			return ""
		}
		have = append(have, schema)
	}
	if rows.Err() != nil || len(have) != 1 {
		return ""
	}
	return have[0]
}

func hasDetail(n engine.PlanNode, key string) bool {
	_, ok := explain.DetailValue(n, key)
	return ok
}
