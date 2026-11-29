package postgres

import (
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

const (
	cockroachTreeStep   = 4
	cockroachBullet     = '•'
	cockroachTreeGlyphs = "│├└─ "
)

var (
	cockroachNumberRe = regexp.MustCompile(`[0-9][0-9,]*(?:\.[0-9]+)?`)
	cockroachOps      = []struct {
		prefix string
		op     engine.PlanOperation
	}{
		{"scan buffer", engine.PlanMaterialize}, {"buffer", engine.PlanMaterialize},
		{"scan", engine.PlanScan}, {"filter", engine.PlanFilter},
		{"sort", engine.PlanSort}, {"top-k", engine.PlanSort},
		{"group", engine.PlanAggregate}, {"scalar group", engine.PlanAggregate}, {"distinct", engine.PlanAggregate}, {"window", engine.PlanAggregate},
		{"hash join", engine.PlanJoin}, {"merge join", engine.PlanJoin}, {"lookup join", engine.PlanJoin}, {"inverted join", engine.PlanJoin},
		{"cross join", engine.PlanJoin}, {"apply join", engine.PlanJoin}, {"zigzag join", engine.PlanJoin},
		{"limit", engine.PlanLimit}, {"offset", engine.PlanLimit},
		{"union", engine.PlanUnion}, {"exchange", engine.PlanExchange},
		{"insert", engine.PlanWrite}, {"update", engine.PlanWrite}, {"delete", engine.PlanWrite}, {"upsert", engine.PlanWrite},
	}
)

// parseCockroachPlan reads EXPLAIN (VERBOSE) and EXPLAIN ANALYZE text. It is
// best effort: lines it cannot place become details, and a plan without a tree
// becomes a single OTHER node with a warning.
func parseCockroachPlan(lines []string) engine.Plan {
	plan := engine.Plan{Raw: strings.Join(lines, "\n"), RawFormat: engine.PlanRawText}
	var header []engine.StatEntry
	var tree []explain.Indented
	for _, line := range lines {
		col := strings.IndexRune(line, cockroachBullet)
		if col >= 0 && strings.Trim(line[:col], cockroachTreeGlyphs) == "" {
			depth := len([]rune(line[:col])) / cockroachTreeStep
			name := strings.TrimSpace(line[col+len(string(cockroachBullet)):])
			tree = append(tree, explain.Indented{Depth: depth, Node: engine.PlanNode{Label: name, Operation: cockroachOperation(name)}})
			continue
		}
		body := strings.TrimSpace(strings.Trim(line, cockroachTreeGlyphs))
		if body == "" {
			continue
		}
		key, value, hasValue := strings.Cut(body, ": ")
		if !hasValue {
			key, value = body, "yes"
		}
		entry := engine.StatEntry{Key: slug(key), Label: key, Value: value}
		if len(tree) == 0 {
			header = append(header, entry)
		} else if strings.HasPrefix(line, " ") || strings.ContainsAny(line[:min(len(line), 8)], "│├└") {
			node := &tree[len(tree)-1].Node
			node.Details = append(node.Details, entry)
		}
	}
	root, ok := explain.BuildTree(tree)
	if !ok {
		plan.Root = engine.PlanNode{Operation: engine.PlanOther, Label: "plan", Details: header}
		plan.Warnings = []string{"The plan tree could not be read; see the raw plan."}
		explain.AssignIDs(&plan)
		return plan
	}
	finishCockroachNode(&root)
	plan.Root = root
	for _, h := range header {
		switch h.Key {
		case "planning_time":
			plan.PlanningMs = durationMs(h.Value)
		case "execution_time":
			plan.ExecutionMs = durationMs(h.Value)
		default:
			plan.Root.Details = append(plan.Root.Details, h)
		}
	}
	explain.AssignIDs(&plan)
	return plan
}

func cockroachOperation(name string) engine.PlanOperation {
	lower := strings.ToLower(name)
	for _, o := range cockroachOps {
		if lower == o.prefix || strings.HasPrefix(lower, o.prefix+" ") || strings.HasPrefix(lower, o.prefix+"(") {
			return o.op
		}
	}
	return engine.PlanOther
}

// finishCockroachNode turns the printed attributes into plan figures, bottom
// up. CockroachDB reports each operator's own time, so a node's total is its
// own time plus its children's.
func finishCockroachNode(n *engine.PlanNode) (totalMs float64, timed bool) {
	for i := range n.Children {
		if t, ok := finishCockroachNode(&n.Children[i]); ok {
			totalMs += t
			timed = true
		}
	}
	var own *float64
	for _, d := range n.Details {
		switch d.Key {
		case "estimated_row_count":
			n.EstimatedRows = upperNumber(d.Value)
		case "actual_row_count":
			n.ActualRows = upperNumber(d.Value)
		case "execution_time":
			own = durationMs(d.Value)
		case "kv_time":
			if own == nil {
				own = durationMs(d.Value)
			}
		case "table":
			n.Object, n.Index = splitCockroachTable(d.Value)
			if schema := cockroachSchema(d.Value); schema != "" {
				n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSchema, Label: "Schema", Value: schema})
			}
		case "spans":
			if n.Operation == engine.PlanScan && !strings.HasPrefix(d.Value, "FULL SCAN") {
				n.Operation = engine.PlanIndexScan
			}
		case "filter":
			n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailFilterColumns, Label: "Filter columns", Value: strings.Join(explain.FilterColumns(d.Value), ",")})
		case "max_sql_temp_disk_usage":
			if n.Operation == engine.PlanSort {
				n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSpilledToDisk, Label: "Spilled to disk", Value: "true"})
			}
		}
	}
	if own != nil {
		timed = true
		totalMs += *own
	}
	if timed {
		n.ActualTotalMs = &totalMs
	}
	if n.Operation == engine.PlanFilter && len(n.Children) == 1 && n.Children[0].Operation == engine.PlanScan {
		shareFilter(n, &n.Children[0])
	}
	return totalMs, timed
}

func shareFilter(from, to *engine.PlanNode) {
	for _, d := range from.Details {
		if d.Key == explain.DetailFilter || d.Key == explain.DetailFilterColumns {
			to.Details = append(to.Details, d)
		}
	}
}

func upperNumber(s string) *float64 {
	if i := strings.IndexByte(s, '('); i >= 0 {
		s = s[:i]
	}
	nums := cockroachNumberRe.FindAllString(s, -1)
	if len(nums) == 0 {
		return nil
	}
	v, err := strconv.ParseFloat(strings.ReplaceAll(nums[len(nums)-1], ",", ""), 64)
	if err != nil {
		return nil
	}
	return &v
}

func durationMs(s string) *float64 {
	d, err := time.ParseDuration(strings.ReplaceAll(strings.TrimSpace(s), "µ", "u"))
	if err != nil {
		return nil
	}
	ms := float64(d) / float64(time.Millisecond)
	return &ms
}

// splitCockroachTable splits "name@index", where name may be schema qualified or quoted.
func splitCockroachTable(s string) (table, index string) {
	name, index, _ := strings.Cut(s, "@")
	parts := strings.Split(name, ".")
	return strings.Trim(parts[len(parts)-1], `"`), strings.Trim(index, `"`)
}

func cockroachSchema(s string) string {
	name, _, _ := strings.Cut(s, "@")
	parts := strings.Split(name, ".")
	if len(parts) < 2 {
		return ""
	}
	return strings.Trim(parts[len(parts)-2], `"`)
}
