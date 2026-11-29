package mysql

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

var mysqlConsumedKeys = map[string]bool{
	"operation": true, "inputs": true, "query": true, "table_name": true, "schema_name": true, "index_name": true,
	"estimated_rows": true, "estimated_total_cost": true, "actual_rows": true, "actual_loops": true,
	"actual_last_row_ms": true, "actual_first_row_ms": true, "access_type": true, "covering": true,
	"condition": true, "alias": true,
}

func (c *Conn) mysqlPlan(ctx context.Context, conn *sql.Conn, stmt string, analyze bool) (engine.Plan, error) {
	prefix := "EXPLAIN FORMAT=JSON "
	if analyze {
		prefix = "EXPLAIN ANALYZE FORMAT=JSON "
	}
	raw, err := c.withJSONFormatVersion2(ctx, conn, func() (string, error) { return c.queryText(ctx, conn, prefix+stmt) })
	switch {
	case errors.Is(err, errJSONVersion2Unavailable):
		return c.mysqlTreePlan(ctx, conn, stmt, analyze)
	case err != nil:
		return engine.Plan{}, err
	}
	plan, err := parseMySQLJSON(raw)
	if err != nil {
		return engine.Plan{}, c.readError(err.Error(), err)
	}
	if plan.Root.Label == notExecutableMarker {
		legacy, err := c.queryText(ctx, conn, "EXPLAIN FORMAT=JSON "+stmt)
		if err != nil {
			return engine.Plan{}, err
		}
		if plan, err = parseLegacyJSON(legacy); err != nil {
			return engine.Plan{}, c.readError(err.Error(), err)
		}
		if analyze {
			plan.Root.Label = notExecutableMarker
		}
	}
	return plan, nil
}

var errJSONVersion2Unavailable = errors.New("explain_json_format_version 2 is not available")

// withJSONFormatVersion2 runs fn with the version 2 JSON format, which has
// the same shape for EXPLAIN and EXPLAIN ANALYZE, and puts the session
// variable back afterwards.
func (c *Conn) withJSONFormatVersion2(ctx context.Context, conn *sql.Conn, fn func() (string, error)) (string, error) {
	var previous string
	if err := conn.QueryRowContext(ctx, "SELECT @@SESSION.explain_json_format_version").Scan(&previous); err != nil {
		return "", errJSONVersion2Unavailable
	}
	if _, err := conn.ExecContext(ctx, "SET SESSION explain_json_format_version = 2"); err != nil {
		return "", errJSONVersion2Unavailable
	}
	defer func() {
		rctx := context.WithoutCancel(ctx)
		_, _ = conn.ExecContext(rctx, "SET SESSION explain_json_format_version = "+previous)
	}()
	return fn()
}

func parseMySQLJSON(raw string) (engine.Plan, error) {
	var doc map[string]any
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return engine.Plan{}, fmt.Errorf("decode plan: %w", err)
	}
	if explain.Text(doc, "operation") == "" {
		return engine.Plan{}, errors.New("the plan has no root operation")
	}
	plan := engine.Plan{Root: mysqlJSONNode(doc), Raw: raw, RawFormat: engine.PlanRawJSON, ExecutionMs: explain.Number(doc, "actual_last_row_ms")}
	if t := explain.Text(doc, "query_type"); t != "" && plan.Root.Label != notExecutableMarker {
		plan.Root.Details = append(plan.Root.Details, engine.StatEntry{Key: "query_type", Label: "Query type", Value: t})
	}
	explain.PushFilterColumnsToScans(&plan.Root)
	explain.AssignIDs(&plan)
	return plan, nil
}

func mysqlJSONNode(m map[string]any) engine.PlanNode {
	operation := explain.Text(m, "operation")
	covering, _ := m["covering"].(bool)
	n := engine.PlanNode{
		Operation:          mysqlOperation(operation, explain.Text(m, "access_type"), covering),
		Label:              operation,
		Object:             explain.Text(m, "table_name"),
		Index:              explain.Text(m, "index_name"),
		EstimatedRows:      explain.Number(m, "estimated_rows"),
		EstimatedTotalCost: explain.Number(m, "estimated_total_cost"),
		ActualRows:         explain.Number(m, "actual_rows"),
		ActualLoops:        explain.Number(m, "actual_loops"),
		ActualTotalMs:      explain.Number(m, "actual_last_row_ms"),
	}
	if schema := explain.Text(m, "schema_name"); schema != "" {
		n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSchema, Label: "Schema", Value: schema})
	}
	n.Details = append(n.Details, explain.FilterDetails(explain.Text(m, "condition"), explain.FilterColumns)...)
	for _, k := range explain.SortedKeys(m, mysqlConsumedKeys) {
		n.Details = append(n.Details, engine.StatEntry{Key: explain.Slug(k), Label: k, Value: explain.FormatValue(m[k])})
	}
	if inputs, ok := m["inputs"].([]any); ok {
		for _, in := range inputs {
			if child, ok := in.(map[string]any); ok {
				n.Children = append(n.Children, mysqlJSONNode(child))
			}
		}
	}
	return n
}

func mysqlOperation(operation, accessType string, covering bool) engine.PlanOperation {
	op := strings.ToLower(operation)
	switch {
	case strings.HasPrefix(op, "table scan"), strings.HasPrefix(op, "scan "):
		return engine.PlanScan
	case strings.HasPrefix(op, "covering index"):
		return engine.PlanIndexOnlyScan
	case strings.Contains(op, "index"), strings.HasPrefix(op, "single-row"), strings.HasPrefix(op, "rows fetched"):
		if covering {
			return engine.PlanIndexOnlyScan
		}
		return engine.PlanIndexScan
	case strings.Contains(op, "join"), strings.HasPrefix(op, "nested loop"), strings.HasPrefix(op, "hash join"):
		return engine.PlanJoin
	case strings.HasPrefix(op, "sort"):
		return engine.PlanSort
	case strings.HasPrefix(op, "filter"):
		return engine.PlanFilter
	case strings.HasPrefix(op, "limit"), strings.HasPrefix(op, "offset"):
		return engine.PlanLimit
	case strings.HasPrefix(op, "aggregate"), strings.HasPrefix(op, "group"), strings.HasPrefix(op, "window"), strings.HasPrefix(op, "remove duplicates"):
		return engine.PlanAggregate
	case strings.HasPrefix(op, "materialize"), strings.HasPrefix(op, "stream results"), strings.HasPrefix(op, "temporary table"):
		return engine.PlanMaterialize
	case strings.HasPrefix(op, "union"), strings.HasPrefix(op, "intersect"), strings.HasPrefix(op, "except"):
		return engine.PlanUnion
	case strings.HasPrefix(op, "insert"), strings.HasPrefix(op, "update"), strings.HasPrefix(op, "delete"):
		return engine.PlanWrite
	}
	switch accessType {
	case "table":
		return engine.PlanScan
	case "index":
		return engine.PlanIndexScan
	case "join":
		return engine.PlanJoin
	case "sort":
		return engine.PlanSort
	case "filter":
		return engine.PlanFilter
	}
	return engine.PlanOther
}

func (c *Conn) mysqlTreePlan(ctx context.Context, conn *sql.Conn, stmt string, analyze bool) (engine.Plan, error) {
	prefix := "EXPLAIN FORMAT=TREE "
	if analyze {
		prefix = "EXPLAIN ANALYZE "
	}
	raw, err := c.queryText(ctx, conn, prefix+stmt)
	if err != nil {
		return engine.Plan{}, err
	}
	plan, ok := parseMySQLTree(raw)
	if !ok {
		return engine.Plan{}, c.readError("the server returned no plan tree", nil)
	}
	return plan, nil
}

var (
	treeLineRe   = regexp.MustCompile(`^(\s*)-> (.*)$`)
	treeCostRe   = regexp.MustCompile(`\(cost=([\d.e+]+) rows=([\d.e+]+)\)`)
	treeActualRe = regexp.MustCompile(`\(actual time=([\d.e+-]+)\.\.([\d.e+-]+) rows=([\d.e+-]+) loops=(\d+)\)`)
	treeTableRe  = regexp.MustCompile(`(?:on|scan on) (\S+?)(?: using (\S+))?(?: \(|$)`)
)

func parseMySQLTree(raw string) (engine.Plan, bool) {
	var lines []explain.Indented
	for _, line := range strings.Split(raw, "\n") {
		m := treeLineRe.FindStringSubmatch(line)
		if m == nil {
			continue
		}
		lines = append(lines, explain.Indented{Depth: len(m[1]) / 4, Node: treeNode(m[2])})
	}
	root, ok := explain.BuildTree(lines)
	if !ok {
		return engine.Plan{}, false
	}
	plan := engine.Plan{Root: root, Raw: raw, RawFormat: engine.PlanRawText, ExecutionMs: root.ActualTotalMs}
	plan.Warnings = append(plan.Warnings, "This server's plan is read from its text tree, so some detail is missing.")
	explain.PushFilterColumnsToScans(&plan.Root)
	explain.AssignIDs(&plan)
	return plan, true
}

func treeNode(text string) engine.PlanNode {
	label := text
	if i := strings.Index(label, "  ("); i >= 0 {
		label = label[:i]
	}
	n := engine.PlanNode{Label: label, Operation: mysqlOperation(label, "", false)}
	if m := treeTableRe.FindStringSubmatch(label); m != nil {
		n.Object, n.Index = m[1], m[2]
	}
	if m := treeCostRe.FindStringSubmatch(text); m != nil {
		n.EstimatedTotalCost, n.EstimatedRows = parseFloat(m[1]), parseFloat(m[2])
	}
	if m := treeActualRe.FindStringSubmatch(text); m != nil {
		n.ActualTotalMs, n.ActualRows, n.ActualLoops = parseFloat(m[2]), parseFloat(m[3]), parseFloat(m[4])
	}
	if cond, ok := strings.CutPrefix(label, "Filter: "); ok {
		n.Details = explain.FilterDetails(cond, explain.FilterColumns)
	}
	return n
}

func parseFloat(s string) *float64 {
	f, err := strconv.ParseFloat(s, 64)
	if err != nil {
		return nil
	}
	return &f
}
