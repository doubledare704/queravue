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

func (c *Conn) tidbPlan(ctx context.Context, conn *sql.Conn, stmt string, analyze bool) (engine.Plan, error) {
	prefix := "EXPLAIN FORMAT='tidb_json' "
	if analyze {
		prefix = "EXPLAIN ANALYZE FORMAT='tidb_json' "
	}
	raw, err := c.queryText(ctx, conn, prefix+stmt)
	if err != nil {
		return engine.Plan{}, err
	}
	plan, err := parseTiDBJSON(raw)
	if err != nil {
		return engine.Plan{}, c.readError(err.Error(), err)
	}
	return c.withCurrentDatabase(ctx, conn, plan), nil
}

var (
	tidbSuffixRe    = regexp.MustCompile(`_\d+(\(.*\))?$`)
	tidbTimeRe      = regexp.MustCompile(`^time:\s*([\d.]+)\s*(ns|µs|us|ms|s)\b`)
	tidbAccessIdxRe = regexp.MustCompile(`index:([^(,\s]+)`)
	tidbAccessTblRe = regexp.MustCompile(`table:([^,\s]+)`)
)

func parseTiDBJSON(raw string) (engine.Plan, error) {
	var roots []map[string]any
	if err := json.Unmarshal([]byte(raw), &roots); err != nil {
		return engine.Plan{}, fmt.Errorf("decode plan: %w", err)
	}
	if len(roots) == 0 {
		return engine.Plan{}, errors.New("the server returned no plan")
	}
	plan := engine.Plan{Root: tidbNode(roots[0]), Raw: raw, RawFormat: engine.PlanRawJSON}
	plan.ExecutionMs = plan.Root.ActualTotalMs
	explain.PushFilterColumnsToScans(&plan.Root)
	explain.AssignIDs(&plan)
	return plan, nil
}

func tidbNode(m map[string]any) engine.PlanNode {
	id := explain.Text(m, "id")
	name := tidbSuffixRe.ReplaceAllString(id, "")
	info := explain.Text(m, "operatorInfo")
	execute := explain.Text(m, "executeInfo")
	n := engine.PlanNode{
		Operation:     tidbOperation(name),
		Label:         name,
		EstimatedRows: tidbNumber(explain.Text(m, "estRows")),
		ActualRows:    tidbNumber(explain.Text(m, "actRows")),
		ActualTotalMs: tidbTime(execute),
	}
	if n.ActualRows != nil {
		one := 1.0
		n.ActualLoops = &one
	}
	if access := explain.Text(m, "accessObject"); access != "" {
		if t := tidbAccessTblRe.FindStringSubmatch(access); t != nil {
			n.Object = t[1]
		}
		if i := tidbAccessIdxRe.FindStringSubmatch(access); i != nil {
			n.Index = i[1]
		}
		n.Details = append(n.Details, engine.StatEntry{Key: "access_object", Label: "Access object", Value: access})
	}
	if task := explain.Text(m, "taskType"); task != "" {
		n.Details = append(n.Details, engine.StatEntry{Key: "task", Label: "Task", Value: task})
	}
	if name == "Selection" && info != "" {
		n.Details = append(n.Details, explain.FilterDetails(info, explain.FilterColumns)...)
	} else if info != "" {
		n.Details = append(n.Details, engine.StatEntry{Key: "operator_info", Label: "Operator info", Value: info})
	}
	for _, key := range [][2]string{{"executeInfo", "Execution info"}, {"memoryInfo", "Memory"}, {"diskInfo", "Disk"}} {
		if v := explain.Text(m, key[0]); v != "" && v != "N/A" {
			n.Details = append(n.Details, engine.StatEntry{Key: explain.Slug(key[1]), Label: key[1], Value: v})
		}
	}
	if disk := explain.Text(m, "diskInfo"); n.Operation == engine.PlanSort && disk != "" && disk != "N/A" {
		n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSpilledToDisk, Label: "Spilled to disk", Value: strconv.FormatBool(!strings.HasPrefix(disk, "0 "))})
	}
	subs, _ := m["subOperators"].([]any)
	for _, s := range subs {
		if sm, ok := s.(map[string]any); ok {
			n.Children = append(n.Children, tidbNode(sm))
		}
	}
	return n
}

func tidbOperation(name string) engine.PlanOperation {
	switch {
	case name == "TableFullScan" || name == "MemTableScan":
		return engine.PlanScan
	case strings.HasPrefix(name, "IndexRangeScan"), name == "IndexFullScan":
		return engine.PlanIndexScan
	case name == "TableRangeScan", name == "TableRowIDScan", strings.HasSuffix(name, "Point_Get"), strings.HasPrefix(name, "Point_Get"), strings.HasPrefix(name, "Batch_Point_Get"):
		return engine.PlanLookup
	case strings.Contains(name, "Join"), name == "Apply":
		return engine.PlanJoin
	case name == "Sort", name == "TopN":
		return engine.PlanSort
	case strings.HasSuffix(name, "Agg"), strings.HasPrefix(name, "Window"):
		return engine.PlanAggregate
	case name == "Selection":
		return engine.PlanFilter
	case name == "Limit":
		return engine.PlanLimit
	case name == "Union":
		return engine.PlanUnion
	case strings.HasSuffix(name, "Reader"), strings.HasSuffix(name, "LookUp"), name == "IndexMerge", strings.HasPrefix(name, "Exchange"):
		return engine.PlanExchange
	case name == "Insert", name == "Update", name == "Delete":
		return engine.PlanWrite
	case name == "CTEFullScan", name == "CTE", name == "Shuffle":
		return engine.PlanMaterialize
	}
	return engine.PlanOther
}

func tidbNumber(s string) *float64 {
	if s == "" || s == "N/A" {
		return nil
	}
	return parseFloat(s)
}

func tidbTime(executeInfo string) *float64 {
	m := tidbTimeRe.FindStringSubmatch(executeInfo)
	if m == nil {
		return nil
	}
	v, err := strconv.ParseFloat(m[1], 64)
	if err != nil {
		return nil
	}
	switch m[2] {
	case "ns":
		v /= 1e6
	case "µs", "us":
		v /= 1e3
	case "s":
		v *= 1e3
	}
	return &v
}
