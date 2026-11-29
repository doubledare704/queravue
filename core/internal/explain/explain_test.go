package explain_test

import (
	"context"
	"errors"
	"math"
	"reflect"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func num(v float64) *float64 { return &v }

type opt func(*engine.PlanNode)

func node(id string, op engine.PlanOperation, opts ...opt) engine.PlanNode {
	n := engine.PlanNode{ID: id, Operation: op, Label: id}
	for _, o := range opts {
		o(&n)
	}
	return n
}

func est(rows float64) opt    { return func(n *engine.PlanNode) { n.EstimatedRows = num(rows) } }
func cost(total float64) opt  { return func(n *engine.PlanNode) { n.EstimatedTotalCost = num(total) } }
func actual(rows float64) opt { return func(n *engine.PlanNode) { n.ActualRows = num(rows) } }
func took(ms, loops float64) opt {
	return func(n *engine.PlanNode) { n.ActualTotalMs, n.ActualLoops = num(ms), num(loops) }
}
func object(name string) opt            { return func(n *engine.PlanNode) { n.Object = name } }
func children(c ...engine.PlanNode) opt { return func(n *engine.PlanNode) { n.Children = c } }
func detail(k, v string) opt {
	return func(n *engine.PlanNode) { n.Details = append(n.Details, engine.StatEntry{Key: k, Value: v}) }
}

func near(got *float64, want float64) bool { return got != nil && math.Abs(*got-want) < 1e-9 }

func TestDeriveSelfTimeCountsLoops(t *testing.T) {
	plan := engine.Plan{Root: node("join", engine.PlanJoin, took(100, 1), children(
		node("outer", engine.PlanScan, took(10, 1)),
		node("inner", engine.PlanIndexScan, took(30, 2)),
	))}
	d := explain.Derive(plan)
	want := map[string]struct{ self, share float64 }{
		"join": {30, 0.3}, "outer": {10, 0.1}, "inner": {60, 0.6},
	}
	for id, w := range want {
		if !near(d[id].SelfMs, w.self) || !near(d[id].TimeShare, w.share) {
			t.Errorf("%s: self %v share %v, want %v", id, deref(d[id].SelfMs), deref(d[id].TimeShare), w)
		}
	}
}

func deref(p *float64) any {
	if p == nil {
		return nil
	}
	return *p
}

func TestDeriveSelfTimeNeverNegative(t *testing.T) {
	plan := engine.Plan{Root: node("parent", engine.PlanJoin, took(5, 1), children(node("child", engine.PlanScan, took(9, 1))))}
	d := explain.Derive(plan)
	if !near(d["parent"].SelfMs, 0) || !near(d["child"].TimeShare, 1) {
		t.Errorf("derived = %+v", d)
	}
}

func TestDeriveSharesCostWhenEstimated(t *testing.T) {
	plan := engine.Plan{Root: node("sort", engine.PlanSort, cost(100), children(node("scan", engine.PlanScan, cost(60))))}
	d := explain.Derive(plan)
	if d["sort"].SelfMs != nil || !near(d["sort"].TimeShare, 0.4) || !near(d["scan"].TimeShare, 0.6) {
		t.Errorf("derived = %+v", d)
	}
}

func TestDeriveSkipsNodesWithoutFigures(t *testing.T) {
	d := explain.Derive(engine.Plan{Root: node("bare", engine.PlanOther)})
	if f := d["bare"]; f.SelfMs != nil || f.TimeShare != nil || f.MisestimateFactor != nil {
		t.Errorf("figures = %+v", f)
	}
}

func TestDeriveMisestimateFactor(t *testing.T) {
	tests := []struct {
		name string
		n    engine.PlanNode
		want *float64
	}{
		{"underestimate", node("n", engine.PlanScan, est(100), actual(5000)), num(50)},
		{"overestimate", node("n", engine.PlanScan, est(5000), actual(100)), num(0.02)},
		{"both zero", node("n", engine.PlanScan, est(0), actual(0)), num(1)},
		{"zero estimate", node("n", engine.PlanScan, est(0), actual(500)), num(500)},
		{"zero actual", node("n", engine.PlanScan, est(1), actual(0)), num(1)},
		{"never executed", node("n", engine.PlanScan, est(1000), actual(0), took(0, 0)), nil},
		{"no actual", node("n", engine.PlanScan, est(1000)), nil},
		{"no estimate", node("n", engine.PlanScan, actual(10)), nil},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := explain.Derive(engine.Plan{Root: tt.n})["n"].MisestimateFactor
			if (tt.want == nil) != (got == nil) || tt.want != nil && !near(got, *tt.want) {
				t.Errorf("factor = %v, want %v", deref(got), deref(tt.want))
			}
		})
	}
}

func TestDeriveMeasuresEachTreeOnItsOwn(t *testing.T) {
	plan := engine.Plan{
		Root:   node("root", engine.PlanOther, took(10, 1)),
		Shards: []engine.ShardPlan{{Shard: "a", Root: node("shardA", engine.PlanScan, took(40, 1))}},
	}
	d := explain.Derive(plan)
	if !near(d["root"].TimeShare, 1) || !near(d["shardA"].TimeShare, 1) {
		t.Errorf("derived = %+v", d)
	}
}

type fakeStats struct {
	rows map[string]int64
	err  error
}

func (f fakeStats) TableStats(_ context.Context, _, _, table string) (engine.TableStats, error) {
	if f.err != nil {
		return engine.TableStats{}, f.err
	}
	st := engine.TableStats{}
	if n, ok := f.rows[table]; ok {
		st.EstimatedRows = &n
	}
	return st, nil
}

type fakeIndexes struct {
	leading map[string][]string
	err     error
}

func (f fakeIndexes) ListIndexes(_ context.Context, _, _, table string) ([]engine.IndexInfo, error) {
	if f.err != nil {
		return nil, f.err
	}
	var out []engine.IndexInfo
	for _, col := range f.leading[table] {
		out = append(out, engine.IndexInfo{Spec: engine.IndexSpec{Keys: []engine.IndexKey{{Name: col}}}})
	}
	return out, nil
}

func kinds(fs []explain.Finding) map[explain.FindingKind]string {
	out := map[explain.FindingKind]string{}
	for _, f := range fs {
		out[f.Kind] += f.NodeID + ","
	}
	return out
}

func analyze(plan engine.Plan, l explain.Lookups) []explain.Finding {
	return explain.Analyze(context.Background(), plan, l).Findings
}

func TestFindingHottestNode(t *testing.T) {
	analyzed := engine.Plan{Root: node("sort", engine.PlanSort, took(100, 1), children(node("scan", engine.PlanScan, took(90, 1))))}
	estimated := engine.Plan{Root: node("sort", engine.PlanSort, cost(100), children(node("scan", engine.PlanScan, cost(30))))}
	for name, plan := range map[string]engine.Plan{"analyzed": analyzed, "estimated": estimated} {
		got := kinds(analyze(plan, explain.Lookups{}))
		want := map[explain.FindingKind]string{explain.HottestNode: map[string]string{"analyzed": "scan,", "estimated": "sort,"}[name]}
		if !reflect.DeepEqual(got, want) {
			t.Errorf("%s: findings = %v, want %v", name, got, want)
		}
	}
}

func TestFindingFullScanLarge(t *testing.T) {
	tests := []struct {
		name  string
		scan  engine.PlanNode
		stats explain.Lookups
		want  bool
	}{
		{"stats say large", node("s", engine.PlanScan, object("t"), est(5)), explain.Lookups{Stats: fakeStats{rows: map[string]int64{"t": 10_001}}}, true},
		{"stats say small", node("s", engine.PlanScan, object("t"), est(50_000)), explain.Lookups{Stats: fakeStats{rows: map[string]int64{"t": 10_000}}}, false},
		{"falls back to the estimate", node("s", engine.PlanScan, object("t"), est(20_000)), explain.Lookups{}, true},
		{"stats say zero, meaning unknown", node("s", engine.PlanScan, object("t"), est(20_000)), explain.Lookups{Stats: fakeStats{rows: map[string]int64{"t": 0}}}, true},
		{"schema unknown skips stats", node("s", engine.PlanScan, object("t"), est(5), detail(explain.DetailSchemaUnknown, "true")), explain.Lookups{Stats: fakeStats{rows: map[string]int64{"t": 50_000}}}, false},
		{"stats fail", node("s", engine.PlanScan, object("t"), est(20_000)), explain.Lookups{Stats: fakeStats{err: errors.New("boom")}}, true},
		{"stats without a count", node("s", engine.PlanScan, object("t")), explain.Lookups{Stats: fakeStats{}}, false},
		{"index scan", node("s", engine.PlanIndexScan, object("t"), est(20_000)), explain.Lookups{}, false},
		{"no table", node("s", engine.PlanScan, est(20_000)), explain.Lookups{}, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, got := kinds(analyze(engine.Plan{Root: tt.scan}, tt.stats))[explain.FullScanLarge]
			if got != tt.want {
				t.Errorf("flagged = %v, want %v", got, tt.want)
			}
		})
	}
}

func TestFindingMisestimate(t *testing.T) {
	tests := []struct {
		name string
		n    engine.PlanNode
		want bool
	}{
		{"ten times under", node("n", engine.PlanScan, est(10), actual(100)), true},
		{"ten times over", node("n", engine.PlanScan, est(1000), actual(100)), true},
		{"nine times", node("n", engine.PlanScan, est(10), actual(99)), false},
		{"never executed", node("n", engine.PlanScan, est(5000), actual(0), took(0, 0)), false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, got := kinds(analyze(engine.Plan{Root: tt.n}, explain.Lookups{}))[explain.Misestimate]
			if got != tt.want {
				t.Errorf("flagged = %v, want %v", got, tt.want)
			}
		})
	}
}

func TestFindingSortSpill(t *testing.T) {
	tests := []struct {
		name string
		n    engine.PlanNode
		want bool
	}{
		{"spilled", node("n", engine.PlanSort, detail(explain.DetailSpilledToDisk, "true")), true},
		{"fit in memory", node("n", engine.PlanSort, detail(explain.DetailSpilledToDisk, "false"), actual(10)), false},
		{"many rows in memory", node("n", engine.PlanSort, actual(150_000)), true},
		{"small sort repeated many times", node("n", engine.PlanSort, actual(200), took(1, 1000)), false},
		{"many rows estimated", node("n", engine.PlanSort, est(200_000)), true},
		{"few rows", node("n", engine.PlanSort, est(1000)), false},
		{"not a sort", node("n", engine.PlanAggregate, detail(explain.DetailSpilledToDisk, "true")), false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, got := kinds(analyze(engine.Plan{Root: tt.n}, explain.Lookups{}))[explain.SortSpill]
			if got != tt.want {
				t.Errorf("flagged = %v, want %v", got, tt.want)
			}
		})
	}
}

func TestFindingNoIndexForFilter(t *testing.T) {
	scan := node("s", engine.PlanScan, object("t"), detail(explain.DetailFilterColumns, "Label,val"))
	tests := []struct {
		name string
		l    explain.Lookups
		n    engine.PlanNode
		want bool
	}{
		{"no index leads with a filter column", explain.Lookups{Indexes: fakeIndexes{leading: map[string][]string{"t": {"id", "other"}}}}, scan, true},
		{"an index leads with one", explain.Lookups{Indexes: fakeIndexes{leading: map[string][]string{"t": {"VAL"}}}}, scan, false},
		{"table without indexes", explain.Lookups{Indexes: fakeIndexes{}}, scan, true},
		{"lookup fails", explain.Lookups{Indexes: fakeIndexes{err: errors.New("boom")}}, scan, false},
		{"no index source", explain.Lookups{}, scan, false},
		{"schema unknown skips indexes", explain.Lookups{Indexes: fakeIndexes{}}, node("s", engine.PlanScan, object("t"), detail(explain.DetailFilterColumns, "a"), detail(explain.DetailSchemaUnknown, "true")), false},
		{"no filter", explain.Lookups{Indexes: fakeIndexes{}}, node("s", engine.PlanScan, object("t")), false},
		{"index scan", explain.Lookups{Indexes: fakeIndexes{}}, node("s", engine.PlanIndexScan, object("t"), detail(explain.DetailFilterColumns, "a")), false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, got := kinds(analyze(engine.Plan{Root: tt.n}, tt.l))[explain.NoIndexForFilter]
			if got != tt.want {
				t.Errorf("flagged = %v, want %v", got, tt.want)
			}
		})
	}
}

func TestFindingsLookTablesUpOnce(t *testing.T) {
	counting := &countingIndexes{}
	filter := detail(explain.DetailFilterColumns, "a")
	plan := engine.Plan{Root: node("j", engine.PlanJoin, children(
		node("s1", engine.PlanScan, object("t"), filter), node("s2", engine.PlanScan, object("t"), filter)))}
	analyze(plan, explain.Lookups{Indexes: counting})
	if counting.calls != 1 {
		t.Errorf("ListIndexes called %d times", counting.calls)
	}
}

type countingIndexes struct{ calls int }

func (c *countingIndexes) ListIndexes(context.Context, string, string, string) ([]engine.IndexInfo, error) {
	c.calls++
	return nil, nil
}

func TestAssignIDsKeepsUniqueAndFixesDuplicates(t *testing.T) {
	plan := engine.Plan{
		Root:     node("a", engine.PlanOther, children(node("", engine.PlanScan), node("a", engine.PlanScan))),
		Rejected: []engine.PlanNode{node("", engine.PlanScan)},
	}
	explain.AssignIDs(&plan)
	seen := map[string]bool{}
	for _, n := range []engine.PlanNode{plan.Root, plan.Root.Children[0], plan.Root.Children[1], plan.Rejected[0]} {
		if n.ID == "" || seen[n.ID] {
			t.Fatalf("ids not unique: %+v", plan)
		}
		seen[n.ID] = true
	}
	if plan.Root.ID != "a" {
		t.Errorf("root id changed to %q", plan.Root.ID)
	}
}

func TestBuildTree(t *testing.T) {
	line := func(depth int, label string) explain.Indented {
		return explain.Indented{Depth: depth, Node: engine.PlanNode{Label: label}}
	}
	root, ok := explain.BuildTree([]explain.Indented{line(0, "root"), line(2, "a"), line(4, "a1"), line(4, "a2"), line(2, "b"), line(6, "b1")})
	if !ok {
		t.Fatal("no tree")
	}
	var shape func(engine.PlanNode) string
	shape = func(n engine.PlanNode) string {
		s := n.Label
		if len(n.Children) > 0 {
			s += "("
			for i, c := range n.Children {
				if i > 0 {
					s += " "
				}
				s += shape(c)
			}
			s += ")"
		}
		return s
	}
	if got, want := shape(root), "root(a(a1 a2) b(b1))"; got != want {
		t.Errorf("tree = %s, want %s", got, want)
	}
	if _, ok := explain.BuildTree(nil); ok {
		t.Error("empty input gave a tree")
	}
}

func TestFilterColumns(t *testing.T) {
	tests := []struct{ expr, want string }{
		{`(label = 'item 5'::text)`, "label"},
		{`((status)::text = 'a b'::text)`, "status"},
		{`(t.val > 10) AND (t.label <> 'x')`, "val,label"},
		{`lower(name) = 'x' AND age IS NOT NULL`, "name,age"},
		{`"Created At" >= TIMESTAMP '2020-01-01' AND id = ANY ('{1,2}'::integer[])`, "Created At,id"},
		{`price::numeric(10,2) < $1`, "price"},
		{`a = 1 OR a = 2`, "a"},
		{`x::character varying = 'it''s'`, "x"},
		{``, ""},
	}
	for _, tt := range tests {
		got := ""
		for i, c := range explain.FilterColumns(tt.expr) {
			if i > 0 {
				got += ","
			}
			got += c
		}
		if got != tt.want {
			t.Errorf("FilterColumns(%q) = %q, want %q", tt.expr, got, tt.want)
		}
	}
}

func TestClassifySQL(t *testing.T) {
	tests := []struct {
		d    sqlsplit.Dialect
		sql  string
		want explain.StatementClass
	}{
		{sqlsplit.Postgres, `SELECT * FROM t`, explain.ClassRead},
		{sqlsplit.Postgres, `-- note` + "\n" + `select 1`, explain.ClassRead},
		{sqlsplit.Postgres, `WITH x AS (SELECT 1) SELECT * FROM x`, explain.ClassRead},
		{sqlsplit.Postgres, `WITH x AS (DELETE FROM t RETURNING *) SELECT * FROM x`, explain.ClassWrite},
		{sqlsplit.Postgres, `SELECT * INTO copy FROM t`, explain.ClassWrite},
		{sqlsplit.Postgres, `SELECT (SELECT 1) FROM t`, explain.ClassRead},
		{sqlsplit.Postgres, `UPDATE t SET a = 1`, explain.ClassWrite},
		{sqlsplit.Postgres, `delete from t`, explain.ClassWrite},
		{sqlsplit.Postgres, `INSERT INTO t VALUES (1)`, explain.ClassWrite},
		{sqlsplit.Postgres, `MERGE INTO t USING s ON true WHEN MATCHED THEN DELETE`, explain.ClassWrite},
		{sqlsplit.Postgres, `CREATE TABLE t (a int)`, explain.ClassDDL},
		{sqlsplit.Postgres, `DROP TABLE t`, explain.ClassDDL},
		{sqlsplit.Postgres, `TRUNCATE t`, explain.ClassDDL},
		{sqlsplit.Postgres, `CALL p()`, explain.ClassWrite},
		{sqlsplit.Postgres, ``, explain.ClassWrite},
		{sqlsplit.SQLite, `SELECT "update" FROM t`, explain.ClassRead},
	}
	for _, tt := range tests {
		if got := explain.ClassifySQL(tt.d, tt.sql); got != tt.want {
			t.Errorf("ClassifySQL(%q) = %v, want %v", tt.sql, got, tt.want)
		}
	}
}

func TestSingleStatement(t *testing.T) {
	tests := []struct {
		text, want string
		ok         bool
	}{
		{"  SELECT 1 ;  ", "SELECT 1", true},
		{"SELECT 'a;b'", "SELECT 'a;b'", true},
		{"SELECT 1; SELECT 2", "", false},
		{"  -- only a comment", "", false},
		{"", "", false},
	}
	for _, tt := range tests {
		got, err := explain.SingleStatement(sqlsplit.Postgres, tt.text)
		if (err == nil) != tt.ok || got != tt.want {
			t.Errorf("SingleStatement(%q) = %q, %v", tt.text, got, err)
		}
	}
}

func TestProtoRoundTrip(t *testing.T) {
	plan := engine.Plan{
		Root: node("root", engine.PlanSort, est(10), took(5, 1), detail("k", "v"), children(node("scan", engine.PlanScan, object("t"), actual(3)))),
		Mode: engine.ExplainAnalyze, ExecutionMs: num(5), Warnings: []string{"w"}, Raw: "{}", RawFormat: engine.PlanRawJSON,
		Rejected: []engine.PlanNode{node("r", engine.PlanOther)},
		Shards:   []engine.ShardPlan{{Shard: "s1", Root: node("sh", engine.PlanScan)}},
	}
	want := explain.Analyze(context.Background(), plan, explain.Lookups{})
	got := explain.FromProto(explain.ToProto(want))
	if !reflect.DeepEqual(got, want) {
		t.Errorf("round trip changed the result:\n got %+v\nwant %+v", got, want)
	}
}
