//go:build integration

package mongo

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

func connectCluster(t *testing.T, params map[string]string) *Conn {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	c, err := New(VariantMongoDB).Connect(ctx, engine.Config{EngineID: ID, Params: params}, engine.Secret{})
	if err != nil {
		t.Fatalf("connect: %v (make db-mongo-rs3-up / db-mongo-sharded-up)", err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c.(*Conn)
}

func rs3Params() map[string]string {
	return map[string]string{
		ParamHosts:      env("MONGO_RS3_HOSTS", "localhost:27021,localhost:27022"),
		ParamReplicaSet: "rs3",
	}
}

func TestIntegrationSlowQueriesFromProfiler(t *testing.T) {
	c := connect(t)
	ctx, cancel := context.WithTimeout(t.Context(), 60*time.Second)
	defer cancel()
	const database = "qv_profiler_test"
	db := c.client.Database(database)
	t.Cleanup(func() {
		_ = db.RunCommand(context.Background(), bson.D{{Key: "profile", Value: 0}}).Err()
		_ = db.Drop(context.Background())
	})

	off, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{Database: database, Sources: []engine.SlowQuerySourceKind{engine.SlowQueryProfiler}})
	var unavailable *monitorutil.UnavailableError
	if !errors.As(err, &unavailable) || !strings.Contains(unavailable.Hint, "db.setProfilingLevel(1, { slowms: 100 })") || len(off) != 0 {
		t.Fatalf("profiler off: rows = %v, err = %v", off, err)
	}

	if err := db.RunCommand(ctx, bson.D{{Key: "profile", Value: 1}, {Key: "slowms", Value: 0}}).Err(); err != nil {
		t.Fatal(err)
	}
	items := db.Collection("items")
	if _, err := items.InsertMany(ctx, []any{bson.D{{Key: "sku", Value: "a"}}, bson.D{{Key: "sku", Value: "b"}}}); err != nil {
		t.Fatal(err)
	}
	for _, sku := range []string{"a", "b", "c"} {
		cursor, err := items.Find(ctx, bson.D{{Key: "sku", Value: sku}})
		if err != nil {
			t.Fatal(err)
		}
		_ = cursor.Close(ctx)
	}
	queries, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{Database: database, Sources: []engine.SlowQuerySourceKind{engine.SlowQueryProfiler}})
	if err != nil {
		t.Fatal(err)
	}
	for _, q := range queries {
		if q.Collection == "items" && strings.HasPrefix(q.Text, "query") {
			if q.Fingerprint == "" || *q.Calls != 3 || q.Database != database || !strings.Contains(q.Sample, `"find"`) || q.TotalMs == nil || q.LastSeen == nil {
				t.Fatalf("profiled find = %+v", q)
			}
			sources, err := c.SlowQuerySources(ctx)
			if err != nil || len(sources) != 2 || !sources[0].Available || sources[0].Kind != engine.SlowQueryProfiler {
				t.Fatalf("sources = %+v, err = %v", sources, err)
			}
			return
		}
	}
	t.Fatalf("no profiled find among %d rows", len(queries))
}

func TestIntegrationSlowQueriesListRunningOperations(t *testing.T) {
	c := connect(t)
	runner := connect(t)
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	collection := runner.client.Database("qv_running_test").Collection("items")
	if _, err := collection.InsertOne(ctx, bson.D{{Key: "n", Value: 1}}); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = runner.client.Database("qv_running_test").Drop(context.Background()) })
	done := make(chan struct{})
	go func() {
		defer close(done)
		cursor, err := collection.Find(ctx, bson.D{{Key: "$where", Value: "sleep(3500) || true"}})
		if err == nil {
			_ = cursor.Close(ctx)
		}
	}()
	time.Sleep(2 * time.Second)
	queries, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{Sources: []engine.SlowQuerySourceKind{engine.SlowQueryRunning}})
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, q := range queries {
		if q.Database == "qv_running_test" && q.Collection == "items" && q.TotalMs != nil && *q.TotalMs >= 1000 && strings.Contains(q.Sample, "sleep") {
			found = true
		}
	}
	if !found {
		t.Fatalf("running operations = %+v", queries)
	}
	<-done
}

func TestIntegrationTopologyOfReplicaSet(t *testing.T) {
	c := connectCluster(t, rs3Params())
	got, err := c.Topology(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if got.Kind != engine.TopologyReplicaSet || got.ReadPreference != "primary" || len(got.Groups) != 1 || got.Groups[0].Name != "rs3" || len(got.Groups[0].Members) != 3 {
		t.Fatalf("topology = %+v", got)
	}
	roles := map[engine.TopologyRole]int{}
	for _, m := range got.Groups[0].Members {
		roles[m.Role]++
		if m.Role != engine.TopologyDelayed && m.Priority == nil || m.Votes == nil {
			t.Errorf("member without config figures = %+v", m)
		}
	}
	if roles[engine.TopologyPrimary] != 1 || roles[engine.TopologySecondary] != 1 || roles[engine.TopologyDelayed] != 1 || got.CurrentMemberID == "" {
		t.Fatalf("roles = %v, current = %q", roles, got.CurrentMemberID)
	}
}

func TestIntegrationTopologySeesNewPrimaryAfterStepDown(t *testing.T) {
	c := connectCluster(t, rs3Params())
	ctx, cancel := context.WithTimeout(t.Context(), 90*time.Second)
	defer cancel()
	primaryOf := func() (string, error) {
		got, err := c.Topology(ctx)
		if err != nil {
			return "", err
		}
		for _, m := range got.Groups[0].Members {
			if m.Role == engine.TopologyPrimary {
				return m.ID, nil
			}
		}
		return "", nil
	}
	before, err := primaryOf()
	if err != nil || before == "" {
		t.Fatalf("primary before = %q, %v", before, err)
	}
	t.Cleanup(func() {
		time.Sleep(6 * time.Second)
	})
	_ = c.client.Database("admin").RunCommand(ctx, bson.D{{Key: "replSetStepDown", Value: 20}, {Key: "force", Value: true}}).Err()
	// When election handoff fails, the other electable member waits out the
	// election timeout (10 s by default, plus jitter) before it runs, and a
	// first round can fail too; locally the new primary took up to 21 s.
	const electionWait = 45 * time.Second
	deadline := time.Now().Add(electionWait)
	for time.Now().Before(deadline) {
		if now, err := primaryOf(); err == nil && now != "" && now != before {
			return
		}
		time.Sleep(300 * time.Millisecond)
	}
	t.Fatalf("no new primary within %s of stepping down %s", electionWait, before)
}

func TestIntegrationTopologyOfShardedCluster(t *testing.T) {
	c := connectCluster(t, map[string]string{ParamHosts: env("MONGO_SHARDED_HOSTS", "127.0.0.1:27030")})
	got, err := c.Topology(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	kinds := map[engine.TopologyGroupKind]int{}
	chunks := 0
	for _, g := range got.Groups {
		kinds[g.Kind]++
		for _, d := range g.Details {
			if d.Key == "chunks.queravue.events" {
				chunks++
			}
		}
	}
	if got.Kind != engine.TopologySharded || kinds[engine.TopologyGroupShard] != 2 || kinds[engine.TopologyGroupConfig] != 1 || kinds[engine.TopologyGroupRouters] != 1 {
		t.Fatalf("topology = %+v", got)
	}
	if chunks != 2 {
		t.Fatalf("shards with chunks of queravue.events = %d", chunks)
	}
	balancer := false
	for _, d := range got.Details {
		balancer = balancer || d.Key == "balancer_mode"
	}
	if !balancer || got.CurrentMemberID == "" {
		t.Fatalf("balancer = %v, current = %q, details = %+v", balancer, got.CurrentMemberID, got.Details)
	}
}
