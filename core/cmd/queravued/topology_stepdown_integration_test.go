//go:build integration

package main

import (
	"os"
	"strings"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const topologyViewPoll = 5 * time.Second

func TestIntegrationTopologyViewSeesNewPrimaryWithin10sOfStepDown(t *testing.T) {
	hosts := getenvOr("MONGO_RS3_HOSTS", "localhost:27021,localhost:27022")
	if os.Getenv("TOPOLOGY_STEPDOWN") != "1" {
		t.Skip("set TOPOLOGY_STEPDOWN=1 with make db-mongo-rs3-up to time rs.stepDown() through the view's 5 s poll")
	}
	cc, ctx, stop := startCoreRPC(t.Context(), t, t.TempDir(), "memory")
	defer stop()
	target := monitorTarget{"mongodb", map[string]string{"hosts": hosts, "replica_set": "rs3"}, ""}
	id := target.open(ctx, t, cc)
	client := queravuev1.NewMonitorServiceClient(cc)
	direct, err := mongo.Connect(options.Client().ApplyURI("mongodb://" + strings.Join(strings.Split(hosts, ","), ",") + "/?replicaSet=rs3"))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = direct.Disconnect(t.Context()) }()

	primary := func() string {
		got, err := client.GetTopology(ctx, &queravuev1.GetTopologyRequest{SessionId: id})
		if err != nil || got.GetError() != nil {
			return ""
		}
		for _, group := range got.GetTopology().GetGroups() {
			for _, member := range group.GetMembers() {
				if member.GetRole() == queravuev1.TopologyRole_TOPOLOGY_ROLE_PRIMARY {
					return member.GetAddress()
				}
			}
		}
		return ""
	}
	for _, forced := range []bool{false, false, false, true} {
		before := primary()
		if before == "" {
			t.Fatal("no primary before the step-down")
		}
		start := time.Now()
		_ = direct.Database("admin").RunCommand(ctx, bson.D{{Key: "replSetStepDown", Value: 15}, {Key: "force", Value: forced}}).Err()
		var election time.Duration
		for election == 0 {
			time.Sleep(250 * time.Millisecond)
			if now := primary(); now != "" && now != before {
				election = time.Since(start)
			}
			if time.Since(start) > 30*time.Second {
				t.Fatal("no new primary within 30 s")
			}
		}
		worst := election + topologyViewPoll
		t.Logf("force=%t: core reports the new primary %s after the step-down; a view polling every %s shows it within %s at worst", forced, election.Round(10*time.Millisecond), topologyViewPoll, worst.Round(10*time.Millisecond))
		if !forced && worst > 10*time.Second {
			t.Errorf("the view would take up to %s", worst)
		}
		time.Sleep(20 * time.Second)
	}
}
