package mongo

import (
	"errors"
	"fmt"
	"sort"
	"strconv"
	"strings"
	"unicode"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

var stageConsumedKeys = map[string]bool{
	"stage": true, "inputStage": true, "inputStages": true, "outerStage": true, "innerStage": true, "thenStage": true, "elseStage": true, "shards": true,
	"nReturned": true, "executionTimeMillisEstimate": true, "indexName": true, "filter": true, "queryPlan": true,
	"keysExamined": true, "docsExamined": true,
}

type planReader struct {
	collection string
	analyze    bool
}

func parseMongoExplain(reply map[string]any, collection string, mode engine.ExplainMode) (engine.Plan, error) {
	r := planReader{collection: collection, analyze: mode == engine.ExplainAnalyze}
	plan, err := r.read(reply)
	if err != nil {
		return engine.Plan{}, err
	}
	explain.AssignIDs(&plan)
	return plan, nil
}

func (r planReader) read(doc map[string]any) (engine.Plan, error) {
	switch {
	case isMap(doc["shards"]):
		return r.readShardedAggregate(doc)
	case isList(doc["stages"]):
		return r.readPipeline(doc)
	case isMap(doc["queryPlanner"]):
		return r.readQueryPlanner(doc)
	}
	return engine.Plan{}, errors.New("the reply has no query planner section")
}

func isMap(v any) bool  { _, ok := v.(map[string]any); return ok }
func isList(v any) bool { _, ok := v.([]any); return ok }

func asMap(v any) map[string]any { m, _ := v.(map[string]any); return m }

func unwrapQueryPlan(stage map[string]any) map[string]any {
	if inner := asMap(stage["queryPlan"]); inner != nil {
		return inner
	}
	return stage
}

func (r planReader) readQueryPlanner(doc map[string]any) (engine.Plan, error) {
	planner := asMap(doc["queryPlanner"])
	collection := r.collection
	if ns := explain.Text(planner, "namespace"); ns != "" {
		if _, c, ok := strings.Cut(ns, "."); ok {
			collection = c
		}
	}
	winning := asMap(planner["winningPlan"])
	if winning == nil {
		return engine.Plan{}, errors.New("the plan has no winning plan")
	}
	tree := unwrapQueryPlan(winning)
	exec := asMap(doc["executionStats"])
	if es := asMap(exec["executionStages"]); r.analyze && es != nil {
		tree = unwrapQueryPlan(es)
	}
	plan := engine.Plan{Root: r.stageNode(tree, collection), PlanningMs: explain.Number(planner, "optimizationTimeMillis")}
	if r.analyze && exec != nil {
		plan.ExecutionMs = explain.Number(exec, "executionTimeMillis")
		for _, key := range []string{"nReturned", "totalKeysExamined", "totalDocsExamined"} {
			if v := explain.Number(exec, key); v != nil && !hasDetail(plan.Root, snakeCase(key)) {
				plan.Root.Details = append(plan.Root.Details, engine.StatEntry{Key: snakeCase(key), Label: key, Value: explain.FormatValue(*v)})
			}
		}
	}
	plan.Shards = r.shardPlans(tree, collection)
	for _, rejected := range listOf(planner["rejectedPlans"]) {
		if m := asMap(rejected); m != nil {
			plan.Rejected = append(plan.Rejected, r.stageNode(unwrapQueryPlan(m), collection))
		}
	}
	for _, shard := range listOf(winning["shards"]) {
		for _, rejected := range listOf(asMap(shard)["rejectedPlans"]) {
			if m := asMap(rejected); m != nil {
				plan.Rejected = append(plan.Rejected, r.stageNode(unwrapQueryPlan(m), collection))
			}
		}
	}
	return plan, nil
}

func listOf(v any) []any { l, _ := v.([]any); return l }

// shardPlans reads the per-shard plans a mongos reports under the merge
// stage: in queryPlanner.winningPlan.shards, or in
// executionStats.executionStages.shards for ANALYZE.
func (r planReader) shardPlans(tree map[string]any, collection string) []engine.ShardPlan {
	var out []engine.ShardPlan
	for _, s := range listOf(tree["shards"]) {
		shard := asMap(s)
		if shard == nil {
			continue
		}
		sub := asMap(shard["executionStages"])
		if sub == nil {
			sub = asMap(shard["winningPlan"])
		}
		if sub == nil {
			continue
		}
		out = append(out, engine.ShardPlan{Shard: explain.Text(shard, "shardName"), Root: r.stageNode(unwrapQueryPlan(sub), collection)})
	}
	return out
}

// readPipeline reads an aggregation explain that lists its stages. The
// $cursor stage holds the plan that feeds the rest of the pipeline.
func (r planReader) readPipeline(doc map[string]any) (engine.Plan, error) {
	var plan engine.Plan
	var root *engine.PlanNode
	for _, s := range listOf(doc["stages"]) {
		stage := asMap(s)
		if stage == nil {
			continue
		}
		if cursor := asMap(stage["$cursor"]); cursor != nil {
			inner, err := r.readQueryPlanner(cursor)
			if err != nil {
				return engine.Plan{}, err
			}
			plan, root = inner, &inner.Root
			continue
		}
		node := r.pipelineStageNode(stage)
		if root != nil {
			node.Children = []engine.PlanNode{*root}
		}
		root = &node
	}
	if root == nil {
		return engine.Plan{}, errors.New("the pipeline has no stages")
	}
	plan.Root = *root
	return plan, nil
}

func (r planReader) pipelineStageNode(stage map[string]any) engine.PlanNode {
	n := engine.PlanNode{Operation: engine.PlanOther, Label: "pipeline stage"}
	for _, k := range explain.SortedKeys(stage, nil) {
		switch {
		case strings.HasPrefix(k, "$"):
			n.Label, n.Operation = k, stageOperation(k)
			n.Details = append(n.Details, engine.StatEntry{Key: snakeCase(k), Label: k, Value: explain.FormatValue(stage[k])})
		case k == "nReturned":
			n.ActualRows = explain.Number(stage, k)
		case k == "executionTimeMillisEstimate":
			n.ActualTotalMs = explain.Number(stage, k)
		default:
			n.Details = append(n.Details, engine.StatEntry{Key: snakeCase(k), Label: k, Value: explain.FormatValue(stage[k])})
		}
	}
	if n.ActualRows != nil {
		one := 1.0
		n.ActualLoops = &one
	}
	if m := asMap(stage["$match"]); m != nil {
		n.Details = append(n.Details, explain.FilterDetails(explain.FormatValue(m), explain.MongoFilterColumnsJSON)...)
	}
	return n
}

// readShardedAggregate reads an aggregation explain from a mongos, which
// holds one explain per shard and the stages that merge their results.
func (r planReader) readShardedAggregate(doc map[string]any) (engine.Plan, error) {
	merge := engine.PlanNode{Operation: engine.PlanExchange, Label: "Merge on mongos"}
	if mt := explain.Text(doc, "mergeType"); mt != "" {
		merge.Details = append(merge.Details, engine.StatEntry{Key: "merge_type", Label: "Merge type", Value: mt})
	}
	var root = merge
	mergerPart := listOf(asMap(doc["splitPipeline"])["mergerPart"])
	if mergerPart == nil {
		mergerPart = listOf(doc["mergerPart"])
	}
	for _, s := range mergerPart {
		if stage := asMap(s); stage != nil {
			node := r.pipelineStageNode(stage)
			node.Children = []engine.PlanNode{root}
			root = node
		}
	}
	plan := engine.Plan{Root: root}
	shards := asMap(doc["shards"])
	names := make([]string, 0, len(shards))
	for name := range shards {
		names = append(names, name)
	}
	sort.Strings(names)
	for _, name := range names {
		sub, err := r.read(asMap(shards[name]))
		if err != nil {
			plan.Warnings = append(plan.Warnings, fmt.Sprintf("The plan of shard %s could not be read: %s", name, err))
			continue
		}
		plan.Shards = append(plan.Shards, engine.ShardPlan{Shard: name, Root: sub.Root})
	}
	return plan, nil
}

func (r planReader) stageNode(m map[string]any, collection string) engine.PlanNode {
	name := explain.Text(m, "stage")
	n := engine.PlanNode{
		Label:         name,
		Operation:     stageOperation(name),
		Index:         explain.Text(m, "indexName"),
		ActualRows:    explain.Number(m, "nReturned"),
		ActualTotalMs: explain.Number(m, "executionTimeMillisEstimate"),
	}
	if n.ActualRows != nil {
		one := 1.0
		n.ActualLoops = &one
	}
	switch n.Operation {
	case engine.PlanScan, engine.PlanIndexScan, engine.PlanIndexOnlyScan, engine.PlanLookup:
		n.Object = collection
	}
	n.IO = examinedSummary(m)
	if f, ok := m["filter"]; ok {
		n.Details = append(n.Details, explain.FilterDetails(explain.FormatValue(f), explain.MongoFilterColumnsJSON)...)
	}
	for _, k := range explain.SortedKeys(m, stageConsumedKeys) {
		n.Details = append(n.Details, engine.StatEntry{Key: snakeCase(k), Label: k, Value: explain.FormatValue(m[k])})
	}
	if n.Operation == engine.PlanSort {
		if spilled, known := sortSpilled(m); known {
			n.Details = append(n.Details, engine.StatEntry{Key: explain.DetailSpilledToDisk, Label: "Spilled to disk", Value: strconv.FormatBool(spilled)})
		}
	}
	for _, key := range []string{"inputStage", "outerStage", "innerStage", "thenStage", "elseStage"} {
		if child := asMap(m[key]); child != nil {
			n.Children = append(n.Children, r.stageNode(child, collection))
		}
	}
	for _, c := range listOf(m["inputStages"]) {
		if child := asMap(c); child != nil {
			n.Children = append(n.Children, r.stageNode(child, collection))
		}
	}
	return n
}

func examinedSummary(m map[string]any) string {
	var parts []string
	if v := explain.Number(m, "keysExamined"); v != nil {
		parts = append(parts, "keys examined "+explain.FormatValue(*v))
	}
	if v := explain.Number(m, "docsExamined"); v != nil {
		parts = append(parts, "docs examined "+explain.FormatValue(*v))
	}
	return strings.Join(parts, "; ")
}

func sortSpilled(m map[string]any) (spilled, known bool) {
	if used, ok := m["usedDisk"].(bool); ok {
		return used, true
	}
	if spills := explain.Number(m, "spills"); spills != nil {
		return *spills > 0, true
	}
	return false, false
}

// stageOperation also reads the lower-case stage names of slot-based plans
// (scan, ixseek, nlj, group, ...), which an executionStats reply uses.
func stageOperation(name string) engine.PlanOperation {
	if !strings.HasPrefix(name, "$") {
		name = strings.ToUpper(name)
	}
	switch name {
	case "COLLSCAN", "SCAN":
		return engine.PlanScan
	case "IXSCAN", "IXSEEK", "IDHACK", "DISTINCT_SCAN", "CLUSTERED_IXSCAN", "EXPRESS_IXSCAN", "EXPRESS_CLUSTERED_IXSCAN", "EXPRESS_UPDATE", "EXPRESS_DELETE":
		return engine.PlanIndexScan
	case "COUNT_SCAN":
		return engine.PlanIndexOnlyScan
	case "FETCH", "SEEK":
		return engine.PlanLookup
	case "SORT":
		return engine.PlanSort
	case "LIMIT", "SKIP", "LIMITSKIP", "$limit", "$skip":
		return engine.PlanLimit
	case "SHARDING_FILTER", "FILTER", "$match", "$redact":
		return engine.PlanFilter
	case "GROUP", "COUNT", "$group", "$count", "$bucket", "$bucketAuto", "$sortByCount", "$facet", "$setWindowFields":
		return engine.PlanAggregate
	case "EQ_LOOKUP", "NLJ", "HJ", "MJ", "$lookup", "$graphLookup", "NESTED_LOOP_JOIN_EMBEDDING_NODE", "AND_HASH", "AND_SORTED":
		return engine.PlanJoin
	case "$sort":
		return engine.PlanSort
	case "OR", "MERGE_SORT", "$unionWith":
		return engine.PlanUnion
	case "SHARD_MERGE", "SINGLE_SHARD", "SHARD_WRITE":
		return engine.PlanExchange
	case "UPDATE", "DELETE", "BATCHED_DELETE", "INSERT", "$out", "$merge":
		return engine.PlanWrite
	}
	return engine.PlanOther
}

func snakeCase(label string) string {
	var b strings.Builder
	var prev rune
	for _, r := range label {
		switch {
		case unicode.IsUpper(r):
			if unicode.IsLower(prev) || unicode.IsDigit(prev) {
				b.WriteByte('_')
			}
			b.WriteRune(unicode.ToLower(r))
		case unicode.IsLetter(r) || unicode.IsDigit(r):
			b.WriteRune(r)
		case b.Len() > 0 && !strings.HasSuffix(b.String(), "_"):
			b.WriteByte('_')
		}
		prev = r
	}
	return strings.TrimSuffix(b.String(), "_")
}

func hasDetail(n engine.PlanNode, key string) bool {
	for _, d := range n.Details {
		if d.Key == key {
			return true
		}
	}
	return false
}
