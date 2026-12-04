package mongo

import (
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestBuildReplicaSetGroup(t *testing.T) {
	t0 := time.Unix(1700000000, 0)
	delay := int64(5)
	status := replStatus{Set: "rs3", Members: []replStatusMember{
		{ID: 0, Name: "localhost:27021", Health: 1, State: 1, StateStr: "PRIMARY", Uptime: 100, OptimeDate: t0},
		{ID: 1, Name: "localhost:27022", Health: 1, State: 2, StateStr: "SECONDARY", Uptime: 90, OptimeDate: t0.Add(-2 * time.Second), SyncSourceHost: "localhost:27021"},
		{ID: 2, Name: "localhost:27023", Health: 1, State: 2, StateStr: "SECONDARY", OptimeDate: t0.Add(-5 * time.Second)},
		{ID: 3, Name: "arb:27024", Health: 1, State: 7, StateStr: "ARBITER"},
		{ID: 4, Name: "down:27025", Health: 0, State: 8, StateStr: "(not reachable/healthy)", OptimeDate: t0.Add(-time.Hour)},
	}}
	config := replConfig{Members: []replConfigMember{
		{ID: 0, Host: "localhost:27021", Priority: 2, Votes: 1},
		{ID: 1, Host: "localhost:27022", Priority: 1, Votes: 1},
		{ID: 2, Host: "localhost:27023", Priority: 0, Votes: 1, Hidden: true, SecondaryDelaySecs: &delay},
		{ID: 3, Host: "arb:27024", ArbiterOnly: true, Votes: 1},
		{ID: 4, Host: "down:27025", Priority: 1, Votes: 1},
	}}
	group, current := buildReplicaSetGroup(status, config, "localhost:27022")
	if current != "localhost:27022" || group.Name != "rs3" || group.Kind != engine.TopologyGroupReplicaSet || len(group.Members) != 5 {
		t.Fatalf("group = %+v current = %q", group, current)
	}
	wantRoles := []engine.TopologyRole{engine.TopologyPrimary, engine.TopologySecondary, engine.TopologyDelayed, engine.TopologyArbiter, engine.TopologySecondary}
	for i, m := range group.Members {
		if m.Role != wantRoles[i] {
			t.Errorf("member %s role = %v, want %v", m.ID, m.Role, wantRoles[i])
		}
	}
	secondary := group.Members[1]
	if *secondary.LagSeconds != 2 || secondary.SyncSource != "localhost:27021" || !secondary.IsCurrent || *secondary.Priority != 1 || *secondary.Votes != 1 || *secondary.UptimeSeconds != 90 {
		t.Fatalf("secondary = %+v", secondary)
	}
	if *group.Members[0].LagSeconds != 0 || *group.Members[2].LagSeconds != 5 || len(group.Members[2].Details) != 2 {
		t.Fatalf("primary/delayed = %+v %+v", group.Members[0], group.Members[2])
	}
	if down := group.Members[4]; down.Healthy || down.LagSeconds != nil || down.UptimeSeconds != nil {
		t.Fatalf("down = %+v", down)
	}
}

func TestBuildReplicaSetGroupWithoutPrimaryLeavesLagUnset(t *testing.T) {
	t0 := time.Unix(1700000000, 0)
	group, _ := buildReplicaSetGroup(replStatus{Set: "rs", Members: []replStatusMember{
		{Name: "a:1", Health: 1, State: 2, StateStr: "SECONDARY", OptimeDate: t0}}}, replConfig{}, "")
	if group.Members[0].LagSeconds != nil || group.Members[0].Priority != nil {
		t.Fatalf("member = %+v", group.Members[0])
	}
}

func TestBuildShardedTopology(t *testing.T) {
	up := int64(60)
	got := buildShardedTopology(shardedLayout{
		shards:  []shardInfo{{ID: "shard1RS", Host: "shard1RS/s1a:27018,s1b:27018"}, {ID: "shard2RS", Host: "shard2RS/s2a:27018"}},
		routers: []routerInfo{{ID: "mongos1:27017", Version: "8.0.4", Up: up}}, configDB: "cfgRS/cfg1:27019,cfg2:27019",
		currentRouter: "mongos1:27017", balancerMode: "full",
		chunks: map[string]map[string]int64{"shard1RS": {"queravue.events": 4, "queravue.logs": 9}, "shard2RS": {"queravue.events": 3}},
	})
	if got.Kind != engine.TopologySharded || got.CurrentMemberID != "mongos1:27017" || len(got.Groups) != 4 {
		t.Fatalf("topology = %+v", got)
	}
	if got.Details[0].Key != "balancer_mode" || got.Details[0].Value != "full" {
		t.Fatalf("details = %+v", got.Details)
	}
	kinds := []engine.TopologyGroupKind{engine.TopologyGroupRouters, engine.TopologyGroupConfig, engine.TopologyGroupShard, engine.TopologyGroupShard}
	for i, g := range got.Groups {
		if g.Kind != kinds[i] {
			t.Errorf("group %d kind = %v", i, g.Kind)
		}
	}
	if got.Groups[1].Name != "cfgRS" || len(got.Groups[1].Members) != 2 || got.Groups[1].Members[0].Role != engine.TopologyConfig {
		t.Fatalf("config = %+v", got.Groups[1])
	}
	shard1 := got.Groups[2]
	if len(shard1.Members) != 2 || shard1.Details[0].Value != "13" || shard1.Details[1].Key != "chunks.queravue.logs" {
		t.Fatalf("shard1 = %+v", shard1)
	}
	if !got.Groups[0].Members[0].IsCurrent || *got.Groups[0].Members[0].UptimeSeconds != 60 {
		t.Fatalf("router = %+v", got.Groups[0].Members[0])
	}
}

func TestBuildReplicaSetGroupIgnoresEpochOptime(t *testing.T) {
	t0 := time.Unix(1700000000, 0)
	group, _ := buildReplicaSetGroup(replStatus{Set: "rs", Members: []replStatusMember{
		{Name: "a:1", Health: 1, State: 1, StateStr: "PRIMARY", OptimeDate: t0},
		{Name: "b:1", Health: 1, State: 5, StateStr: "STARTUP2", OptimeDate: time.Unix(0, 0)}}}, replConfig{}, "")
	if group.Members[1].LagSeconds != nil {
		t.Fatalf("lag = %v", *group.Members[1].LagSeconds)
	}
}

func TestChunkMatchFilter(t *testing.T) {
	uuid := bson.RawValue{Type: bson.TypeBinary, Value: []byte{4, 1, 2, 3, 4}}
	if got := chunkMatchFilter(bson.A{uuid}, nil); len(got) != 1 || got[0].Key != "uuid" {
		t.Fatalf("uuid only = %v", got)
	}
	if got := chunkMatchFilter(nil, bson.A{"db.c"}); len(got) != 1 || got[0].Key != "ns" {
		t.Fatalf("ns only = %v", got)
	}
	if got := chunkMatchFilter(bson.A{uuid}, bson.A{"db.c"}); len(got) != 1 || got[0].Key != "$or" {
		t.Fatalf("mixed = %v", got)
	}
}
