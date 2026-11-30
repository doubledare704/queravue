package clickhouse

import (
	"encoding/json"
	"errors"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

var errNoPlan = errors.New("the output has no plan")

var consumedPlanKeys = map[string]bool{"Node Type": true, "Node Id": true, "Plans": true, "Indexes": true}

const primaryKeyIndex = "PrimaryKey"

// parsePlanJSON reads EXPLAIN json = 1, indexes = 1. ClickHouse reports no
// row or cost estimates there; tableRows from EXPLAIN ESTIMATE fills in rows.
func parsePlanJSON(raw string) (engine.Plan, error) {
	var doc []map[string]any
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return engine.Plan{}, fmt.Errorf("decode plan: %w", err)
	}
	if len(doc) == 0 {
		return engine.Plan{}, errNoPlan
	}
	root, ok := doc[0]["Plan"].(map[string]any)
	if !ok {
		return engine.Plan{}, errNoPlan
	}
	return engine.Plan{Root: planNode(root), Mode: engine.ExplainEstimate, Raw: raw, RawFormat: engine.PlanRawJSON}, nil
}

func planNode(m map[string]any) engine.PlanNode {
	nodeType := explain.Text(m, "Node Type")
	n := engine.PlanNode{ID: explain.Text(m, "Node Id"), Operation: operationOf(nodeType), Label: nodeType}
	if strings.HasPrefix(nodeType, "ReadFrom") {
		readNode(&n, m)
	}
	for _, k := range explain.SortedKeys(m, consumedPlanKeys) {
		n.Details = append(n.Details, engine.StatEntry{Key: explain.Slug(k), Label: k, Value: explain.FormatValue(m[k])})
	}
	children, _ := m["Plans"].([]any)
	for _, c := range children {
		if cm, ok := c.(map[string]any); ok {
			n.Children = append(n.Children, planNode(cm))
		}
	}
	return n
}

// readNode names the table from "database.table" and marks the read as an
// index scan when an index skipped granules.
func readNode(n *engine.PlanNode, m map[string]any) {
	if database, table, ok := strings.Cut(explain.Text(m, "Description"), "."); ok && n.Operation == engine.PlanScan {
		n.Object = table
		n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSchema, Label: "Database", Value: database})
	}
	indexes, _ := m["Indexes"].([]any)
	for _, it := range indexes {
		ix, ok := it.(map[string]any)
		if !ok {
			continue
		}
		name := indexName(ix)
		n.Details = append(n.Details, engine.StatEntry{Key: "index_" + explain.Slug(name), Label: "Index " + name, Value: indexSummary(ix)})
		selected, initial := explain.Number(ix, "Selected Granules"), explain.Number(ix, "Initial Granules")
		if n.Index == "" && selected != nil && initial != nil && *selected < *initial {
			n.Operation, n.Index = engine.PlanIndexScan, name
		}
	}
}

func indexName(ix map[string]any) string {
	kind := explain.Text(ix, "Type")
	if name := explain.Text(ix, "Name"); name != "" {
		return name
	}
	if keys, ok := ix["Keys"].([]any); ok && kind == primaryKeyIndex {
		return "primary key (" + explain.FormatValue(keys) + ")"
	}
	if kind == primaryKeyIndex {
		return "primary key"
	}
	return strings.ToLower(kind)
}

func indexSummary(ix map[string]any) string {
	var parts []string
	if cond := explain.Text(ix, "Condition"); cond != "" {
		parts = append(parts, cond)
	}
	for _, unit := range []string{"Parts", "Granules"} {
		selected, initial := explain.Number(ix, "Selected "+unit), explain.Number(ix, "Initial "+unit)
		if selected != nil && initial != nil {
			parts = append(parts, fmt.Sprintf("%s of %s %s", explain.FormatValue(*selected), explain.FormatValue(*initial), strings.ToLower(unit)))
		}
	}
	return strings.Join(parts, "; ")
}

func operationOf(nodeType string) engine.PlanOperation {
	switch {
	case strings.HasPrefix(nodeType, "ReadFromRemote"):
		return engine.PlanExchange
	case strings.HasPrefix(nodeType, "ReadFrom"):
		return engine.PlanScan
	case strings.Contains(nodeType, "Join"):
		return engine.PlanJoin
	case strings.Contains(nodeType, "Sorting"):
		return engine.PlanSort
	case strings.Contains(nodeType, "Aggregating") || nodeType == "Distinct" || nodeType == "TotalsHaving" || nodeType == "Window":
		return engine.PlanAggregate
	case nodeType == "Filter":
		return engine.PlanFilter
	case strings.HasPrefix(nodeType, "Limit") || nodeType == "Offset":
		return engine.PlanLimit
	case nodeType == "Union":
		return engine.PlanUnion
	case strings.HasPrefix(nodeType, "CreatingSet"):
		return engine.PlanMaterialize
	default:
		return engine.PlanOther
	}
}

// tableRead is one row of EXPLAIN ESTIMATE.
type tableRead struct {
	database, table string
	rows            float64
}

// applyTableRows sets estimated rows on scans of tables read by exactly one
// node, because EXPLAIN ESTIMATE sums the reads of a table.
func applyTableRows(root *engine.PlanNode, reads []tableRead) {
	readers := map[string][]*engine.PlanNode{}
	explain.Walk(root, func(n *engine.PlanNode) {
		if n.Object == "" {
			return
		}
		database, _ := explain.DetailValue(*n, explain.DetailSchema)
		key := database + "." + n.Object
		readers[key] = append(readers[key], n)
	})
	for _, r := range reads {
		nodes := readers[r.database+"."+r.table]
		if len(nodes) == 1 {
			rows := r.rows
			nodes[0].EstimatedRows = &rows
		}
	}
}
