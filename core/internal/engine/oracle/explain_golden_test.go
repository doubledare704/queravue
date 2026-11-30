package oracle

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
// the PLAN_TABLE rows again from the docker database.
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

func planFromCapture(t *testing.T, raw []byte) engine.Plan {
	t.Helper()
	var rows []planRow
	if err := json.Unmarshal(raw, &rows); err != nil {
		t.Fatal(err)
	}
	plan, ok := planFromRows(rows, "")
	if !ok {
		t.Fatal("no plan rows")
	}
	return plan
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
			checkGolden(t, name, planFromCapture(t, raw))
		})
	}
}

func TestPlanFromRowsTellsIndexLookupsFromIndexOnlyReads(t *testing.T) {
	plan := planFromCapture(t, []byte(`[
		{"id": 0, "operation": "SELECT STATEMENT", "cost": 9},
		{"id": 1, "parent_id": 0, "operation": "NESTED LOOPS"},
		{"id": 2, "parent_id": 1, "operation": "TABLE ACCESS", "options": "BY INDEX ROWID BATCHED", "object_owner": "S", "object_name": "T"},
		{"id": 3, "parent_id": 2, "operation": "INDEX", "options": "RANGE SCAN", "object_name": "T_IX", "access_predicates": "\"A\"=1"},
		{"id": 4, "parent_id": 1, "operation": "INDEX", "options": "FAST FULL SCAN", "object_name": "U_IX"},
		{"id": 5, "parent_id": 1, "operation": "QUANTUM LEAP", "filter_predicates": "\"B\">2"}]`))
	join := plan.Root.Children[0]
	lookup, covering, unknown := join.Children[0], join.Children[1], join.Children[2]
	if join.Operation != engine.PlanJoin || lookup.Operation != engine.PlanLookup || lookup.Object != "T" {
		t.Fatalf("join = %+v", join)
	}
	if ix := lookup.Children[0]; ix.Operation != engine.PlanIndexScan || ix.Index != "T_IX" || ix.Object != "" {
		t.Errorf("index = %+v", ix)
	}
	if covering.Operation != engine.PlanIndexOnlyScan || unknown.Operation != engine.PlanOther || unknown.Label != "QUANTUM LEAP" {
		t.Errorf("covering = %+v, unknown = %+v", covering, unknown)
	}
	if plan.Root.ID != "0" || *plan.Root.EstimatedTotalCost != 9 || unknown.Details[1].Value != "B" {
		t.Errorf("root = %+v, unknown = %+v", plan.Root, unknown)
	}
	if _, ok := planFromRows(nil, ""); ok {
		t.Error("an empty PLAN_TABLE made a plan")
	}
}
