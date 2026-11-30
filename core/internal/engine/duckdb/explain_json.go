package duckdb

import (
	"encoding/json"
	"errors"
	"fmt"
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

var errNoOperators = errors.New("the plan has no operators")

var consumedExtraInfo = map[string]bool{"Table": true, "Filters": true, "Estimated Cardinality": true}

// DuckDB 1.x prefixes the profiling keys with "operator_"; 2.x drops it and
// names an operator by its type only.
var (
	nameKeys    = []string{"name", "operator_name", "type", "operator_type"}
	timingKeys  = []string{"timing", "operator_timing"}
	rowsKeys    = []string{"intermediate_rows", "operator_cardinality"}
	scannedKeys = []string{"rows_scanned", "operator_rows_scanned"}
)

var consumedProfileKeys = map[string]bool{
	"name": true, "operator_name": true, "timing": true, "operator_timing": true,
	"intermediate_rows": true, "operator_cardinality": true, "rows_scanned": true, "operator_rows_scanned": true,
	"children": true, "extra_info": true, "type": true, "operator_type": true,
}

var profilingWrappers = map[string]bool{"RESULT_COLLECTOR": true, "EXECUTE": true, "EXPLAIN_ANALYZE": true, "QUERY": true}

func parseEstimateJSON(raw string) (engine.Plan, error) {
	var nodes []map[string]any
	if err := json.Unmarshal([]byte(raw), &nodes); err != nil {
		return engine.Plan{}, fmt.Errorf("decode plan: %w", err)
	}
	if len(nodes) == 0 {
		return engine.Plan{}, errNoOperators
	}
	roots := make([]engine.PlanNode, 0, len(nodes))
	for _, n := range nodes {
		roots = append(roots, estimateNode(n))
	}
	plan := engine.Plan{Root: singleRoot(roots), Mode: engine.ExplainEstimate, Raw: raw, RawFormat: engine.PlanRawJSON}
	explain.PushFilterColumnsToScans(&plan.Root)
	return plan, nil
}

func estimateNode(m map[string]any) engine.PlanNode {
	n := operatorNode(firstText(m, nameKeys), extraInfo(m))
	for _, child := range children(m) {
		n.Children = append(n.Children, estimateNode(child))
	}
	return n
}

func parseAnalyzeJSON(raw string) (engine.Plan, error) {
	var doc map[string]any
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return engine.Plan{}, fmt.Errorf("decode plan: %w", err)
	}
	tops := children(doc)
	if ops, ok := doc["operator"].([]any); ok {
		tops = objects(ops)
	}
	tops = unwrapProfilingRoots(tops)
	if len(tops) == 0 {
		return engine.Plan{}, errNoOperators
	}
	roots := make([]engine.PlanNode, 0, len(tops))
	for _, m := range tops {
		roots = append(roots, analyzeNode(m))
	}
	plan := engine.Plan{Root: singleRoot(roots), Mode: engine.ExplainAnalyze, Raw: raw, RawFormat: engine.PlanRawJSON}
	plan.PlanningMs, plan.ExecutionMs = profiledTimes(doc)
	explain.PushFilterColumnsToScans(&plan.Root)
	return plan, nil
}

// profiledTimes reads DuckDB 2.x's planner and query sections, or the 1.x
// "latency" key.
func profiledTimes(doc map[string]any) (planningMs, executionMs *float64) {
	planned := 0.0
	for _, section := range []string{"planner", "physical_planner"} {
		if m, ok := doc[section].(map[string]any); ok {
			if v := explain.Number(m, "total_time"); v != nil {
				planned += *v * 1000
				planningMs = &planned
			}
		}
	}
	total := explain.Number(doc, "latency")
	if q, ok := doc["query"].(map[string]any); ok && total == nil {
		total = explain.Number(q, "total_time")
	}
	if total != nil {
		ms := *total * 1000
		executionMs = &ms
	}
	return planningMs, executionMs
}

func unwrapProfilingRoots(nodes []map[string]any) []map[string]any {
	for len(nodes) == 1 && profilingWrappers[firstText(nodes[0], nameKeys)] {
		nodes = children(nodes[0])
	}
	return nodes
}

// analyzeNode turns DuckDB's per-operator self time into the inclusive time
// the shared tree expects.
func analyzeNode(m map[string]any) engine.PlanNode {
	n := operatorNode(firstText(m, nameKeys), extraInfo(m))
	totalMs := 0.0
	if self := firstNumber(m, timingKeys); self != nil {
		totalMs = *self * 1000
	}
	for _, child := range children(m) {
		c := analyzeNode(child)
		if c.ActualTotalMs != nil {
			totalMs += *c.ActualTotalMs
		}
		n.Children = append(n.Children, c)
	}
	n.ActualTotalMs = &totalMs
	n.ActualRows = firstNumber(m, rowsKeys)
	if scanned := firstNumber(m, scannedKeys); scanned != nil {
		n.Details = append(n.Details, engine.StatEntry{Key: "rows_scanned", Label: "Rows scanned", Value: explain.FormatValue(*scanned)})
	}
	for _, k := range explain.SortedKeys(m, consumedProfileKeys) {
		if _, nested := m[k].(map[string]any); nested {
			continue
		}
		n.Details = append(n.Details, engine.StatEntry{Key: explain.Slug(k), Label: k, Value: explain.FormatValue(m[k])})
	}
	return n
}

func operatorNode(name string, info map[string]any) engine.PlanNode {
	n := engine.PlanNode{Operation: operationOf(name, info), Label: name}
	if table := explain.Text(info, "Table"); table != "" {
		schema, object := splitTable(table)
		n.Object = object
		if schema != "" {
			n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSchema, Label: "Schema", Value: schema})
		}
	}
	if rows, ok := estimatedCardinality(info); ok {
		n.EstimatedRows = &rows
	}
	n.Details = append(n.Details, explain.FilterDetails(filterText(info["Filters"]), explain.FilterColumns)...)
	for _, k := range explain.SortedKeys(info, consumedExtraInfo) {
		n.Details = append(n.Details, engine.StatEntry{Key: explain.Slug(k), Label: k, Value: explain.FormatValue(info[k])})
	}
	return n
}

func operationOf(name string, info map[string]any) engine.PlanOperation {
	switch {
	case explain.Text(info, "Type") == "Index Scan":
		return engine.PlanIndexScan
	case name == "SEQ_SCAN" || name == "TABLE_SCAN" || strings.HasPrefix(name, "READ_") || explain.Text(info, "Table") != "":
		return engine.PlanScan
	case strings.Contains(name, "JOIN") || name == "CROSS_PRODUCT":
		return engine.PlanJoin
	case name == "ORDER_BY" || name == "TOP_N":
		return engine.PlanSort
	case strings.Contains(name, "GROUP_BY") || strings.Contains(name, "AGGREGATE") || strings.Contains(name, "WINDOW"):
		return engine.PlanAggregate
	case name == "FILTER":
		return engine.PlanFilter
	case strings.Contains(name, "LIMIT"):
		return engine.PlanLimit
	case name == "UNION":
		return engine.PlanUnion
	case name == "INSERT" || name == "BATCH_INSERT" || name == "UPDATE" || name == "DELETE" || name == "CREATE_TABLE_AS":
		return engine.PlanWrite
	case strings.Contains(name, "CTE"):
		return engine.PlanMaterialize
	default:
		return engine.PlanOther
	}
}

// splitTable reads "catalog.schema.table" as DuckDB prints it.
func splitTable(qualified string) (schema, table string) {
	parts := strings.Split(qualified, ".")
	if len(parts) == 1 {
		return "", parts[0]
	}
	return parts[len(parts)-2], parts[len(parts)-1]
}

func estimatedCardinality(info map[string]any) (float64, bool) {
	if v := explain.Number(info, "Estimated Cardinality"); v != nil {
		return *v, true
	}
	text := strings.NewReplacer("~", "", ",", "").Replace(strings.TrimSpace(explain.Text(info, "Estimated Cardinality")))
	if text == "" {
		return 0, false
	}
	v, err := strconv.ParseFloat(text, 64)
	return v, err == nil
}

func filterText(v any) string {
	if items, ok := v.([]any); ok {
		parts := make([]string, 0, len(items))
		for _, it := range items {
			parts = append(parts, explain.FormatValue(it))
		}
		return strings.Join(parts, " AND ")
	}
	return explain.FormatValue(v)
}

func singleRoot(roots []engine.PlanNode) engine.PlanNode {
	if len(roots) == 1 {
		return roots[0]
	}
	return engine.PlanNode{Operation: engine.PlanOther, Label: "QUERY", Children: roots}
}

func extraInfo(m map[string]any) map[string]any {
	info, _ := m["extra_info"].(map[string]any)
	return info
}

func children(m map[string]any) []map[string]any {
	items, _ := m["children"].([]any)
	return objects(items)
}

func objects(items []any) []map[string]any {
	out := make([]map[string]any, 0, len(items))
	for _, it := range items {
		if m, ok := it.(map[string]any); ok {
			out = append(out, m)
		}
	}
	return out
}

func firstText(m map[string]any, keys []string) string {
	for _, k := range keys {
		if s := explain.Text(m, k); s != "" {
			return s
		}
	}
	return ""
}

func firstNumber(m map[string]any, keys []string) *float64 {
	for _, k := range keys {
		if v := explain.Number(m, k); v != nil {
			return v
		}
	}
	return nil
}
