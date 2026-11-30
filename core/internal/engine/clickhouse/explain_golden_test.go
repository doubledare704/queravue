package clickhouse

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
// the native plans again from the docker database.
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
			plan, err := parsePlanJSON(string(raw))
			if err != nil {
				t.Fatal(err)
			}
			checkGolden(t, name, plan)
		})
	}
}

func TestParsePlanJSONMarksPrunedReadsAsIndexScans(t *testing.T) {
	plan, err := parsePlanJSON(`[{"Plan": {"Node Type": "QuantumStep", "Node Id": "Q_1", "Brand New": 3, "Plans": [
		{"Node Type": "ReadFromMergeTree", "Node Id": "R_0", "Description": "db.events", "Indexes": [
			{"Type": "PrimaryKey", "Keys": ["user_id"], "Condition": "true", "Initial Granules": 24, "Selected Granules": 24},
			{"Type": "Skip", "Name": "kind_idx", "Initial Parts": 1, "Selected Parts": 1, "Initial Granules": 24, "Selected Granules": 3}]},
		{"Node Type": "ReadFromMergeTree", "Node Id": "R_1", "Description": "db.users"}]}}]`)
	if err != nil {
		t.Fatal(err)
	}
	if plan.Root.Operation != engine.PlanOther || plan.Root.ID != "Q_1" || plan.Root.Details[0].Key != "brand_new" {
		t.Fatalf("root = %+v", plan.Root)
	}
	events, users := plan.Root.Children[0], plan.Root.Children[1]
	if events.Operation != engine.PlanIndexScan || events.Index != "kind_idx" || events.Object != "events" {
		t.Errorf("events = %+v", events)
	}
	if users.Operation != engine.PlanScan || users.Object != "users" {
		t.Errorf("users = %+v", users)
	}
	applyTableRows(&plan.Root, []tableRead{{database: "db", table: "events", rows: 300}, {database: "db", table: "missing", rows: 1}})
	if events.EstimatedRows != nil || plan.Root.Children[0].EstimatedRows == nil || *plan.Root.Children[0].EstimatedRows != 300 {
		t.Errorf("rows not applied: %+v", plan.Root.Children[0])
	}
	for _, bad := range []string{`not json`, `[]`, `[{"Plan": 3}]`} {
		if _, err := parsePlanJSON(bad); err == nil {
			t.Errorf("parsePlanJSON(%q) did not fail", bad)
		}
	}
}

func TestApplyTableRowsSkipsTablesReadTwice(t *testing.T) {
	plan, err := parsePlanJSON(`[{"Plan": {"Node Type": "Union", "Plans": [
		{"Node Type": "ReadFromMergeTree", "Description": "db.t"}, {"Node Type": "ReadFromMergeTree", "Description": "db.t"}]}}]`)
	if err != nil {
		t.Fatal(err)
	}
	applyTableRows(&plan.Root, []tableRead{{database: "db", table: "t", rows: 10}})
	for _, c := range plan.Root.Children {
		if c.EstimatedRows != nil {
			t.Errorf("summed rows applied to one read: %+v", c)
		}
	}
}
