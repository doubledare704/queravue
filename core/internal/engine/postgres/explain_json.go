package postgres

import (
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"sort"
	"strconv"
	"strings"
	"unicode"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

var consumedKeys = map[string]bool{
	"Node Type": true, "Plans": true, "Relation Name": true, "Index Name": true,
	"Plan Rows": true, "Startup Cost": true, "Total Cost": true,
	"Actual Rows": true, "Actual Loops": true, "Actual Total Time": true,
}

type bufferPart struct{ label, key string }

var bufferGroups = []struct {
	name  string
	parts []bufferPart
}{
	{"shared", []bufferPart{{"hit", "Shared Hit Blocks"}, {"read", "Shared Read Blocks"}, {"dirtied", "Shared Dirtied Blocks"}, {"written", "Shared Written Blocks"}}},
	{"local", []bufferPart{{"hit", "Local Hit Blocks"}, {"read", "Local Read Blocks"}, {"dirtied", "Local Dirtied Blocks"}, {"written", "Local Written Blocks"}}},
	{"temp", []bufferPart{{"read", "Temp Read Blocks"}, {"written", "Temp Written Blocks"}}},
}

func init() {
	for _, g := range bufferGroups {
		for _, p := range g.parts {
			consumedKeys[p.key] = true
		}
	}
}

func parsePlanJSON(raw string) (engine.Plan, error) {
	var docs []map[string]any
	if err := json.Unmarshal([]byte(raw), &docs); err != nil {
		return engine.Plan{}, fmt.Errorf("decode plan: %w", err)
	}
	if len(docs) == 0 {
		return engine.Plan{}, errors.New("the server returned no plan")
	}
	root, ok := docs[0]["Plan"].(map[string]any)
	if !ok {
		return engine.Plan{}, errors.New("the plan has no root node")
	}
	plan := engine.Plan{
		Root:        jsonNode(root),
		PlanningMs:  number(docs[0], "Planning Time"),
		ExecutionMs: number(docs[0], "Execution Time"),
		Raw:         raw,
		RawFormat:   engine.PlanRawJSON,
	}
	explain.AssignIDs(&plan)
	return plan, nil
}

func jsonNode(m map[string]any) engine.PlanNode {
	nodeType, _ := m["Node Type"].(string)
	n := engine.PlanNode{
		Operation:            operationOf(nodeType),
		Label:                labelOf(nodeType, m),
		Object:               text(m, "Relation Name"),
		Index:                text(m, "Index Name"),
		EstimatedRows:        number(m, "Plan Rows"),
		EstimatedStartupCost: number(m, "Startup Cost"),
		EstimatedTotalCost:   number(m, "Total Cost"),
		ActualRows:           number(m, "Actual Rows"),
		ActualLoops:          number(m, "Actual Loops"),
		ActualTotalMs:        number(m, "Actual Total Time"),
		IO:                   bufferSummary(m),
	}
	keys := make([]string, 0, len(m))
	for k := range m {
		if !consumedKeys[k] {
			keys = append(keys, k)
		}
	}
	sort.Strings(keys)
	for _, k := range keys {
		n.Details = append(n.Details, engine.StatEntry{Key: slug(k), Label: k, Value: formatValue(m[k])})
		if k == "Filter" {
			if cols := explain.FilterColumns(formatValue(m[k])); len(cols) > 0 {
				n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailFilterColumns, Label: "Filter columns", Value: strings.Join(cols, ",")})
			}
		}
	}
	if spilled, known := sortSpilled(m); known {
		n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSpilledToDisk, Label: "Spilled to disk", Value: strconv.FormatBool(spilled)})
	}
	if children, ok := m["Plans"].([]any); ok {
		for _, c := range children {
			if cm, ok := c.(map[string]any); ok {
				n.Children = append(n.Children, jsonNode(cm))
			}
		}
	}
	return n
}

func operationOf(nodeType string) engine.PlanOperation {
	switch nodeType {
	case "Seq Scan", "Sample Scan", "Foreign Scan":
		return engine.PlanScan
	case "Index Scan", "Bitmap Index Scan", "Bitmap Heap Scan":
		return engine.PlanIndexScan
	case "Index Only Scan":
		return engine.PlanIndexOnlyScan
	case "Tid Scan", "Tid Range Scan":
		return engine.PlanLookup
	case "Nested Loop", "Merge Join", "Hash Join":
		return engine.PlanJoin
	case "Sort", "Incremental Sort":
		return engine.PlanSort
	case "Aggregate", "WindowAgg", "Group", "Unique":
		return engine.PlanAggregate
	case "Limit":
		return engine.PlanLimit
	case "Materialize", "Hash", "Memoize":
		return engine.PlanMaterialize
	case "Append", "Merge Append", "Recursive Union":
		return engine.PlanUnion
	case "Gather", "Gather Merge":
		return engine.PlanExchange
	case "ModifyTable":
		return engine.PlanWrite
	default:
		return engine.PlanOther
	}
}

func labelOf(nodeType string, m map[string]any) string {
	switch nodeType {
	case "Aggregate":
		switch text(m, "Strategy") {
		case "Hashed":
			return "HashAggregate"
		case "Sorted":
			return "GroupAggregate"
		}
	case "ModifyTable":
		if op := text(m, "Operation"); op != "" {
			return op
		}
	}
	return nodeType
}

func bufferSummary(m map[string]any) string {
	var groups []string
	for _, g := range bufferGroups {
		var parts []string
		for _, p := range g.parts {
			if v := number(m, p.key); v != nil && *v != 0 {
				parts = append(parts, fmt.Sprintf("%s %s", p.label, strconv.FormatFloat(*v, 'f', -1, 64)))
			}
		}
		if len(parts) > 0 {
			groups = append(groups, g.name+" "+strings.Join(parts, " "))
		}
	}
	return strings.Join(groups, "; ")
}

func sortSpilled(m map[string]any) (spilled, known bool) {
	if t, ok := m["Sort Space Type"].(string); ok {
		return t == "Disk", true
	}
	for _, groupKey := range []string{"Full-sort Groups", "Pre-sorted Groups"} {
		if g, ok := m[groupKey].(map[string]any); ok {
			known = true
			if _, onDisk := g["Sort Space Disk"]; onDisk {
				return true, true
			}
		}
	}
	return false, known
}

func number(m map[string]any, key string) *float64 {
	v, ok := m[key].(float64)
	if !ok {
		return nil
	}
	return &v
}

func text(m map[string]any, key string) string {
	s, _ := m[key].(string)
	return s
}

func slug(label string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(label) {
		switch {
		case unicode.IsLetter(r) || unicode.IsDigit(r):
			b.WriteRune(r)
		case b.Len() > 0 && !strings.HasSuffix(b.String(), "_"):
			b.WriteByte('_')
		}
	}
	return strings.TrimSuffix(b.String(), "_")
}

func formatValue(v any) string {
	switch x := v.(type) {
	case string:
		return x
	case float64:
		return strconv.FormatFloat(x, 'f', -1, 64)
	case bool:
		return strconv.FormatBool(x)
	case nil:
		return ""
	case []any:
		if parts, ok := scalarStrings(x); ok {
			return strings.Join(parts, ", ")
		}
	}
	b, err := json.Marshal(v)
	if err != nil {
		return ""
	}
	return string(b)
}

func scalarStrings(items []any) ([]string, bool) {
	out := make([]string, 0, len(items))
	for _, it := range items {
		switch it.(type) {
		case map[string]any, []any:
			return nil, false
		}
		out = append(out, formatValue(it))
	}
	return slices.Clip(out), true
}
