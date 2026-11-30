package mssql

import (
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

type xmlElement struct {
	name     string
	attrs    map[string]string
	children []*xmlElement
}

func (e *xmlElement) child(name string) *xmlElement {
	for _, c := range e.children {
		if c.name == name {
			return c
		}
	}
	return nil
}

// descendants visits e's descendants in document order and does not enter a
// RelOp, which is a plan node of its own.
func (e *xmlElement) descendants(visit func(*xmlElement)) {
	for _, c := range e.children {
		visit(c)
		if c.name != "RelOp" {
			c.descendants(visit)
		}
	}
}

func readXMLTree(raw string) (*xmlElement, error) {
	dec := xml.NewDecoder(strings.NewReader(raw))
	var stack []*xmlElement
	var root *xmlElement
	for {
		tok, err := dec.Token()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return nil, fmt.Errorf("decode showplan: %w", err)
		}
		switch t := tok.(type) {
		case xml.StartElement:
			el := &xmlElement{name: t.Name.Local, attrs: make(map[string]string, len(t.Attr))}
			for _, a := range t.Attr {
				el.attrs[a.Name.Local] = a.Value
			}
			if len(stack) > 0 {
				parent := stack[len(stack)-1]
				parent.children = append(parent.children, el)
			} else {
				root = el
			}
			stack = append(stack, el)
		case xml.EndElement:
			if len(stack) > 0 {
				stack = stack[:len(stack)-1]
			}
		}
	}
	if root == nil {
		return nil, errors.New("the showplan is empty")
	}
	return root, nil
}

func parseShowplan(raw string) (engine.Plan, error) {
	root, err := readXMLTree(raw)
	if err != nil {
		return engine.Plan{}, err
	}
	queryPlan, relOp := firstPlannedStatement(root)
	if relOp == nil {
		return engine.Plan{}, errors.New("the showplan has no operators")
	}
	plan := engine.Plan{Root: relOpNode(relOp), Raw: raw, RawFormat: engine.PlanRawXML}
	plan.Root.Details = append(plan.Root.Details, missingIndexDetails(queryPlan)...)
	plan.PlanningMs = attrNumber(queryPlan, "CompileTime")
	if stats := queryPlan.child("QueryTimeStats"); stats != nil {
		plan.ExecutionMs = attrNumber(stats, "ElapsedTime")
	}
	plan.Warnings = planWarnings(queryPlan)
	explain.AssignIDs(&plan)
	return plan, nil
}

func firstPlannedStatement(e *xmlElement) (queryPlan, relOp *xmlElement) {
	if e.name == "QueryPlan" {
		if r := e.child("RelOp"); r != nil {
			return e, r
		}
	}
	for _, c := range e.children {
		if q, r := firstPlannedStatement(c); r != nil {
			return q, r
		}
	}
	return nil, nil
}

func attrNumber(e *xmlElement, key string) *float64 {
	if e == nil {
		return nil
	}
	v, err := strconv.ParseFloat(e.attrs[key], 64)
	if err != nil || e.attrs[key] == "" {
		return nil
	}
	return &v
}

func missingIndexDetails(queryPlan *xmlElement) []engine.StatEntry {
	var out []engine.StatEntry
	groups := queryPlan.child("MissingIndexes")
	if groups == nil {
		return nil
	}
	for _, g := range groups.children {
		impact := g.attrs["Impact"]
		for _, mi := range g.children {
			var parts []string
			for _, cg := range mi.children {
				var cols []string
				for _, col := range cg.children {
					cols = append(cols, strings.Trim(col.attrs["Name"], "[]"))
				}
				if len(cols) == 0 {
					continue
				}
				usage := strings.ToUpper(cg.attrs["Usage"])
				if usage == "INCLUDE" {
					parts = append(parts, "INCLUDE ("+strings.Join(cols, ", ")+")")
				} else {
					parts = append(parts, usage+" ("+strings.Join(cols, ", ")+")")
				}
			}
			label := "Missing index"
			if impact != "" {
				label += " (impact " + impact + "%)"
			}
			out = append(out, engine.StatEntry{Key: "missing_index", Label: label, Value: strings.Trim(mi.attrs["Table"], "[]") + " " + strings.Join(parts, " ")})
		}
	}
	return out
}

func planWarnings(queryPlan *xmlElement) []string {
	w := queryPlan.child("Warnings")
	if w == nil {
		return nil
	}
	var out []string
	for _, c := range w.children {
		out = append(out, "The server warns: "+explain.Slug(c.name))
	}
	return out
}

var relOpConsumed = map[string]bool{
	"NodeId": true, "PhysicalOp": true, "LogicalOp": true, "EstimateRows": true, "EstimatedTotalSubtreeCost": true,
	"EstimateRebinds": true, "EstimateRewinds": true,
}

func relOpNode(rel *xmlElement) engine.PlanNode {
	physical, logical := rel.attrs["PhysicalOp"], rel.attrs["LogicalOp"]
	n := engine.PlanNode{
		Operation:          showplanOperation(physical, logical),
		Label:              showplanLabel(physical, logical),
		EstimatedRows:      attrNumber(rel, "EstimateRows"),
		EstimatedTotalCost: attrNumber(rel, "EstimatedTotalSubtreeCost"),
	}
	for _, k := range explain.SortedKeys(attrsAsAny(rel.attrs), relOpConsumed) {
		n.Details = append(n.Details, engine.StatEntry{Key: explain.Slug(k), Label: k, Value: rel.attrs[k]})
	}
	var spilled bool
	rel.descendants(func(e *xmlElement) {
		switch e.name {
		case "RelOp":
			n.Children = append(n.Children, relOpNode(e))
		case "Object":
			n.Object = strings.Trim(e.attrs["Table"], "[]")
			n.Index = strings.Trim(e.attrs["Index"], "[]")
			if schema := strings.Trim(e.attrs["Schema"], "[]"); schema != "" {
				n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSchema, Label: "Schema", Value: schema})
			}
		case "Predicate":
			n.Details = append(n.Details, explain.FilterDetails(scalarString(e), explain.FilterColumnsBracketed)...)
		case "SeekPredicates":
			if s := scalarString(e); s != "" {
				n.Details = append(n.Details, engine.StatEntry{Key: "seek_predicates", Label: "Seek predicates", Value: s})
			}
		case "SpillToTempDb", "SortSpillDetails", "HashSpillDetails":
			spilled = true
		}
	})
	if n.Operation == engine.PlanSort {
		n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSpilledToDisk, Label: "Spilled to disk", Value: strconv.FormatBool(spilled)})
	}
	applyRunTime(&n, rel)
	return n
}

func attrsAsAny(attrs map[string]string) map[string]any {
	out := make(map[string]any, len(attrs))
	for k, v := range attrs {
		out[k] = v
	}
	return out
}

func scalarString(e *xmlElement) string {
	var parts []string
	var visit func(*xmlElement)
	visit = func(x *xmlElement) {
		if x.name == "ScalarOperator" && x.attrs["ScalarString"] != "" {
			parts = append(parts, x.attrs["ScalarString"])
			return
		}
		for _, c := range x.children {
			visit(c)
		}
	}
	visit(e)
	return strings.Join(parts, " AND ")
}

// applyRunTime reads the actual figures of an ANALYZE plan. Per-thread
// counters are summed for rows and executions; elapsed time is the slowest
// thread's, and per execution so that it matches the shared tree.
func applyRunTime(n *engine.PlanNode, rel *xmlElement) {
	info := rel.child("RunTimeInformation")
	if info == nil {
		return
	}
	var rows, executions, elapsed, rowsRead float64
	var readReported bool
	for _, t := range info.children {
		if v := attrNumber(t, "ActualRows"); v != nil {
			rows += *v
		}
		if v := attrNumber(t, "ActualExecutions"); v != nil {
			executions += *v
		}
		if v := attrNumber(t, "ActualElapsedms"); v != nil {
			elapsed = max(elapsed, *v)
		}
		if v := attrNumber(t, "ActualRowsRead"); v != nil {
			rowsRead += *v
			readReported = true
		}
	}
	if readReported {
		n.Details = append(n.Details, engine.StatEntry{Key: "actual_rows_read", Label: "Rows read", Value: strconv.FormatFloat(rowsRead, 'f', -1, 64)})
	}
	if executions == 0 {
		return
	}
	perRows, perMs := rows/executions, elapsed/executions
	n.ActualRows, n.ActualLoops, n.ActualTotalMs = &perRows, &executions, &perMs
}

func showplanLabel(physical, logical string) string {
	if logical == "" || logical == physical || strings.HasSuffix(physical, logical) {
		return physical
	}
	return physical + " (" + logical + ")"
}

func showplanOperation(physical, logical string) engine.PlanOperation {
	p, l := strings.ToLower(physical), strings.ToLower(logical)
	switch {
	case p == "table scan", p == "clustered index scan":
		return engine.PlanScan
	case p == "index scan", p == "columnstore index scan", strings.HasSuffix(p, "index seek"):
		return engine.PlanIndexScan
	case strings.HasSuffix(p, "lookup"):
		return engine.PlanLookup
	case strings.Contains(l, "join"), p == "nested loops", p == "merge join", p == "adaptive join":
		return engine.PlanJoin
	case strings.HasSuffix(p, "sort"):
		return engine.PlanSort
	case strings.Contains(p, "aggregate"), strings.Contains(l, "aggregate"), strings.Contains(l, "distinct"):
		return engine.PlanAggregate
	case p == "filter":
		return engine.PlanFilter
	case p == "top":
		return engine.PlanLimit
	case strings.HasSuffix(p, "spool"), p == "segment":
		return engine.PlanMaterialize
	case p == "concatenation", p == "merge interval":
		return engine.PlanUnion
	case p == "parallelism":
		return engine.PlanExchange
	case strings.Contains(p, "insert"), strings.Contains(p, "update"), strings.Contains(p, "delete"), p == "table merge":
		return engine.PlanWrite
	}
	return engine.PlanOther
}
