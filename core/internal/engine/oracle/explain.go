package oracle

import (
	"context"
	"crypto/rand"
	"database/sql"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.Explainer = (*Conn)(nil)

const planCleanupTimeout = 10 * time.Second

const planRowsQuery = `SELECT id, parent_id, operation, options, object_owner, object_name, object_type, object_alias,
	cost, cardinality, bytes, cpu_cost, io_cost, time, access_predicates, filter_predicates,
	partition_start, partition_stop, distribution, qblock_name
	FROM plan_table WHERE statement_id = :1 AND plan_id = (SELECT MAX(plan_id) FROM plan_table WHERE statement_id = :2)
	ORDER BY id`

// ExplainOptions implements engine.Explainer. EXPLAIN PLAN only estimates.
func (c *Conn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate}}
}

// Explain implements engine.Explainer with EXPLAIN PLAN, which parses and
// plans the statement without running it. The rows it writes to PLAN_TABLE
// are deleted afterwards, inside the session's transaction when one is open.
func (c *Conn) Explain(ctx context.Context, req engine.ExplainRequest) (plan engine.Plan, err error) {
	defer func() {
		if r := recover(); r != nil {
			slog.Error("oracle: explain panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("oracle: explain panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: ID, Op: "explain", Msg: "internal error while reading the plan"}
		}
	}()
	if req.SQL == nil {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, ID, "explain", "only SQL statements can be explained")
	}
	if req.Mode == engine.ExplainAnalyze {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, ID, "explain", "Oracle analysis needs plan statistics this connection does not collect; use the estimated plan")
	}
	conn, err := c.live("explain")
	if err != nil {
		return engine.Plan{}, err
	}
	runner := c.runner(conn)
	id, err := newStatementID()
	if err != nil {
		return engine.Plan{}, &engine.Error{Kind: engine.KindUnknown, Engine: ID, Op: "explain", Msg: err.Error(), Err: err}
	}
	defer func() {
		cctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), planCleanupTimeout)
		defer cancel()
		_, _ = runner.ExecContext(cctx, "DELETE FROM plan_table WHERE statement_id = :1", id)
	}()
	if _, err := runner.ExecContext(ctx, "EXPLAIN PLAN SET STATEMENT_ID = '"+id+"' FOR "+withoutTerminator(req.SQL.Text)); err != nil {
		return engine.Plan{}, c.explainError(ctx, err)
	}
	rows, err := readPlanRows(ctx, runner, id)
	if err != nil {
		return engine.Plan{}, c.explainError(ctx, err)
	}
	plan, ok := planFromRows(rows, displayPlan(ctx, runner, id))
	if !ok {
		return engine.Plan{}, &engine.Error{Kind: engine.KindServer, Engine: ID, Op: "explain", Msg: "the plan could not be read: PLAN_TABLE has no rows for the statement"}
	}
	return plan, nil
}

// newStatementID is a literal in EXPLAIN PLAN, so it holds only hex digits.
func newStatementID() (string, error) {
	b := make([]byte, 12)
	if _, err := rand.Read(b); err != nil {
		return "", fmt.Errorf("oracle: statement id: %w", err)
	}
	return "QV" + hex.EncodeToString(b), nil
}

func readPlanRows(ctx context.Context, runner queryRunner, id string) ([]planRow, error) {
	rows, err := runner.QueryContext(ctx, planRowsQuery, id, id)
	if err != nil {
		return nil, fmt.Errorf("oracle: read plan_table: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var out []planRow
	for rows.Next() {
		var r planRow
		var parent sql.NullInt64
		var text [12]sql.NullString
		var nums [6]sql.NullFloat64
		if err := rows.Scan(&r.ID, &parent, &text[0], &text[1], &text[2], &text[3], &text[4], &text[5],
			&nums[0], &nums[1], &nums[2], &nums[3], &nums[4], &nums[5], &text[6], &text[7],
			&text[8], &text[9], &text[10], &text[11]); err != nil {
			return nil, fmt.Errorf("oracle: read plan_table: %w", err)
		}
		if parent.Valid {
			p := int(parent.Int64)
			r.ParentID = &p
		}
		r.Operation, r.Options, r.ObjectOwner, r.ObjectName, r.ObjectType, r.ObjectAlias = text[0].String, text[1].String, text[2].String, text[3].String, text[4].String, text[5].String
		r.Cost, r.Cardinality, r.Bytes, r.CPUCost, r.IOCost, r.Time = nullable(nums[0]), nullable(nums[1]), nullable(nums[2]), nullable(nums[3]), nullable(nums[4]), nullable(nums[5])
		r.AccessPredicates, r.FilterPredicates = text[6].String, text[7].String
		r.PartitionStart, r.PartitionStop, r.Distribution, r.QueryBlock = text[8].String, text[9].String, text[10].String, text[11].String
		out = append(out, r)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("oracle: read plan_table: %w", err)
	}
	return out, nil
}

func nullable(v sql.NullFloat64) *float64 {
	if !v.Valid {
		return nil
	}
	return &v.Float64
}

// displayPlan is best effort: the tree comes from PLAN_TABLE, the text only
// fills the Raw tab.
func displayPlan(ctx context.Context, runner queryRunner, id string) string {
	rows, err := runner.QueryContext(ctx, "SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', :1, 'ALL'))", id)
	if err != nil {
		return ""
	}
	defer func() { _ = rows.Close() }()
	var lines []string
	for rows.Next() {
		var line sql.NullString
		if rows.Scan(&line) != nil {
			return ""
		}
		lines = append(lines, line.String)
	}
	return strings.Join(lines, "\n")
}

func (c *Conn) explainError(ctx context.Context, err error) error {
	e := c.execError(ctx, err)
	var typed *engine.Error
	if errors.As(e, &typed) {
		typed.Op = "explain"
	}
	return e
}
