package explain

import (
	"context"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// FindingKind mirrors queravue.v1.PlanFindingKind.
type FindingKind int

// Finding kinds (ADR 0026 §3).
const (
	HottestNode FindingKind = iota + 1
	FullScanLarge
	Misestimate
	SortSpill
	NoIndexForFilter
)

// Thresholds from ADR 0026 §3; the sort threshold is the row count above
// which an in-memory sort is worth a hint.
const (
	LargeScanRows    = 10_000
	MisestimateRatio = 10
	LargeSortRows    = 100_000
)

// Finding is a hint on one node.
type Finding struct {
	NodeID  string
	Kind    FindingKind
	Message string
}

// Lookups supplies table metadata for findings. Either field may be nil, and
// a failing lookup only drops the findings that need it.
type Lookups struct {
	Stats    engine.StatsProvider
	Indexes  engine.IndexManager
	Database string
}

// Findings derives the hints of ADR 0026 §3. It never fails: missing figures
// and failed lookups drop the finding.
func Findings(ctx context.Context, p engine.Plan, d Derived, l Lookups) []Finding {
	var out []Finding
	if f, ok := hottest(p, d); ok {
		out = append(out, f)
	}
	meta := &tableMeta{ctx: ctx, lookups: l, rows: map[string]*int64{}, leading: map[string][]string{}}
	for _, root := range trees(&p) {
		Walk(root, func(n *engine.PlanNode) {
			out = append(out, nodeFindings(*n, d[n.ID], meta)...)
		})
	}
	return out
}

func hottest(p engine.Plan, d Derived) (Finding, bool) {
	var best *engine.PlanNode
	var bestShare float64
	roots := []*engine.PlanNode{&p.Root}
	for i := range p.Shards {
		roots = append(roots, &p.Shards[i].Root)
	}
	for _, root := range roots {
		Walk(root, func(n *engine.PlanNode) {
			if s := d[n.ID].TimeShare; s != nil && *s > bestShare {
				best, bestShare = n, *s
			}
		})
	}
	if best == nil {
		return Finding{}, false
	}
	what := "cost"
	if d[best.ID].SelfMs != nil {
		what = "time"
	}
	return Finding{NodeID: best.ID, Kind: HottestNode, Message: fmt.Sprintf("%s takes %.0f%% of the plan's %s", best.Label, bestShare*100, what)}, true
}

func nodeFindings(n engine.PlanNode, f Figures, meta *tableMeta) []Finding {
	var out []Finding
	add := func(k FindingKind, format string, args ...any) {
		out = append(out, Finding{NodeID: n.ID, Kind: k, Message: fmt.Sprintf(format, args...)})
	}
	if n.Operation == engine.PlanScan && n.Object != "" {
		if rows, ok := meta.tableRows(n); ok && rows > LargeScanRows {
			add(FullScanLarge, "full scan of %s, about %s rows", n.Object, groupDigits(rows))
		}
		if cols := filterColumns(n); len(cols) > 0 {
			if leading, ok := meta.leadingColumns(n); ok && !leadsAny(leading, cols) {
				add(NoIndexForFilter, "no index of %s starts with %s", n.Object, strings.Join(cols, ", "))
			}
		}
	}
	if x := f.MisestimateFactor; x != nil && (*x >= MisestimateRatio || *x <= 1.0/MisestimateRatio) {
		add(Misestimate, "estimated %s rows, got %s", formatRows(n.EstimatedRows), formatRows(n.ActualRows))
	}
	if n.Operation == engine.PlanSort {
		if v, _ := DetailValue(n, DetailSpilledToDisk); v == "true" {
			add(SortSpill, "the sort spilled to disk")
		} else if rows, ok := sortedRows(n); ok && rows > LargeSortRows {
			add(SortSpill, "the sort held about %s rows in memory", groupDigits(int64(rows)))
		}
	}
	return out
}

func schemaUnknown(n engine.PlanNode) bool {
	_, unknown := DetailValue(n, DetailSchemaUnknown)
	return unknown
}

// sortedRows is per execution: a sort holds one execution's rows at a time.
func sortedRows(n engine.PlanNode) (float64, bool) {
	if n.ActualRows != nil {
		return *n.ActualRows, true
	}
	if n.EstimatedRows != nil {
		return *n.EstimatedRows, true
	}
	return 0, false
}

func filterColumns(n engine.PlanNode) []string {
	v, ok := DetailValue(n, DetailFilterColumns)
	if !ok || v == "" {
		return nil
	}
	return strings.Split(v, ",")
}

func leadsAny(leading, cols []string) bool {
	for _, l := range leading {
		for _, c := range cols {
			if strings.EqualFold(l, c) {
				return true
			}
		}
	}
	return false
}

type tableMeta struct {
	ctx     context.Context
	lookups Lookups
	rows    map[string]*int64
	leading map[string][]string
}

func (m *tableMeta) key(n engine.PlanNode) (schema, table, key string) {
	schema, _ = DetailValue(n, DetailSchema)
	return schema, n.Object, schema + "\x00" + n.Object
}

func (m *tableMeta) tableRows(n engine.PlanNode) (int64, bool) {
	schema, table, key := m.key(n)
	rows, seen := m.rows[key]
	if !seen {
		if m.lookups.Stats != nil && !schemaUnknown(n) {
			if st, err := m.lookups.Stats.TableStats(m.ctx, m.lookups.Database, schema, table); err == nil {
				rows = st.EstimatedRows
			}
		}
		m.rows[key] = rows
	}
	if rows != nil && *rows > 0 {
		return *rows, true
	}
	if n.EstimatedRows != nil {
		return int64(*n.EstimatedRows), true
	}
	return 0, false
}

func (m *tableMeta) leadingColumns(n engine.PlanNode) ([]string, bool) {
	if m.lookups.Indexes == nil || schemaUnknown(n) {
		return nil, false
	}
	schema, table, key := m.key(n)
	if cols, seen := m.leading[key]; seen {
		return cols, cols != nil
	}
	infos, err := m.lookups.Indexes.ListIndexes(m.ctx, m.lookups.Database, schema, table)
	if err != nil {
		m.leading[key] = nil
		return nil, false
	}
	cols := []string{}
	for _, ix := range infos {
		if len(ix.Spec.Keys) > 0 && !ix.Spec.Keys[0].IsExpression {
			cols = append(cols, ix.Spec.Keys[0].Name)
		}
	}
	m.leading[key] = cols
	return cols, true
}

func formatRows(v *float64) string {
	if v == nil {
		return "?"
	}
	return groupDigits(int64(*v + 0.5))
}

func groupDigits(n int64) string {
	s := fmt.Sprint(n)
	neg := strings.HasPrefix(s, "-")
	s = strings.TrimPrefix(s, "-")
	for i := len(s) - 3; i > 0; i -= 3 {
		s = s[:i] + "," + s[i:]
	}
	if neg {
		return "-" + s
	}
	return s
}
