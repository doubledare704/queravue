package sqlite

import (
	"context"
	"fmt"
	"log/slog"
	"regexp"
	"runtime/debug"
	"strings"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var _ engine.Explainer = (*Conn)(nil)

// ExplainOptions implements engine.Explainer. SQLite reports plans only.
func (c *Conn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate}}
}

// Explain implements engine.Explainer with EXPLAIN QUERY PLAN, which does not run the statement.
func (c *Conn) Explain(ctx context.Context, req engine.ExplainRequest) (plan engine.Plan, err error) {
	defer func() {
		if r := recover(); r != nil {
			slog.Error("sqlite: explain panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("sqlite: explain panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: ID, Op: "explain", Msg: "internal error while reading the plan"}
		}
	}()
	if req.SQL == nil {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, ID, "explain", "only SQL statements can be explained")
	}
	if req.Mode == engine.ExplainAnalyze {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, ID, "explain", "SQLite cannot report actual figures; use the estimated plan")
	}
	if explain.FirstWord(sqlsplit.SQLite, req.SQL.Text) == "PRAGMA" {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, ID, "explain", "PRAGMA statements take effect when prepared, so they cannot be explained")
	}
	db, err := c.live("explain")
	if err != nil {
		return engine.Plan{}, err
	}
	rows, err := db.QueryContext(ctx, "EXPLAIN QUERY PLAN "+req.SQL.Text)
	if err != nil {
		return engine.Plan{}, execError(ctx, err)
	}
	defer func() { _ = rows.Close() }()
	var steps []queryPlanStep
	for rows.Next() {
		var s queryPlanStep
		var unused int
		if err := rows.Scan(&s.id, &s.parent, &unused, &s.detail); err != nil {
			return engine.Plan{}, execError(ctx, err)
		}
		steps = append(steps, s)
	}
	if err := rows.Err(); err != nil {
		return engine.Plan{}, execError(ctx, err)
	}
	return queryPlan(steps), nil
}

type queryPlanStep struct {
	id, parent int
	detail     string
}

var (
	searchRe   = regexp.MustCompile(`^(SCAN|SEARCH)(?: TABLE)? (\S+)(?: AS \S+)?(?: USING (COVERING INDEX|INDEX|INTEGER PRIMARY KEY|PRIMARY KEY|AUTOMATIC COVERING INDEX|AUTOMATIC INDEX)(?: (\S+))?)?`)
	tempBTree  = regexp.MustCompile(`^USE TEMP B-TREE FOR (.*)$`)
	rootDetail = "QUERY PLAN"
)

func queryPlan(steps []queryPlanStep) engine.Plan {
	var raw strings.Builder
	byParent := map[int][]queryPlanStep{}
	for _, s := range steps {
		byParent[s.parent] = append(byParent[s.parent], s)
		fmt.Fprintf(&raw, "%d|%d|%s\n", s.id, s.parent, s.detail)
	}
	var build func(s queryPlanStep) engine.PlanNode
	build = func(s queryPlanStep) engine.PlanNode {
		n := planStepNode(s.detail)
		for _, child := range byParent[s.id] {
			n.Children = append(n.Children, build(child))
		}
		return n
	}
	root := engine.PlanNode{Operation: engine.PlanOther, Label: rootDetail}
	for _, top := range byParent[0] {
		root.Children = append(root.Children, build(top))
	}
	plan := engine.Plan{Root: root, Mode: engine.ExplainEstimate, Raw: raw.String(), RawFormat: engine.PlanRawText}
	explain.AssignIDs(&plan)
	return plan
}

func planStepNode(detail string) engine.PlanNode {
	n := engine.PlanNode{Operation: engine.PlanOther, Label: detail, Details: []engine.StatEntry{{Key: "detail", Label: "Detail", Value: detail}}}
	if m := searchRe.FindStringSubmatch(detail); m != nil && m[2] != "CONSTANT" {
		n.Label, n.Object = m[1], m[2]
		covering := strings.Contains(m[3], "COVERING")
		switch {
		case m[3] == "":
			n.Operation = engine.PlanScan
		case covering:
			n.Operation = engine.PlanIndexOnlyScan
		default:
			n.Operation = engine.PlanIndexScan
		}
		if m[3] != "" {
			n.Index = m[4]
			if n.Index == "" || strings.HasPrefix(n.Index, "(") {
				n.Index = m[3]
			}
		}
		return n
	}
	if m := tempBTree.FindStringSubmatch(detail); m != nil {
		n.Operation = engine.PlanSort
		if strings.Contains(m[1], "DISTINCT") || strings.Contains(m[1], "GROUP BY") {
			n.Operation = engine.PlanAggregate
		}
		return n
	}
	switch {
	case strings.HasPrefix(detail, "MATERIALIZE"), strings.HasPrefix(detail, "CO-ROUTINE"):
		n.Operation = engine.PlanMaterialize
	case strings.HasPrefix(detail, "COMPOUND QUERY"), strings.HasPrefix(detail, "MERGE ("):
		n.Operation = engine.PlanUnion
	}
	return n
}
