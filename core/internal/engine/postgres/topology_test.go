package postgres

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestBuildTopology(t *testing.T) {
	lag := 0.25
	bytes := int64(1024)
	uptime := uint64(90)
	cases := []struct {
		name      string
		self      serverFacts
		standbys  []standbyRow
		receiver  *walReceiverRow
		kind      engine.TopologyKind
		roles     []engine.TopologyRole
		wantState string
	}{
		{name: "standalone", self: serverFacts{version: "17.2", address: "10.0.0.1:5432"}, kind: engine.TopologyStandalone,
			roles: []engine.TopologyRole{engine.TopologyPrimary}, wantState: "primary"},
		{name: "primary with standby", self: serverFacts{version: "17.2", address: "10.0.0.1:5432", uptimeSeconds: &uptime},
			standbys: []standbyRow{{name: "walreceiver", address: "10.0.0.2", state: "streaming", syncState: "async", lagSeconds: &lag, lagBytes: &bytes}},
			kind:     engine.TopologyPrimaryReplica, roles: []engine.TopologyRole{engine.TopologyPrimary, engine.TopologyReplica}, wantState: "primary"},
		{name: "standby", self: serverFacts{inRecovery: true, address: "10.0.0.2:5432", replayLagSecs: &lag},
			receiver: &walReceiverRow{status: "streaming", senderHost: "10.0.0.1", senderPort: 5432},
			kind:     engine.TopologyPrimaryReplica, roles: []engine.TopologyRole{engine.TopologyPrimary, engine.TopologyReplica}, wantState: "streaming"},
		{name: "standby without receiver row", self: serverFacts{inRecovery: true}, kind: engine.TopologyPrimaryReplica,
			roles: []engine.TopologyRole{engine.TopologyReplica}, wantState: "standby"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got := buildTopology(tc.self, tc.standbys, tc.receiver)
			if got.Kind != tc.kind || len(got.Groups) != 1 {
				t.Fatalf("topology = %+v", got)
			}
			members := got.Groups[0].Members
			if len(members) != len(tc.roles) {
				t.Fatalf("members = %+v", members)
			}
			var current *engine.TopologyMember
			for i, m := range members {
				if m.Role != tc.roles[i] {
					t.Errorf("member %d role = %v, want %v", i, m.Role, tc.roles[i])
				}
				if m.IsCurrent {
					current = &members[i]
				}
			}
			if current == nil || current.ID != got.CurrentMemberID || current.State != tc.wantState {
				t.Fatalf("current = %+v", current)
			}
		})
	}
}

func TestBuildTopologyStandbyDetails(t *testing.T) {
	lag := 1.5
	bytes := int64(2048)
	got := buildTopology(serverFacts{address: "p:5432"}, []standbyRow{{name: "r1", address: "r", state: "streaming", syncState: "sync", lagSeconds: &lag, lagBytes: &bytes}}, nil)
	replica := got.Groups[0].Members[1]
	if replica.LagSeconds == nil || *replica.LagSeconds != 1.5 || replica.SyncSource != "p:5432" || !replica.Healthy || len(replica.Details) != 2 {
		t.Fatalf("replica = %+v", replica)
	}
}
