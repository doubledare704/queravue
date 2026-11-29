package postgres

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

func goldenJSON(t *testing.T, plan engine.Plan) []byte {
	t.Helper()
	plan.Raw = ""
	out, err := json.MarshalIndent(plan, "", "  ")
	if err != nil {
		t.Fatal(err)
	}
	return append(out, '\n')
}

func checkGolden(t *testing.T, name string, plan engine.Plan) {
	t.Helper()
	path := filepath.Join(explainDir, name+".golden.json")
	got := goldenJSON(t, plan)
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

func parseNative(t *testing.T, path, raw string) engine.Plan {
	t.Helper()
	if !strings.HasSuffix(path, ".json") {
		return parseCockroachPlan(strings.Split(strings.TrimSuffix(raw, "\n"), "\n"))
	}
	plan, err := parsePlanJSON(raw)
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
		base := filepath.Base(path)
		name, _, _ := strings.Cut(base, ".plan.")
		t.Run(name, func(t *testing.T) {
			raw, err := os.ReadFile(path)
			if err != nil {
				t.Fatal(err)
			}
			plan := parseNative(t, path, string(raw))
			checkGolden(t, name, plan)
		})
	}
}

func TestParseCockroachPlanWithoutATree(t *testing.T) {
	plan := parseCockroachPlan([]string{"distribution: local", "vectorized: true"})
	if plan.Root.Operation != engine.PlanOther || len(plan.Warnings) != 1 || plan.Root.ID == "" {
		t.Errorf("plan = %+v", plan)
	}
}

func TestParseCockroachPlanKeepsUnknownNodes(t *testing.T) {
	plan := parseCockroachPlan([]string{
		"• render",
		"│ columns: (a)",
		"│",
		"└── • quantum scan",
		"      estimated row count: 1,200 - 3,400 (10% of the table)",
		"      table: s.t@t_pkey",
		"      spans: [/1 - /2]",
		"      execution time: 2ms",
		"      parallel",
	})
	scan := plan.Root.Children[0]
	if scan.Operation != engine.PlanOther || scan.Label != "quantum scan" {
		t.Fatalf("scan = %+v", scan)
	}
	if scan.EstimatedRows == nil || *scan.EstimatedRows != 3400 || scan.Object != "t" || scan.Index != "t_pkey" {
		t.Errorf("figures not read: %+v", scan)
	}
	if scan.ActualTotalMs == nil || *scan.ActualTotalMs != 2 {
		t.Errorf("time = %v", scan.ActualTotalMs)
	}
	var schema, parallel bool
	for _, d := range scan.Details {
		schema = schema || d.Key == "schema" && d.Value == "s"
		parallel = parallel || d.Key == "parallel"
	}
	if !schema || !parallel {
		t.Errorf("details = %+v", scan.Details)
	}
}

func TestParsePlanJSONKeepsUnknownKeysAndRejectsGarbage(t *testing.T) {
	plan, err := parsePlanJSON(`[{"Plan": {"Node Type": "Quantum Scan", "Relation Name": "t", "Plan Rows": 3, "Brand New Key": ["a", "b"], "Plans": [
		{"Node Type": "Sort", "Sort Space Type": "Disk"}]}, "Planning Time": 0.5}]`)
	if err != nil {
		t.Fatal(err)
	}
	if plan.Root.Operation != engine.PlanOther || plan.Root.Label != "Quantum Scan" || plan.PlanningMs == nil {
		t.Fatalf("root = %+v", plan.Root)
	}
	found := false
	for _, d := range plan.Root.Details {
		found = found || d.Key == "brand_new_key" && d.Value == "a, b"
	}
	if !found {
		t.Errorf("unknown key lost: %+v", plan.Root.Details)
	}
	if sort := plan.Root.Children[0]; sort.Operation != engine.PlanSort || sort.Details[len(sort.Details)-1].Key != "spilled_to_disk" {
		t.Errorf("sort = %+v", sort)
	}
	for _, bad := range []string{`not json`, `[]`, `[{"Plan": 3}]`} {
		if _, err := parsePlanJSON(bad); err == nil {
			t.Errorf("parsePlanJSON(%q) did not fail", bad)
		}
	}
}
