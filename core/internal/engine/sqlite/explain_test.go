package sqlite

import (
	"context"
	"encoding/json"
	"flag"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

// -update captures the native plans again from a scratch database and rewrites the goldens.
var update = flag.Bool("update", false, "rewrite explain golden files")

const explainDir = "testdata/explain"

var explainFixture = []string{
	`CREATE TABLE items (id INTEGER PRIMARY KEY, val INTEGER NOT NULL, label TEXT NOT NULL)`,
	`CREATE INDEX items_val ON items (val)`,
	`CREATE TABLE orders (id INTEGER PRIMARY KEY, item_id INTEGER NOT NULL, n INTEGER NOT NULL)`,
	`WITH RECURSIVE c(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM c WHERE i < 12000)
	 INSERT INTO items SELECT i, i, 'item ' || i FROM c`,
	`WITH RECURSIVE c(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM c WHERE i < 12000)
	 INSERT INTO orders SELECT i, 1 + i % 12000, i % 97 FROM c`,
	`ANALYZE`,
}

var explainCases = []struct{ name, sql string }{
	{"scan", `SELECT * FROM items WHERE label = 'item 5'`},
	{"index_search", `SELECT * FROM items WHERE val = 5`},
	{"primary_key", `SELECT * FROM items WHERE id = 5`},
	{"covering_index", `SELECT val FROM items WHERE val > 100`},
	{"order_by", `SELECT * FROM items ORDER BY label`},
	{"group_by", `SELECT label, count(*) FROM items GROUP BY label`},
	{"join", `SELECT i.id, o.n FROM items i JOIN orders o ON o.item_id = i.id WHERE i.label LIKE 'item 1%'`},
	{"subquery", `SELECT * FROM items WHERE val IN (SELECT n FROM orders)`},
	{"union", `SELECT id FROM items UNION SELECT id FROM orders`},
}

func openFixture(t *testing.T) (engine.Conn, engine.Executor) {
	t.Helper()
	c, err := connect(t, map[string]string{ParamPath: filepath.Join(t.TempDir(), "explain.db"), ParamCreateIfMissing: "true"})
	if err != nil {
		t.Fatal(err)
	}
	ex, _ := engine.As[engine.Executor](c)
	for _, stmt := range explainFixture {
		if _, err := ex.Execute(context.Background(), engine.Statement{SQL: stmt}, &collectSink{}); err != nil {
			t.Fatalf("%s: %v", stmt, err)
		}
	}
	return c, ex
}

func explainSQL(t *testing.T, c engine.Conn, sql string) (engine.Plan, error) {
	t.Helper()
	ex, _ := engine.As[engine.Explainer](c)
	return ex.Explain(context.Background(), engine.ExplainRequest{SQL: &engine.SQLExplainTarget{Text: sql}, Mode: engine.ExplainEstimate})
}

func TestExplainGoldens(t *testing.T) {
	if *update {
		c, _ := openFixture(t)
		for _, tc := range explainCases {
			plan, err := explainSQL(t, c, tc.sql)
			if err != nil {
				t.Fatalf("%s: %v", tc.name, err)
			}
			if err := os.WriteFile(filepath.Join(explainDir, "sqlite_"+tc.name+".plan.txt"), []byte(plan.Raw), 0o644); err != nil {
				t.Fatal(err)
			}
		}
	}
	for _, tc := range explainCases {
		t.Run(tc.name, func(t *testing.T) {
			raw, err := os.ReadFile(filepath.Join(explainDir, "sqlite_"+tc.name+".plan.txt"))
			if err != nil {
				t.Fatalf("read capture: %v (regenerate with -update)", err)
			}
			plan := queryPlan(parseSteps(t, string(raw)))
			plan.Raw = ""
			got, err := json.MarshalIndent(plan, "", "  ")
			if err != nil {
				t.Fatal(err)
			}
			got = append(got, '\n')
			golden := filepath.Join(explainDir, "sqlite_"+tc.name+".golden.json")
			if *update {
				if err := os.WriteFile(golden, got, 0o644); err != nil {
					t.Fatal(err)
				}
				return
			}
			want, err := os.ReadFile(golden)
			if err != nil {
				t.Fatalf("read golden: %v (regenerate with -update)", err)
			}
			if string(got) != string(want) {
				t.Errorf("%s differs from its golden file; review and regenerate with -update\n got: %s", tc.name, got)
			}
		})
	}
}

func parseSteps(t *testing.T, raw string) []queryPlanStep {
	t.Helper()
	var steps []queryPlanStep
	for _, line := range strings.Split(strings.TrimSpace(raw), "\n") {
		parts := strings.SplitN(line, "|", 3)
		if len(parts) != 3 {
			t.Fatalf("bad capture line %q", line)
		}
		var s queryPlanStep
		s.detail = parts[2]
		for i, dst := range []*int{&s.id, &s.parent} {
			n := 0
			for _, ch := range parts[i] {
				n = n*10 + int(ch-'0')
			}
			*dst = n
		}
		steps = append(steps, s)
	}
	return steps
}

func TestExplainOperations(t *testing.T) {
	tests := []struct {
		detail string
		op     engine.PlanOperation
		object string
		index  string
	}{
		{"SCAN items", engine.PlanScan, "items", ""},
		{"SCAN TABLE items", engine.PlanScan, "items", ""},
		{"SCAN items AS i", engine.PlanScan, "items", ""},
		{"SEARCH items USING INDEX items_val (val=?)", engine.PlanIndexScan, "items", "items_val"},
		{"SCAN items USING COVERING INDEX items_val", engine.PlanIndexOnlyScan, "items", "items_val"},
		{"SEARCH items USING INTEGER PRIMARY KEY (rowid=?)", engine.PlanIndexScan, "items", "INTEGER PRIMARY KEY"},
		{"SEARCH o USING AUTOMATIC COVERING INDEX (item_id=?)", engine.PlanIndexOnlyScan, "o", "AUTOMATIC COVERING INDEX"},
		{"USE TEMP B-TREE FOR ORDER BY", engine.PlanSort, "", ""},
		{"USE TEMP B-TREE FOR GROUP BY", engine.PlanAggregate, "", ""},
		{"USE TEMP B-TREE FOR DISTINCT", engine.PlanAggregate, "", ""},
		{"CO-ROUTINE sub", engine.PlanMaterialize, "", ""},
		{"COMPOUND QUERY", engine.PlanUnion, "", ""},
		{"SCAN CONSTANT ROW", engine.PlanOther, "", ""},
		{"SOMETHING NEW", engine.PlanOther, "", ""},
	}
	for _, tt := range tests {
		n := planStepNode(tt.detail)
		if n.Operation != tt.op || n.Object != tt.object || n.Index != tt.index {
			t.Errorf("%q = op %d object %q index %q, want %d %q %q", tt.detail, n.Operation, n.Object, n.Index, tt.op, tt.object, tt.index)
		}
	}
}

func TestExplainDoesNotRunTheStatement(t *testing.T) {
	c, ex := openFixture(t)
	count := func() int64 {
		sink := &collectSink{}
		if _, err := ex.Execute(context.Background(), engine.Statement{SQL: "SELECT count(*) FROM items"}, sink); err != nil {
			t.Fatal(err)
		}
		return sink.rows[0][0].Int
	}
	before := count()
	for _, sql := range []string{"DELETE FROM items", "UPDATE items SET val = 0", "DROP TABLE items"} {
		if _, err := explainSQL(t, c, sql); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	if after := count(); after != before {
		t.Errorf("rows %d, was %d", after, before)
	}
}

func TestExplainRefusesAnalyzeAndMongo(t *testing.T) {
	c, _ := openFixture(t)
	ex, _ := engine.As[engine.Explainer](c)
	if got := ex.ExplainOptions(); len(got.Modes) != 1 || got.Modes[0] != engine.ExplainEstimate || got.AnalyzeWrites {
		t.Errorf("options = %+v", got)
	}
	for _, req := range []engine.ExplainRequest{
		{SQL: &engine.SQLExplainTarget{Text: "SELECT 1"}, Mode: engine.ExplainAnalyze},
		{Mongo: &engine.MongoExplainTarget{Collection: "c", Command: "find"}, Mode: engine.ExplainEstimate},
	} {
		if _, err := ex.Explain(context.Background(), req); engine.KindOf(err) != engine.KindUnsupported {
			t.Errorf("request %+v: err = %v", req, err)
		}
	}
	if _, err := explainSQL(t, c, "  -- tune\n pragma cache_size = 1"); engine.KindOf(err) != engine.KindUnsupported {
		t.Errorf("pragma: %v", err)
	}
	if _, err := explainSQL(t, c, "SELEC 1"); engine.KindOf(err) != engine.KindSQL {
		t.Errorf("syntax error: %v", err)
	}
}

func TestExplainFlagsALargeScan(t *testing.T) {
	c, _ := openFixture(t)
	plan, err := explainSQL(t, c, "SELECT * FROM items WHERE label = 'item 5'")
	if err != nil {
		t.Fatal(err)
	}
	stats, _ := engine.As[engine.StatsProvider](c)
	indexes, _ := engine.As[engine.IndexManager](c)
	result := explain.Analyze(context.Background(), plan, explain.Lookups{Stats: stats, Indexes: indexes})
	found := false
	for _, f := range result.Findings {
		found = found || f.Kind == explain.FullScanLarge
	}
	if !found {
		t.Errorf("findings = %+v", result.Findings)
	}
	indexed, err := explainSQL(t, c, "SELECT * FROM items WHERE val = 5")
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range explain.Analyze(context.Background(), indexed, explain.Lookups{Stats: stats, Indexes: indexes}).Findings {
		if f.Kind == explain.FullScanLarge {
			t.Errorf("an index search was flagged: %+v", f)
		}
	}
}
