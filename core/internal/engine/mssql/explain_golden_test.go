package mssql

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
	natives, err := filepath.Glob(filepath.Join(explainDir, "*.plan.xml"))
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
			plan, err := parseShowplan(string(raw))
			if err != nil {
				t.Fatal(err)
			}
			checkGolden(t, name, plan)
		})
	}
}

const tinyPlan = `<ShowPlanXML xmlns="http://schemas.microsoft.com/sqlserver/2004/07/showplan"><BatchSequence><Batch><Statements>
<StmtSimple><QueryPlan CompileTime="4"><Warnings><NoJoinPredicate/></Warnings>
<MissingIndexes><MissingIndexGroup Impact="40"><MissingIndex Table="[t]"><ColumnGroup Usage="EQUALITY"><Column Name="[a]"/><Column Name="[b]"/></ColumnGroup><ColumnGroup Usage="INCLUDE"><Column Name="[c]"/></ColumnGroup></MissingIndex></MissingIndexGroup></MissingIndexes>
<RelOp PhysicalOp="Sort" LogicalOp="Sort" EstimateRows="10" EstimatedTotalSubtreeCost="2">
<RunTimeInformation><RunTimeCountersPerThread Thread="1" ActualRows="6" ActualElapsedms="8" ActualExecutions="1"/><RunTimeCountersPerThread Thread="2" ActualRows="4" ActualElapsedms="9" ActualExecutions="1"/></RunTimeInformation>
<Warnings><SpillToTempDb SpillLevel="1"/></Warnings>
<Sort><RelOp PhysicalOp="Quantum Op" LogicalOp="Quantum Op" EstimateRows="10" EstimatedTotalSubtreeCost="1"><Brand New="x"/></RelOp></Sort></RelOp>
</QueryPlan></StmtSimple></Statements></Batch></BatchSequence></ShowPlanXML>`

func TestParseShowplanSumsThreadsAndReadsHints(t *testing.T) {
	plan, err := parseShowplan(tinyPlan)
	if err != nil {
		t.Fatal(err)
	}
	root := plan.Root
	if root.Operation != engine.PlanSort || *root.ActualRows != 5 || *root.ActualTotalMs != 4.5 || *root.ActualLoops != 2 {
		t.Fatalf("root = %+v", root)
	}
	details := map[string]string{}
	for _, d := range root.Details {
		details[d.Key] = d.Value
	}
	if details["spilled_to_disk"] != "true" || !strings.Contains(details["missing_index"], "EQUALITY (a, b) INCLUDE (c)") {
		t.Errorf("details = %v", details)
	}
	if other := root.Children[0]; other.Operation != engine.PlanOther || other.Label != "Quantum Op" {
		t.Errorf("child = %+v", other)
	}
	if plan.PlanningMs == nil || *plan.PlanningMs != 4 || len(plan.Warnings) != 1 {
		t.Errorf("plan = %+v", plan)
	}
}

func TestParseShowplanRejectsGarbage(t *testing.T) {
	for _, bad := range []string{``, `not xml`, `<ShowPlanXML/>`, `<ShowPlanXML><QueryPlan/></ShowPlanXML>`} {
		if _, err := parseShowplan(bad); err == nil {
			t.Errorf("parseShowplan(%q) did not fail", bad)
		}
	}
}

func TestShowplanOperationCategories(t *testing.T) {
	for _, c := range []struct {
		physical, logical string
		want              engine.PlanOperation
	}{
		{"Clustered Index Scan", "Clustered Index Scan", engine.PlanScan},
		{"Index Seek", "Index Seek", engine.PlanIndexScan},
		{"Key Lookup", "Clustered Index Seek", engine.PlanLookup},
		{"Hash Match", "Inner Join", engine.PlanJoin},
		{"Hash Match", "Aggregate", engine.PlanAggregate},
		{"Stream Aggregate", "Aggregate", engine.PlanAggregate},
		{"Top N Sort", "TopN Sort", engine.PlanSort},
		{"Clustered Index Update", "Update", engine.PlanWrite},
		{"Parallelism", "Gather Streams", engine.PlanExchange},
		{"Table Spool", "Eager Spool", engine.PlanMaterialize},
		{"Compute Scalar", "Compute Scalar", engine.PlanOther},
	} {
		if got := showplanOperation(c.physical, c.logical); got != c.want {
			t.Errorf("%s / %s = %d, want %d", c.physical, c.logical, got, c.want)
		}
	}
}
