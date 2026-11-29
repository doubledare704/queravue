//go:build integration

package mongo

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

const explainDatabase = "explain_it"

const itemCount = 120_000

func explainConn(t *testing.T) *Conn {
	t.Helper()
	c := connect(t)
	ctx := context.Background()
	coll := c.client.Database(explainDatabase).Collection("items")
	if err := coll.Drop(ctx); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.client.Database(explainDatabase).Drop(context.Background()) })
	for start := 1; start <= itemCount; start += 10_000 {
		docs := make([]any, 0, 10_000)
		for i := start; i < start+10_000 && i <= itemCount; i++ {
			docs = append(docs, bson.D{{Key: "_id", Value: i}, {Key: "val", Value: i}, {Key: "label", Value: "item " + bson.NewObjectID().Hex()[:8]}, {Key: "tag", Value: i % 10}, {Key: "n", Value: i % 97}})
		}
		if _, err := coll.InsertMany(ctx, docs); err != nil {
			t.Fatal(err)
		}
	}
	_, err := coll.Indexes().CreateMany(ctx, []mongo.IndexModel{
		{Keys: bson.D{{Key: "val", Value: 1}}}, {Keys: bson.D{{Key: "tag", Value: 1}}}, {Keys: bson.D{{Key: "n", Value: 1}}},
	})
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func (c *Conn) itemCount(t *testing.T) int64 {
	t.Helper()
	n, err := c.client.Database(explainDatabase).Collection("items").CountDocuments(context.Background(), bson.D{})
	if err != nil {
		t.Fatal(err)
	}
	return n
}

func explainOf(ctx context.Context, c *Conn, db, collection, command, body string, mode engine.ExplainMode) (engine.Plan, error) {
	return c.Explain(ctx, engine.ExplainRequest{Mongo: &engine.MongoExplainTarget{Database: db, Collection: collection, Command: command, BodyJSON: body}, Mode: mode})
}

func lookupsOf(c *Conn) explain.Lookups {
	return explain.Lookups{Stats: c, Indexes: c, Database: explainDatabase}
}

var explainCommands = []struct{ name, command, body string }{
	{"find", "find", `{"filter": {"val": {"$gt": 100000}}, "sort": {"val": 1}, "limit": 10}`},
	{"aggregate", "aggregate", `{"pipeline": [{"$match": {"tag": 3}}, {"$group": {"_id": "$n", "c": {"$sum": 1}}}, {"$sort": {"c": -1}}]}`},
	{"count", "count", `{"filter": {"tag": 3}}`},
	{"distinct", "distinct", `{"key": "n", "filter": {"tag": 3}}`},
	{"update", "update", `{"filter": {"tag": 3}, "update": {"$set": {"n": -1}}, "multi": true}`},
	{"delete", "delete", `{"filter": {"tag": 3}, "multi": true}`},
}

func TestIntegrationExplainEveryCommandEstimateAndAnalyze(t *testing.T) {
	c := explainConn(t)
	before := c.itemCount(t)
	for _, tc := range explainCommands {
		for _, mode := range []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze} {
			plan, err := explainOf(context.Background(), c, explainDatabase, "items", tc.command, tc.body, mode)
			if err != nil {
				t.Fatalf("%s mode %d: %v", tc.name, mode, err)
			}
			if plan.Mode != mode || plan.Raw == "" || plan.Root.Label == "" || plan.RawFormat != engine.PlanRawJSON {
				t.Fatalf("%s mode %d: plan = %+v", tc.name, mode, plan.Root)
			}
			measured := false
			explain.Walk(&plan.Root, func(n *engine.PlanNode) { measured = measured || n.ActualRows != nil })
			if mode == engine.ExplainAnalyze && !measured {
				t.Errorf("%s: analyze reported no actual rows: %+v", tc.name, plan.Root)
			}
		}
	}
	if after := c.itemCount(t); after != before {
		t.Fatalf("explain changed the collection: %d documents, was %d", after, before)
	}
	n, err := c.client.Database(explainDatabase).Collection("items").CountDocuments(context.Background(), bson.D{{Key: "n", Value: -1}})
	if err != nil || n != 0 {
		t.Errorf("explain of update wrote: %d documents with n = -1 (%v)", n, err)
	}
}

func flaggedOps(t *testing.T, c *Conn, plan engine.Plan) (map[explain.FindingKind]engine.PlanOperation, []explain.Finding) {
	t.Helper()
	result := explain.Analyze(context.Background(), plan, lookupsOf(c))
	flagged := map[explain.FindingKind]engine.PlanOperation{}
	for _, root := range append([]*engine.PlanNode{&result.Plan.Root}, rootsOf(result.Plan)...) {
		explain.Walk(root, func(n *engine.PlanNode) {
			for _, f := range result.Findings {
				if f.NodeID == n.ID {
					flagged[f.Kind] = n.Operation
				}
			}
		})
	}
	return flagged, result.Findings
}

func rootsOf(p engine.Plan) []*engine.PlanNode {
	var out []*engine.PlanNode
	for i := range p.Shards {
		out = append(out, &p.Shards[i].Root)
	}
	return out
}

func TestIntegrationExplainFlagsACollectionScanWithAnInMemorySort(t *testing.T) {
	c := explainConn(t)
	plan, err := explainOf(context.Background(), c, explainDatabase, "items", "find", `{"filter": {"label": {"$gt": "item "}}, "sort": {"label": -1}}`, engine.ExplainAnalyze)
	if err != nil {
		t.Fatal(err)
	}
	flagged, findings := flaggedOps(t, c, plan)
	for kind, op := range map[explain.FindingKind]engine.PlanOperation{
		explain.FullScanLarge: engine.PlanScan, explain.NoIndexForFilter: engine.PlanScan, explain.SortSpill: engine.PlanSort,
	} {
		if flagged[kind] != op {
			t.Errorf("finding %d is not on operation %d; findings = %+v", kind, op, findings)
		}
	}
}

func TestIntegrationExplainIndexedFilterIsNotFlagged(t *testing.T) {
	c := explainConn(t)
	plan, err := explainOf(context.Background(), c, explainDatabase, "items", "find", `{"filter": {"val": 5}}`, engine.ExplainEstimate)
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range explain.Analyze(context.Background(), plan, lookupsOf(c)).Findings {
		if f.Kind == explain.FullScanLarge || f.Kind == explain.NoIndexForFilter {
			t.Errorf("unexpected finding %+v", f)
		}
	}
}

func TestIntegrationExplainReportsRejectedPlans(t *testing.T) {
	c := explainConn(t)
	plan, err := explainOf(context.Background(), c, explainDatabase, "items", "find", `{"filter": {"tag": 3, "n": 5}}`, engine.ExplainEstimate)
	if err != nil {
		t.Fatal(err)
	}
	if len(plan.Rejected) == 0 {
		t.Errorf("no rejected plans for a filter that two indexes can serve: %s", plan.Raw)
	}
}

func TestIntegrationExplainRejectsAnUnknownCommand(t *testing.T) {
	c := explainConn(t)
	_, err := explainOf(context.Background(), c, explainDatabase, "items", "drop", `{}`, engine.ExplainEstimate)
	if engine.KindOf(err) != engine.KindParse {
		t.Errorf("err = %v", err)
	}
}

func shardedConn(t *testing.T) *Conn {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	hosts := env("MONGO_SHARDED_HOST", "127.0.0.1") + ":" + env("MONGO_SHARDED_PORT", "27030")
	cfg := engine.Config{EngineID: ID, Params: map[string]string{ParamHosts: hosts, ParamDirect: "false"}}
	conn, err := New(VariantMongoDB).Connect(ctx, cfg, engine.Secret{})
	if err != nil {
		t.Fatalf("connect mongos: %v (run `make db-mongo-sharded-up`)", err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	return conn.(*Conn)
}

func TestIntegrationExplainShardedFindReturnsBothShards(t *testing.T) {
	c := shardedConn(t)
	for _, mode := range []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze} {
		plan, err := explainOf(context.Background(), c, "queravue", "events", "find", `{"filter": {"kind": "click"}}`, mode)
		if err != nil {
			t.Fatalf("mode %d: %v", mode, err)
		}
		if plan.Root.Operation != engine.PlanExchange || len(plan.Shards) != 2 {
			t.Fatalf("mode %d: root = %s, shards = %+v", mode, plan.Root.Label, plan.Shards)
		}
		for _, shard := range plan.Shards {
			if shard.Shard == "" || shard.Root.Label == "" {
				t.Errorf("mode %d: shard plan = %+v", mode, shard)
			}
		}
	}
}

func TestIntegrationExplainShardedAggregateKeepsShardPlans(t *testing.T) {
	c := shardedConn(t)
	plan, err := explainOf(context.Background(), c, "queravue", "events", "aggregate", `{"pipeline": [{"$group": {"_id": "$kind", "n": {"$sum": 1}}}]}`, engine.ExplainEstimate)
	if err != nil {
		t.Fatal(err)
	}
	if len(plan.Shards) != 2 {
		t.Errorf("shards = %+v, root = %+v", plan.Shards, plan.Root)
	}
}

type captureCase struct {
	name, collection, command, body string
	analyze                         bool
	sharded                         bool
}

var mongoCaptures = []captureCase{
	{"find_collscan_sort_analyze", "items", "find", `{"filter": {"label": {"$gt": "item "}}, "sort": {"label": -1}, "limit": 50}`, true, false},
	{"find_ixscan_estimate", "items", "find", `{"filter": {"val": {"$gt": 100000}}, "sort": {"val": 1}, "limit": 10}`, false, false},
	{"find_rejected_estimate", "items", "find", `{"filter": {"tag": 3, "n": 5}}`, false, false},
	{"aggregate_group_analyze", "items", "aggregate", `{"pipeline": [{"$match": {"tag": 3}}, {"$group": {"_id": "$n", "c": {"$sum": 1}}}, {"$sort": {"c": -1}}]}`, true, false},
	{"count_estimate", "items", "count", `{"filter": {"tag": 3}}`, false, false},
	{"update_analyze", "items", "update", `{"filter": {"tag": 3}, "update": {"$set": {"n": -1}}, "multi": true}`, true, false},
	{"sharded_find_analyze", "events", "find", `{"filter": {"kind": "click"}}`, true, true},
	{"sharded_find_estimate", "events", "find", `{"filter": {"kind": "click"}}`, false, true},
	{"sharded_aggregate_estimate", "events", "aggregate", `{"pipeline": [{"$group": {"_id": "$kind", "n": {"$sum": 1}}}]}`, false, true},
}

// Run with -update to capture the native plans again and rewrite the goldens.
func TestIntegrationCaptureExplainGoldens(t *testing.T) {
	if !*update {
		t.Skip("run with -update to capture plans")
	}
	plain, mongos := explainConn(t), shardedConn(t)
	info, err := plain.ServerInfo(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	parts := strings.SplitN(info.Version, ".", 3)
	for _, cc := range mongoCaptures {
		c, database := plain, explainDatabase
		if cc.sharded {
			c, database = mongos, "queravue"
		}
		mode := engine.ExplainEstimate
		if cc.analyze {
			mode = engine.ExplainAnalyze
		}
		plan, err := explainOf(context.Background(), c, database, cc.collection, cc.command, cc.body, mode)
		if err != nil {
			t.Fatalf("%s: %v", cc.name, err)
		}
		name := "mongo" + parts[0] + parts[1] + "_" + cc.name
		if err := os.WriteFile(filepath.Join(explainDir, name+".plan.json"), []byte(plan.Raw+"\n"), 0o644); err != nil {
			t.Fatal(err)
		}
		checkGolden(t, name, parseNativeJSON(t, name, plan.Raw))
	}
}

// Runs against DocumentDB Local (make test-docdb sets QV_DOCDB_URI). The
// server's reply is read as it comes; a server that rejects explain must
// report UNSUPPORTED.
func TestIntegrationExplainDocumentDB(t *testing.T) {
	uri := os.Getenv("QV_DOCDB_URI")
	if uri == "" {
		t.Skip("QV_DOCDB_URI not set")
	}
	e := New(VariantDocumentDB)
	cfg, secret, err := e.ParseURI(uri)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	conn, err := e.Connect(ctx, cfg, secret)
	if err != nil {
		t.Fatalf("connect: %v", err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	c := conn.(*Conn)
	coll := c.client.Database(explainDatabase).Collection("items")
	_ = coll.Drop(ctx)
	t.Cleanup(func() { _ = c.client.Database(explainDatabase).Drop(context.Background()) })
	docs := make([]any, 0, 500)
	for i := 1; i <= 500; i++ {
		docs = append(docs, bson.D{{Key: "_id", Value: i}, {Key: "val", Value: i}, {Key: "tag", Value: i % 10}})
	}
	if _, err := coll.InsertMany(ctx, docs); err != nil {
		t.Fatal(err)
	}
	if _, err := coll.Indexes().CreateOne(ctx, mongo.IndexModel{Keys: bson.D{{Key: "val", Value: 1}}}); err != nil {
		t.Fatal(err)
	}
	for _, tc := range explainCommands {
		for _, mode := range []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze} {
			plan, err := explainOf(ctx, c, explainDatabase, "items", tc.command, tc.body, mode)
			if err != nil {
				if engine.KindOf(err) != engine.KindUnsupported {
					t.Errorf("%s mode %d: %v", tc.name, mode, err)
				} else {
					t.Logf("%s mode %d: unsupported: %v", tc.name, mode, err)
				}
				continue
			}
			t.Logf("%s mode %d: root %s (%d children), raw %d bytes", tc.name, mode, plan.Root.Label, len(plan.Root.Children), len(plan.Raw))
		}
	}
}
