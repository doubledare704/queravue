package mysql

import (
	"encoding/json"
	"flag"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// -update rewrites the golden files. With -tags integration it also captures
// the native plans again from the docker databases.
var update = flag.Bool("update", false, "rewrite explain golden files")

const explainDir = "testdata/explain"

func checkGolden(t *testing.T, name string, plan engine.Plan) {
	t.Helper()
	plan.Raw = ""
	got, err := json.MarshalIndent(plan, "", "  ")
	if err != nil {
		t.Fatal(err)
	}
	got = append(got, '\n')
	path := filepath.Join(explainDir, name+".golden.json")
	if *update {
		if err := os.WriteFile(path, got, 0o644); err != nil {
			t.Fatal(err)
		}
		return
	}
	want, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("read golden: %v (regenerate with -update)", err)
	}
	if string(got) != string(want) {
		t.Errorf("%s differs from its golden file; review and regenerate with -update\n got: %s", name, got)
	}
}

func parseNative(t *testing.T, raw string) engine.Plan {
	t.Helper()
	var (
		plan engine.Plan
		err  error
	)
	switch trimmed := strings.TrimSpace(raw); {
	case strings.HasPrefix(trimmed, "["):
		plan, err = parseTiDBJSON(raw)
	case strings.HasPrefix(trimmed, "{") && strings.Contains(trimmed, `"query_block"`):
		plan, err = parseLegacyJSON(raw)
	case strings.HasPrefix(trimmed, "{"):
		plan, err = parseMySQLJSON(raw)
	default:
		var ok bool
		if plan, ok = parseMySQLTree(raw); !ok {
			t.Fatal("no plan tree")
		}
	}
	if err != nil {
		t.Fatal(err)
	}
	return plan
}

func TestExplainGoldens(t *testing.T) {
	natives, err := filepath.Glob(filepath.Join(explainDir, "*.plan.*"))
	if err != nil || len(natives) == 0 {
		t.Fatalf("no captured plans in %s: %v", explainDir, err)
	}
	for _, path := range natives {
		name, _, _ := strings.Cut(filepath.Base(path), ".plan.")
		t.Run(name, func(t *testing.T) {
			raw, err := os.ReadFile(path)
			if err != nil {
				t.Fatal(err)
			}
			checkGolden(t, name, parseNative(t, string(raw)))
		})
	}
}

func TestParseMySQLJSONFlagsUnknownOperationsAsOther(t *testing.T) {
	plan, err := parseMySQLJSON(`{"operation": "Quantum scan on t", "estimated_rows": 5, "table_name": "t", "new_key": [1, 2], "inputs": [{"operation": "Sort: a", "actual_rows": 3, "actual_loops": 2, "actual_last_row_ms": 1.5}]}`)
	if err != nil {
		t.Fatal(err)
	}
	if plan.Root.Operation != engine.PlanOther || plan.Root.Object != "t" || len(plan.Root.Children) != 1 {
		t.Fatalf("root = %+v", plan.Root)
	}
	found := false
	for _, d := range plan.Root.Details {
		found = found || d.Key == "new_key" && d.Value == "1, 2"
	}
	if !found {
		t.Errorf("unknown key lost: %+v", plan.Root.Details)
	}
	if sort := plan.Root.Children[0]; sort.Operation != engine.PlanSort || *sort.ActualTotalMs != 1.5 {
		t.Errorf("sort = %+v", sort)
	}
	for _, bad := range []string{`not json`, `{}`, `[]`} {
		if _, err := parseMySQLJSON(bad); err == nil {
			t.Errorf("parseMySQLJSON(%q) did not fail", bad)
		}
	}
}

func TestParseLegacyJSONWrapsWritesAndSubqueries(t *testing.T) {
	plan, err := parseLegacyJSON(`{"query_block": {"select_id": 1, "table": {"update": 1, "table_name": "orders", "access_type": "index", "key": "PRIMARY", "rows": 20, "attached_condition": "orders.status = 'open'"},
		"subqueries": [{"expression_cache": {"query_block": {"select_id": 2, "table": {"table_name": "c", "access_type": "ALL", "rows": 4}}}}]}}`)
	if err != nil {
		t.Fatal(err)
	}
	if len(plan.Root.Children) != 2 {
		t.Fatalf("children = %+v", plan.Root.Children)
	}
	write := plan.Root.Children[0]
	if write.Operation != engine.PlanWrite || write.Label != "Update on orders" || len(write.Children) != 1 {
		t.Fatalf("write = %+v", write)
	}
	if scan := write.Children[0]; scan.Index != "PRIMARY" || scan.Details[len(scan.Details)-1].Key != "filter_columns" {
		t.Errorf("scan = %+v", scan)
	}
	if sub := plan.Root.Children[1]; sub.Label != "Subquery" || sub.Children[0].Operation != engine.PlanScan {
		t.Errorf("subquery = %+v", sub)
	}
	if _, err := parseLegacyJSON(`{"no": "block"}`); err == nil {
		t.Error("a plan without a query block was accepted")
	}
}

func TestParseTiDBJSONReadsTimesAndKeepsUnknownOperators(t *testing.T) {
	plan, err := parseTiDBJSON(`[{"id": "Sort_9", "estRows": "20.00", "actRows": "10", "executeInfo": "time:1.5ms, loops:2", "diskInfo": "0 Bytes",
		"subOperators": [{"id": "TableFullScan_47", "estRows": "10", "actRows": "8", "accessObject": "table:orders", "executeInfo": "time:900µs, loops:1"},
		{"id": "QuantumOp_3(Build)", "estRows": "N/A"}]}]`)
	if err != nil {
		t.Fatal(err)
	}
	root := plan.Root
	if root.Operation != engine.PlanSort || *root.ActualTotalMs != 1.5 || *root.ActualRows != 10 {
		t.Fatalf("root = %+v", root)
	}
	if scan := root.Children[0]; scan.Operation != engine.PlanScan || scan.Object != "orders" || *scan.ActualTotalMs != 0.9 {
		t.Errorf("scan = %+v", scan)
	}
	if other := root.Children[1]; other.Operation != engine.PlanOther || other.Label != "QuantumOp" || other.EstimatedRows != nil {
		t.Errorf("other = %+v", other)
	}
	for _, bad := range []string{`not json`, `[]`} {
		if _, err := parseTiDBJSON(bad); err == nil {
			t.Errorf("parseTiDBJSON(%q) did not fail", bad)
		}
	}
}

func TestParseMySQLTreeReadsCostsAndActuals(t *testing.T) {
	plan, ok := parseMySQLTree("-> Sort: o.total DESC  (actual time=5.8..5.96 rows=10000 loops=1)\n    -> Filter: (c.region = 'eu')  (cost=50.8 rows=50) (actual time=0.0113..0.0826 rows=250 loops=3)\n        -> Table scan on c  (cost=50.8 rows=500)\n")
	if !ok {
		t.Fatal("no tree")
	}
	filter := plan.Root.Children[0]
	if plan.Root.Operation != engine.PlanSort || *plan.Root.ActualRows != 10000 || *filter.ActualLoops != 3 || *filter.EstimatedRows != 50 {
		t.Fatalf("plan = %+v", plan.Root)
	}
	if scan := filter.Children[0]; scan.Object != "c" || scan.Operation != engine.PlanScan || scan.Details[len(scan.Details)-1].Value != "region" {
		t.Errorf("scan = %+v", scan)
	}
	if _, ok := parseMySQLTree("nothing here"); ok {
		t.Error("garbage parsed as a tree")
	}
}
