package redis

import (
	"testing"

	goredis "github.com/redis/go-redis/v9"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const capturedClusterNodes = `07c37dfeb235213a872192d90877d0cd55635b91 127.0.0.1:7001@17001 master - 0 1426238316232 2 connected 5461-10922
67ed2db8d677e59ec4a4cefb06858cf2a1a89fa1 127.0.0.1:7000@17000 myself,master - 0 0 1 connected 0-5460
292f8b365bb7edb5e285caf0b7e6ddc7265d2f4f 127.0.0.1:7003@17003 slave 67ed2db8d677e59ec4a4cefb06858cf2a1a89fa1 0 1426238316232 1 connected
6ec23923021cf3ffec47632106199cb7f496ce01 127.0.0.1:7002@17002 master,fail - 1426238316232 1426238316232 3 disconnected 10923-16383
`

func TestParseClusterNodes(t *testing.T) {
	shards, myself := parseClusterNodes(capturedClusterNodes)
	if myself != "127.0.0.1:7000" || len(shards) != 3 {
		t.Fatalf("myself = %q shards = %d", myself, len(shards))
	}
	topology := buildClusterTopology(shards, myself)
	if topology.Kind != engine.TopologyRedisCluster || topology.CurrentMemberID != "67ed2db8d677e59ec4a4cefb06858cf2a1a89fa1" {
		t.Fatalf("topology = %+v", topology)
	}
	var withReplica engine.TopologyGroup
	for _, g := range topology.Groups {
		if len(g.Members) == 2 {
			withReplica = g
		}
	}
	if withReplica.Details[0].Value != "0-5460" || withReplica.Members[0].Role != engine.TopologyPrimary || withReplica.Members[1].Role != engine.TopologyReplica ||
		withReplica.Members[1].SyncSource != "127.0.0.1:7000" || withReplica.Name != "shard 67ed2db8" {
		t.Fatalf("group = %+v", withReplica)
	}
	failed := 0
	for _, g := range topology.Groups {
		for _, m := range g.Members {
			if !m.Healthy {
				failed++
			}
		}
	}
	if failed != 1 {
		t.Fatalf("unhealthy members = %d", failed)
	}
}

func TestBuildClusterTopologyFromShards(t *testing.T) {
	shards := []goredis.ClusterShard{{
		Slots: []goredis.SlotRange{{Start: 0, End: 100}, {Start: 200, End: 200}},
		Nodes: []goredis.Node{
			{ID: "bbbbbbbbbbbb", IP: "10.0.0.2", Port: 6379, Role: "replica", Health: "online", ReplicationOffset: 5},
			{ID: "aaaaaaaaaaaa", IP: "10.0.0.1", Port: 6379, Role: "master", Health: "online", ReplicationOffset: 9},
		},
	}}
	got := buildClusterTopology(shards, "10.0.0.2:6379")
	g := got.Groups[0]
	if g.Details[0].Value != "0-100,200" || g.Members[0].ID != "aaaaaaaaaaaa" || g.Members[1].SyncSource != "10.0.0.1:6379" || got.CurrentMemberID != "bbbbbbbbbbbb" {
		t.Fatalf("group = %+v current = %q", g, got.CurrentMemberID)
	}
}

func TestBuildReplicationTopology(t *testing.T) {
	master := infoFields("# Replication\r\nrole:master\r\nconnected_slaves:1\r\nslave0:ip=10.0.0.2,port=6379,state=online,offset=100,lag=1\r\n")
	got := buildReplicationTopology(master, "10.0.0.1:6379")
	if got.Kind != engine.TopologyPrimaryReplica || len(got.Groups[0].Members) != 2 || *got.Groups[0].Members[1].LagSeconds != 1 || got.Groups[0].Members[1].Address != "10.0.0.2:6379" {
		t.Fatalf("master = %+v", got)
	}
	replica := infoFields("role:slave\nmaster_host:10.0.0.1\nmaster_port:6379\nmaster_link_status:up\nmaster_last_io_seconds_ago:2\n")
	got = buildReplicationTopology(replica, "10.0.0.2:6379")
	members := got.Groups[0].Members
	if got.Kind != engine.TopologyPrimaryReplica || members[1].Role != engine.TopologyReplica || members[1].SyncSource != "10.0.0.1:6379" || !members[1].Healthy {
		t.Fatalf("replica = %+v", got)
	}
	alone := buildReplicationTopology(infoFields("role:master\nconnected_slaves:0\n"), "h:6379")
	if alone.Kind != engine.TopologyStandalone {
		t.Fatalf("standalone = %+v", alone)
	}
}

func TestBuildSentinelTopology(t *testing.T) {
	master := map[string]string{"ip": "10.0.0.1", "port": "6379", "flags": "master", "quorum": "2"}
	replicas := []map[string]string{
		{"ip": "10.0.0.2", "port": "6379", "flags": "slave", "master-link-status": "ok", "slave-priority": "100", "slave-repl-offset": "50"},
		{"ip": "10.0.0.3", "port": "6379", "flags": "slave,s_down,disconnected"},
	}
	sentinels := []map[string]string{{"ip": "10.0.1.2", "port": "26379", "flags": "sentinel"}}
	got := buildSentinelTopology("mymaster", master, replicas, sentinels, "10.0.1.1:26379")
	if got.Kind != engine.TopologySentinel || len(got.Groups) != 2 || got.CurrentMemberID != "10.0.1.1:26379" {
		t.Fatalf("topology = %+v", got)
	}
	members := got.Groups[0].Members
	if members[0].Role != engine.TopologyPrimary || !members[1].Healthy || members[2].Healthy || *members[1].Priority != 100 {
		t.Fatalf("members = %+v", members)
	}
	if len(got.Groups[1].Members) != 2 || got.Groups[1].Kind != engine.TopologyGroupSentinels || !got.Groups[1].Members[0].IsCurrent {
		t.Fatalf("sentinels = %+v", got.Groups[1])
	}
}

func TestSlowlogEntryToSlowQuery(t *testing.T) {
	q := slowlogEntryToSlowQuery(goredis.SlowLog{ID: 7, Duration: 12500 * 1000, Args: []string{"KEYS", "*"}, ClientAddr: "127.0.0.1:5000"}, "10.0.0.1:7000")
	if q.Fingerprint != "10.0.0.1:7000/7" || q.Text != "KEYS *" || *q.TotalMs != 12.5 || *q.Calls != 1 || q.Source != engine.SlowQuerySlowlog || len(q.Details) != 2 {
		t.Fatalf("query = %+v", q)
	}
	plain := slowlogEntryToSlowQuery(goredis.SlowLog{ID: 3, Args: []string{"GET", "k"}}, "")
	if plain.Fingerprint != "3" || len(plain.Details) != 0 {
		t.Fatalf("plain = %+v", plain)
	}
}

func TestBuildClusterTopologyUsesTLSPortWhenPlainPortIsOff(t *testing.T) {
	shards := []goredis.ClusterShard{{Nodes: []goredis.Node{{ID: "aaaaaaaaaaaa", IP: "10.0.0.1", TLSPort: 6380, Role: "master", Health: "online"}}}}
	got := buildClusterTopology(shards, "10.0.0.1:6380")
	if got.Groups[0].Members[0].Address != "10.0.0.1:6380" || got.CurrentMemberID != "aaaaaaaaaaaa" {
		t.Fatalf("topology = %+v", got)
	}
}
