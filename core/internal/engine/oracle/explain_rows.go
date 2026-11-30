package oracle

import (
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

// planRow is one PLAN_TABLE row; nil means NULL.
type planRow struct {
	ID               int      `json:"id"`
	ParentID         *int     `json:"parent_id,omitempty"`
	Operation        string   `json:"operation"`
	Options          string   `json:"options,omitempty"`
	ObjectOwner      string   `json:"object_owner,omitempty"`
	ObjectName       string   `json:"object_name,omitempty"`
	ObjectType       string   `json:"object_type,omitempty"`
	ObjectAlias      string   `json:"object_alias,omitempty"`
	Cost             *float64 `json:"cost,omitempty"`
	Cardinality      *float64 `json:"cardinality,omitempty"`
	Bytes            *float64 `json:"bytes,omitempty"`
	CPUCost          *float64 `json:"cpu_cost,omitempty"`
	IOCost           *float64 `json:"io_cost,omitempty"`
	Time             *float64 `json:"time,omitempty"`
	AccessPredicates string   `json:"access_predicates,omitempty"`
	FilterPredicates string   `json:"filter_predicates,omitempty"`
	PartitionStart   string   `json:"partition_start,omitempty"`
	PartitionStop    string   `json:"partition_stop,omitempty"`
	Distribution     string   `json:"distribution,omitempty"`
	QueryBlock       string   `json:"qblock_name,omitempty"`
}

// planFromRows builds the tree from PLAN_TABLE rows ordered by id. raw is the
// DBMS_XPLAN text shown on the Raw tab.
func planFromRows(rows []planRow, raw string) (engine.Plan, bool) {
	if len(rows) == 0 {
		return engine.Plan{}, false
	}
	byParent := map[int][]planRow{}
	for _, r := range rows[1:] {
		if r.ParentID != nil {
			byParent[*r.ParentID] = append(byParent[*r.ParentID], r)
		}
	}
	var build func(r planRow, parent *planRow) engine.PlanNode
	build = func(r planRow, parent *planRow) engine.PlanNode {
		n := rowNode(r, parent)
		for _, child := range byParent[r.ID] {
			n.Children = append(n.Children, build(child, &r))
		}
		return n
	}
	plan := engine.Plan{Root: build(rows[0], nil), Mode: engine.ExplainEstimate, Raw: raw, RawFormat: engine.PlanRawText}
	explain.PushFilterColumnsToScans(&plan.Root)
	return plan, true
}

func rowNode(r planRow, parent *planRow) engine.PlanNode {
	n := engine.PlanNode{
		ID:                 strconv.Itoa(r.ID),
		Operation:          operationOf(r, parent),
		Label:              strings.TrimSpace(r.Operation + " " + r.Options),
		EstimatedRows:      r.Cardinality,
		EstimatedTotalCost: r.Cost,
	}
	switch n.Operation {
	case engine.PlanIndexScan, engine.PlanIndexOnlyScan:
		n.Index = r.ObjectName
	default:
		n.Object = r.ObjectName
	}
	if r.ObjectOwner != "" {
		n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSchema, Label: "Owner", Value: r.ObjectOwner})
	}
	n.Details = append(n.Details, explain.FilterDetails(r.FilterPredicates, explain.FilterColumns)...)
	for _, d := range []struct{ key, label, value string }{
		{"access", "Access", r.AccessPredicates},
		{"object_type", "Object type", r.ObjectType},
		{"object_alias", "Alias", r.ObjectAlias},
		{"bytes", "Bytes", number(r.Bytes)},
		{"cpu_cost", "CPU cost", number(r.CPUCost)},
		{"io_cost", "I/O cost", number(r.IOCost)},
		{"time_seconds", "Time (s)", number(r.Time)},
		{"partition_start", "Partition start", r.PartitionStart},
		{"partition_stop", "Partition stop", r.PartitionStop},
		{"distribution", "Distribution", r.Distribution},
		{"query_block", "Query block", r.QueryBlock},
	} {
		if d.value != "" {
			n.Details = append(n.Details, engine.StatEntry{Key: d.key, Label: d.label, Value: d.value})
		}
	}
	return n
}

func number(v *float64) string {
	if v == nil {
		return ""
	}
	return strconv.FormatFloat(*v, 'f', -1, 64)
}

func operationOf(r planRow, parent *planRow) engine.PlanOperation {
	op := r.Operation
	switch {
	case op == "TABLE ACCESS" && strings.Contains(r.Options, "ROWID"):
		return engine.PlanLookup
	case op == "TABLE ACCESS", op == "MAT_VIEW ACCESS", op == "EXTERNAL TABLE ACCESS":
		return engine.PlanScan
	case op == "INDEX" || strings.HasPrefix(op, "BITMAP INDEX"):
		if parent != nil && parent.Operation == "TABLE ACCESS" && strings.Contains(parent.Options, "ROWID") {
			return engine.PlanIndexScan
		}
		return engine.PlanIndexOnlyScan
	case op == "HASH JOIN", op == "NESTED LOOPS", op == "MERGE JOIN":
		return engine.PlanJoin
	case op == "SORT" && (strings.Contains(r.Options, "GROUP BY") || r.Options == "AGGREGATE" || r.Options == "UNIQUE"),
		op == "HASH" && (strings.Contains(r.Options, "GROUP BY") || r.Options == "UNIQUE"), op == "WINDOW":
		return engine.PlanAggregate
	case op == "SORT", op == "BUFFER" && r.Options == "SORT":
		return engine.PlanSort
	case op == "FILTER":
		return engine.PlanFilter
	case op == "COUNT" && r.Options == "STOPKEY", strings.HasSuffix(op, "STOPKEY"):
		return engine.PlanLimit
	case strings.HasPrefix(op, "UNION"), op == "CONCATENATION":
		return engine.PlanUnion
	case op == "TEMP TABLE TRANSFORMATION", op == "LOAD AS SELECT":
		return engine.PlanMaterialize
	case strings.HasPrefix(op, "PX "):
		return engine.PlanExchange
	case op == "INSERT", op == "UPDATE", op == "DELETE", op == "MERGE", op == "LOAD TABLE CONVENTIONAL":
		return engine.PlanWrite
	default:
		return engine.PlanOther
	}
}
