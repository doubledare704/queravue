package mongo

import (
	"bytes"
	"encoding/json"
	"flag"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"go.mongodb.org/mongo-driver/v2/bson"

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

func parseNativeJSON(t *testing.T, name, raw string) engine.Plan {
	t.Helper()
	dec := json.NewDecoder(bytes.NewReader([]byte(raw)))
	dec.UseNumber()
	var reply map[string]any
	if err := dec.Decode(&reply); err != nil {
		t.Fatal(err)
	}
	mode := engine.ExplainEstimate
	if strings.Contains(name, "_analyze") {
		mode = engine.ExplainAnalyze
	}
	plan, err := parseMongoExplain(reply, "items", mode)
	if err != nil {
		t.Fatal(err)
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
			checkGolden(t, name, parseNativeJSON(t, name, string(raw)))
		})
	}
}

func decodeReply(t *testing.T, text string) map[string]any {
	t.Helper()
	dec := json.NewDecoder(strings.NewReader(text))
	dec.UseNumber()
	var reply map[string]any
	if err := dec.Decode(&reply); err != nil {
		t.Fatal(err)
	}
	return reply
}

func TestParseMongoExplainMapsStagesAndSpills(t *testing.T) {
	reply := decodeReply(t, `{"queryPlanner": {"namespace": "db.items", "optimizationTimeMillis": 2, "winningPlan": {"stage": "SORT", "inputStage": {"stage": "COLLSCAN", "filter": {"$or": [{"a": 1}, {"b": {"$gt": 2}}]}}},
		"rejectedPlans": [{"stage": "FETCH", "inputStage": {"stage": "IXSCAN", "indexName": "a_1"}}]},
		"executionStats": {"executionTimeMillis": 9, "totalDocsExamined": 40, "executionStages": {"stage": "SORT", "nReturned": 3, "executionTimeMillisEstimate": 8, "usedDisk": true,
		"inputStage": {"stage": "COLLSCAN", "nReturned": 3, "executionTimeMillisEstimate": 4, "docsExamined": 40, "keysExamined": 0, "filter": {"a": 1}}}}}`)
	estimate, err := parseMongoExplain(reply, "items", engine.ExplainEstimate)
	if err != nil {
		t.Fatal(err)
	}
	scan := estimate.Root.Children[0]
	if estimate.Root.Operation != engine.PlanSort || scan.Operation != engine.PlanScan || scan.Object != "items" || scan.ActualRows != nil {
		t.Fatalf("estimate = %+v", estimate.Root)
	}
	if cols := detail(scan, "filter_columns"); cols != "a,b" {
		t.Errorf("filter columns = %q", cols)
	}
	if len(estimate.Rejected) != 1 || estimate.Rejected[0].Children[0].Index != "a_1" {
		t.Errorf("rejected = %+v", estimate.Rejected)
	}
	measured, err := parseMongoExplain(reply, "items", engine.ExplainAnalyze)
	if err != nil {
		t.Fatal(err)
	}
	if detail(measured.Root, "spilled_to_disk") != "true" || *measured.Root.ActualRows != 3 || measured.Root.Children[0].IO != "keys examined 0; docs examined 40" {
		t.Errorf("measured = %+v", measured.Root)
	}
	if measured.ExecutionMs == nil || *measured.ExecutionMs != 9 || detail(measured.Root, "total_docs_examined") != "40" {
		t.Errorf("totals = %+v", measured)
	}
}

func TestParseMongoExplainReadsShardsAndPipelines(t *testing.T) {
	sharded := decodeReply(t, `{"queryPlanner": {"namespace": "db.events", "winningPlan": {"stage": "SHARD_MERGE", "shards": [
		{"shardName": "s1", "winningPlan": {"stage": "COLLSCAN"}, "rejectedPlans": []}, {"shardName": "s2", "winningPlan": {"stage": "FETCH", "inputStage": {"stage": "IXSCAN"}}}]}, "rejectedPlans": []}}`)
	plan, err := parseMongoExplain(sharded, "events", engine.ExplainEstimate)
	if err != nil {
		t.Fatal(err)
	}
	if plan.Root.Operation != engine.PlanExchange || len(plan.Shards) != 2 || plan.Shards[1].Shard != "s2" || plan.Shards[1].Root.Children[0].Label != "IXSCAN" {
		t.Fatalf("plan = %+v", plan)
	}

	pipeline := decodeReply(t, `{"stages": [{"$cursor": {"queryPlanner": {"namespace": "db.items", "winningPlan": {"stage": "COLLSCAN"}}}}, {"$group": {"_id": "$a"}, "nReturned": 4}, {"$sort": {"_id": 1}, "nReturned": 4}]}`)
	plan, err = parseMongoExplain(pipeline, "items", engine.ExplainEstimate)
	if err != nil {
		t.Fatal(err)
	}
	if plan.Root.Label != "$sort" || plan.Root.Operation != engine.PlanSort || plan.Root.Children[0].Operation != engine.PlanAggregate || plan.Root.Children[0].Children[0].Operation != engine.PlanScan {
		t.Fatalf("pipeline = %+v", plan.Root)
	}

	mergedShards := decodeReply(t, `{"mergeType": "mongos", "splitPipeline": {"mergerPart": [{"$group": {"_id": "$a"}}]}, "shards": {"s2": {"queryPlanner": {"namespace": "db.events", "winningPlan": {"stage": "COLLSCAN"}}}, "s1": {"stages": [{"$cursor": {"queryPlanner": {"winningPlan": {"stage": "COLLSCAN"}}}}]}}}`)
	plan, err = parseMongoExplain(mergedShards, "events", engine.ExplainEstimate)
	if err != nil {
		t.Fatal(err)
	}
	if plan.Root.Label != "$group" || plan.Root.Children[0].Label != "Merge on mongos" || len(plan.Shards) != 2 || plan.Shards[0].Shard != "s1" {
		t.Fatalf("plan = %+v", plan)
	}
}

func TestParseMongoExplainRejectsGarbage(t *testing.T) {
	for _, bad := range []string{`{}`, `{"queryPlanner": {}}`, `{"stages": []}`} {
		if _, err := parseMongoExplain(decodeReply(t, bad), "items", engine.ExplainEstimate); err == nil {
			t.Errorf("parseMongoExplain(%s) did not fail", bad)
		}
	}
}

func detail(n engine.PlanNode, key string) string {
	for _, d := range n.Details {
		if d.Key == key {
			return d.Value
		}
	}
	return ""
}

func TestExplainCommandWrapsEachCommand(t *testing.T) {
	for _, c := range []struct {
		command, body, want string
	}{
		{"find", `{"filter": {"a": 1}, "sort": {"b": -1}, "limit": 5}`, `{"find":"items","filter":{"a":1},"sort":{"b":-1},"limit":5}`},
		{"find", ``, `{"find":"items","filter":{}}`},
		{"aggregate", `{"pipeline": [{"$match": {"a": 1}}]}`, `{"aggregate":"items","pipeline":[{"$match":{"a":1}}],"cursor":{}}`},
		{"count", `{"filter": {"a": 1}}`, `{"count":"items","query":{"a":1}}`},
		{"distinct", `{"key": "a", "filter": {"b": 2}}`, `{"distinct":"items","key":"a","query":{"b":2}}`},
		{"update", `{"filter": {"a": 1}, "update": {"$set": {"b": 2}}, "multi": true}`, `{"update":"items","updates":[{"q":{"a":1},"u":{"$set":{"b":2}},"multi":true}]}`},
		{"delete", `{"filter": {"a": 1}}`, `{"delete":"items","deletes":[{"q":{"a":1},"limit":1}]}`},
		{"delete", `{"filter": {"a": 1}, "multi": true}`, `{"delete":"items","deletes":[{"q":{"a":1},"limit":0}]}`},
	} {
		cmd, err := explainCommand(&engine.MongoExplainTarget{Collection: "items", Command: c.command, BodyJSON: c.body}, engine.ExplainEstimate)
		if err != nil {
			t.Fatalf("%s: %v", c.command, err)
		}
		inner, err := toEJSONDoc(cmd[0].Value)
		if err != nil || inner != c.want {
			t.Errorf("%s: inner = %s (%v), want %s", c.command, inner, err, c.want)
		}
		if cmd[1].Value != "queryPlanner" {
			t.Errorf("verbosity = %v", cmd[1].Value)
		}
	}
	if cmd, _ := explainCommand(&engine.MongoExplainTarget{Collection: "items", Command: "find"}, engine.ExplainAnalyze); cmd[1].Value != "executionStats" {
		t.Errorf("analyze verbosity = %v", cmd[1].Value)
	}
	for _, bad := range []struct{ command, body string }{{"aggregate", `{}`}, {"update", `{"filter": {}}`}, {"distinct", `{}`}, {"drop", `{}`}, {"find", `{not json`}} {
		if _, err := explainCommand(&engine.MongoExplainTarget{Collection: "items", Command: bad.command, BodyJSON: bad.body}, engine.ExplainEstimate); err == nil {
			t.Errorf("%s %s was accepted", bad.command, bad.body)
		}
	}
}

func toEJSONDoc(v any) (string, error) {
	out, err := bson.MarshalExtJSON(v, false, false)
	return string(out), err
}
