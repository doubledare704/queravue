package mysql

import (
	"encoding/json"
	"errors"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

type legacyWrapper struct {
	key, label string
	operation  engine.PlanOperation
}

var legacyWrappers = []legacyWrapper{
	{"ordering_operation", "Sort", engine.PlanSort},
	{"filesort", "Sort", engine.PlanSort},
	{"grouping_operation", "Group", engine.PlanAggregate},
	{"duplicates_removal", "Remove duplicates", engine.PlanAggregate},
	{"duplicate_removal", "Remove duplicates", engine.PlanAggregate},
	{"windowing", "Window", engine.PlanAggregate},
	{"buffer_result", "Buffer result", engine.PlanMaterialize},
	{"temporary_table", "Temporary table", engine.PlanMaterialize},
}

var legacyChildKeys = map[string]bool{
	"nested_loop": true, "table": true, "materialized_from_subquery": true, "union_result": true,
	"attached_subqueries": true, "subqueries": true, "optimized_away_subqueries": true, "query_block": true,
	"query_specifications": true, "expression_cache": true, "cost_info": true, "query_optimization": true,
}

var legacyConsumedKeys = map[string]bool{
	"table_name": true, "access_type": true, "key": true, "rows": true, "rows_examined_per_scan": true,
	"r_rows": true, "r_loops": true, "r_total_time_ms": true, "r_table_time_ms": true, "r_other_time_ms": true,
	"attached_condition": true, "update": true, "delete": true, "insert": true, "select_id": true,
	"loops": true, "r_output_rows": true,
}

// parseLegacyJSON reads the query_block JSON that MySQL 8.4 prints for
// statements without an iterator plan, and that MariaDB prints for EXPLAIN
// and ANALYZE FORMAT=JSON.
func parseLegacyJSON(raw string) (engine.Plan, error) {
	var doc map[string]any
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return engine.Plan{}, fmt.Errorf("decode plan: %w", err)
	}
	block, ok := doc["query_block"].(map[string]any)
	if !ok {
		return engine.Plan{}, errors.New("the plan has no query block")
	}
	plan := engine.Plan{Root: legacyQueryBlock(block), Raw: raw, RawFormat: engine.PlanRawJSON, ExecutionMs: explain.Number(block, "r_total_time_ms")}
	if opt, ok := doc["query_optimization"].(map[string]any); ok {
		plan.PlanningMs = explain.Number(opt, "r_total_time_ms")
	}
	explain.AssignIDs(&plan)
	return plan, nil
}

func legacyQueryBlock(block map[string]any) engine.PlanNode {
	n := engine.PlanNode{Operation: engine.PlanOther, Label: "Query block"}
	n.Children = legacyChildren(block)
	n.Details = legacyDetails(block)
	return n
}

func legacyChildren(m map[string]any) []engine.PlanNode {
	var out []engine.PlanNode
	for _, w := range legacyWrappers {
		inner, ok := m[w.key].(map[string]any)
		if !ok {
			continue
		}
		wrapper := engine.PlanNode{Operation: w.operation, Label: w.label, Children: legacyChildren(inner), Details: legacyDetails(inner)}
		wrapper.ActualTotalMs = explain.Number(inner, "r_total_time_ms")
		wrapper.ActualLoops = explain.Number(inner, "r_loops")
		wrapper.ActualRows = explain.Number(inner, "r_output_rows")
		out = append(out, wrapper)
	}
	if loop, ok := m["nested_loop"].([]any); ok {
		out = append(out, legacyJoin(loop))
	}
	if table, ok := m["table"].(map[string]any); ok {
		out = append(out, legacyTable(table))
	}
	if sub, ok := m["materialized_from_subquery"].(map[string]any); ok {
		node := engine.PlanNode{Operation: engine.PlanMaterialize, Label: "Materialized subquery", Details: legacyDetails(sub)}
		if block, ok := sub["query_block"].(map[string]any); ok {
			node.Children = append(node.Children, legacyQueryBlock(block))
		}
		out = append(out, node)
	}
	if union, ok := m["union_result"].(map[string]any); ok {
		node := engine.PlanNode{Operation: engine.PlanUnion, Label: "Union", Details: legacyDetails(union)}
		specs, _ := union["query_specifications"].([]any)
		for _, spec := range specs {
			if sm, ok := spec.(map[string]any); ok {
				if block, ok := sm["query_block"].(map[string]any); ok {
					node.Children = append(node.Children, legacyQueryBlock(block))
				}
			}
		}
		out = append(out, node)
	}
	for _, key := range []string{"attached_subqueries", "subqueries", "optimized_away_subqueries"} {
		subs, _ := m[key].([]any)
		for _, s := range subs {
			if sm, ok := s.(map[string]any); ok {
				if cache, ok := sm["expression_cache"].(map[string]any); ok {
					sm = cache
				}
				if block, ok := sm["query_block"].(map[string]any); ok {
					sub := legacyQueryBlock(block)
					sub.Label = "Subquery"
					out = append(out, sub)
				}
			}
		}
	}
	return out
}

func legacyJoin(loop []any) engine.PlanNode {
	join := engine.PlanNode{Operation: engine.PlanJoin, Label: "Nested loop"}
	for _, item := range loop {
		if im, ok := item.(map[string]any); ok {
			join.Children = append(join.Children, legacyChildren(im)...)
		}
	}
	return join
}

func legacyTable(t map[string]any) engine.PlanNode {
	name := explain.Text(t, "table_name")
	accessType := explain.Text(t, "access_type")
	scan := engine.PlanNode{
		Object:        name,
		Index:         explain.Text(t, "key"),
		EstimatedRows: firstNumber(t, "rows_examined_per_scan", "rows"),
		ActualRows:    explain.Number(t, "r_rows"),
		ActualLoops:   explain.Number(t, "r_loops"),
		Details:       legacyDetails(t),
	}
	scan.Operation, scan.Label = legacyAccess(accessType, name, scan.Index, t)
	scan.ActualTotalMs = legacyTableTime(t)
	scan.Details = append(scan.Details, explain.FilterDetails(explain.Text(t, "attached_condition"), explain.FilterColumns)...)
	scan.Children = legacyChildren(t)
	for _, verb := range []string{"update", "delete", "insert"} {
		if v, ok := t[verb]; ok && v != false && v != float64(0) {
			return engine.PlanNode{Operation: engine.PlanWrite, Label: strings.ToUpper(verb[:1]) + verb[1:] + " on " + name, Object: name, Children: []engine.PlanNode{scan},
				ActualTotalMs: nil, Details: []engine.StatEntry{{Key: "verb", Label: "Statement", Value: verb}}}
		}
	}
	return scan
}

func legacyAccess(accessType, table, index string, t map[string]any) (engine.PlanOperation, string) {
	switch accessType {
	case "ALL":
		return engine.PlanScan, "Table scan on " + table
	case "index":
		if strings.Contains(explain.FormatValue(t["using_index"]), "true") || t["using_index"] == true {
			return engine.PlanIndexOnlyScan, "Index scan on " + table + " using " + index
		}
		return engine.PlanIndexScan, "Index scan on " + table + " using " + index
	case "":
		return engine.PlanOther, table
	}
	label := "Index " + accessType + " on " + table
	if index != "" {
		label += " using " + index
	}
	return engine.PlanIndexScan, label
}

// legacyTableTime is per execution: MariaDB reports the total over all loops.
func legacyTableTime(t map[string]any) *float64 {
	table, other := explain.Number(t, "r_table_time_ms"), explain.Number(t, "r_other_time_ms")
	total := explain.Number(t, "r_total_time_ms")
	if table != nil || other != nil {
		sum := 0.0
		if table != nil {
			sum += *table
		}
		if other != nil {
			sum += *other
		}
		total = &sum
	}
	if total == nil {
		return nil
	}
	loops := 1.0
	if l := explain.Number(t, "r_loops"); l != nil && *l > 0 {
		loops = *l
	}
	perLoop := *total / loops
	return &perLoop
}

func legacyDetails(m map[string]any) []engine.StatEntry {
	var out []engine.StatEntry
	for _, k := range explain.SortedKeys(m, legacyConsumedKeys) {
		if legacyChildKeys[k] || isLegacyWrapperKey(k) {
			continue
		}
		if _, nested := m[k].(map[string]any); nested {
			continue
		}
		out = append(out, engine.StatEntry{Key: explain.Slug(k), Label: k, Value: explain.FormatValue(m[k])})
	}
	return out
}

func isLegacyWrapperKey(k string) bool {
	for _, w := range legacyWrappers {
		if w.key == k {
			return true
		}
	}
	return false
}

func firstNumber(m map[string]any, keys ...string) *float64 {
	for _, k := range keys {
		if v := explain.Number(m, k); v != nil {
			return v
		}
	}
	return nil
}
