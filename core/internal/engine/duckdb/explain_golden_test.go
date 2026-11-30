package duckdb

import (
	"encoding/json"
	"flag"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// -update rewrites the golden files. With -tags duckdb it also captures the
// native plans again from an in-memory database.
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

func parseCaptured(name, raw string) (engine.Plan, error) {
	if strings.HasSuffix(name, "_analyze") {
		return parseAnalyzeJSON(raw)
	}
	return parseEstimateJSON(raw)
}

func TestExplainGoldens(t *testing.T) {
	natives, err := filepath.Glob(filepath.Join(explainDir, "*.plan.json"))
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
			plan, err := parseCaptured(name, string(raw))
			if err != nil {
				t.Fatal(err)
			}
			checkGolden(t, name, plan)
		})
	}
}

func TestParseAnalyzeJSONMakesTimesInclusiveAndReadsVersion1Keys(t *testing.T) {
	plan, err := parseAnalyzeJSON(`{"latency": 0.5, "children": [{"operator_name": "EXPLAIN_ANALYZE", "children": [
		{"operator_name": "HASH_JOIN", "operator_timing": 0.002, "operator_cardinality": 10, "children": [
			{"operator_name": "TABLE_SCAN", "operator_timing": 0.003, "operator_cardinality": 100, "operator_rows_scanned": 1000,
			 "extra_info": {"Table": "t", "Filters": ["a=1", "b>2"], "Estimated Cardinality": "~1,000"}}]}]}]}`)
	if err != nil {
		t.Fatal(err)
	}
	join := plan.Root
	if join.Operation != engine.PlanJoin || join.ActualTotalMs == nil || *join.ActualTotalMs != 5 || plan.ExecutionMs == nil || *plan.ExecutionMs != 500 {
		t.Fatalf("root = %+v, execution = %v", join, plan.ExecutionMs)
	}
	scan := join.Children[0]
	if scan.Operation != engine.PlanScan || scan.Object != "t" || *scan.ActualRows != 100 || *scan.EstimatedRows != 1000 {
		t.Fatalf("scan = %+v", scan)
	}
	details := map[string]string{}
	for _, d := range scan.Details {
		details[d.Key] = d.Value
	}
	if details["filter"] != "a=1 AND b>2" || details["filter_columns"] != "a,b" || details["rows_scanned"] != "1000" {
		t.Errorf("details = %+v", scan.Details)
	}
}

func TestParseEstimateJSONKeepsUnknownOperatorsAndRejectsGarbage(t *testing.T) {
	plan, err := parseEstimateJSON(`[{"name": "QUANTUM_MERGE", "extra_info": {"Brand New": "x"}}, {"name": "UNION"}]`)
	if err != nil {
		t.Fatal(err)
	}
	if plan.Root.Label != "QUERY" || plan.Root.Children[0].Operation != engine.PlanOther || plan.Root.Children[0].Details[0].Key != "brand_new" {
		t.Errorf("plan = %+v", plan.Root)
	}
	for _, bad := range []string{`not json`, `[]`, `{}`} {
		if _, err := parseEstimateJSON(bad); err == nil {
			t.Errorf("parseEstimateJSON(%q) did not fail", bad)
		}
	}
	if _, err := parseAnalyzeJSON(`{"operator": []}`); err == nil {
		t.Error("an analysed plan without operators was read")
	}
}
