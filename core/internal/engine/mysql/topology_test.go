package mysql

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var capturedSelf = serverIdentity{serverID: "2", address: "replica-1:3306", version: "8.4.0"}

func TestBuildTopologyStandalone(t *testing.T) {
	got := buildTopology(capturedSelf, nil, nil)
	if got.Kind != engine.TopologyStandalone || len(got.Groups[0].Members) != 1 || got.Groups[0].Members[0].Role != engine.TopologyPrimary {
		t.Fatalf("topology = %+v", got)
	}
}

func TestBuildTopologySourceWithReplicas(t *testing.T) {
	replicas := []map[string]string{
		{"server_id": "2", "host": "replica-1", "port": "3306", "source_id": "1"},
		{"server_id": "3", "host": "", "port": "3306", "source_id": "1"},
	}
	got := buildTopology(serverIdentity{serverID: "1", address: "source:3306"}, replicas, nil)
	members := got.Groups[0].Members
	if got.Kind != engine.TopologyPrimaryReplica || len(members) != 3 || members[1].Address != "replica-1:3306" || members[2].Address != "" {
		t.Fatalf("topology = %+v", got)
	}
	if members[1].Role != engine.TopologyReplica || members[1].SyncSource != "source:3306" {
		t.Fatalf("replica = %+v", members[1])
	}
}

func TestBuildTopologyReplicaStatusNames(t *testing.T) {
	cases := []struct {
		name    string
		row     map[string]string
		healthy bool
		lag     *float64
		source  string
	}{
		{"mysql 8.4", map[string]string{"source_host": "source", "source_port": "3306", "replica_io_running": "Yes", "replica_sql_running": "Yes", "seconds_behind_source": "3"}, true, ptr(3), "source:3306"},
		{"legacy names", map[string]string{"master_host": "m", "master_port": "3307", "slave_io_running": "Yes", "slave_sql_running": "No", "seconds_behind_master": "NULL"}, false, nil, "m:3307"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got := buildTopology(capturedSelf, nil, []map[string]string{tc.row})
			members := got.Groups[0].Members
			replica := members[len(members)-1]
			if members[0].Address != tc.source || replica.Role != engine.TopologyReplica || replica.Healthy != tc.healthy || replica.SyncSource != tc.source {
				t.Fatalf("topology = %+v", got)
			}
			if (tc.lag == nil) != (replica.LagSeconds == nil) || tc.lag != nil && *tc.lag != *replica.LagSeconds {
				t.Fatalf("lag = %v", replica.LagSeconds)
			}
		})
	}
}

func ptr(v float64) *float64 { return &v }
