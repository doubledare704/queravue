//go:build integration

package redis

import (
	"context"
	"errors"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

func TestIntegrationSlowQueriesFromSlowlog(t *testing.T) {
	c := connect(t, redisTarget()).(*Conn)
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	client, err := c.client(0)
	if err != nil {
		t.Fatal(err)
	}
	previous, err := client.ConfigGet(ctx, "slowlog-log-slower-than").Result()
	if err != nil {
		t.Skipf("CONFIG is not permitted: %v", err)
	}
	restore := func() {
		_ = client.ConfigSet(context.Background(), "slowlog-log-slower-than", previous["slowlog-log-slower-than"]).Err()
	}
	t.Cleanup(restore)

	if err := client.ConfigSet(ctx, "slowlog-log-slower-than", "-1").Err(); err != nil {
		t.Fatal(err)
	}
	sources, err := c.SlowQuerySources(ctx)
	var unavailable *monitorutil.UnavailableError
	if err != nil || len(sources) != 1 || sources[0].Available || !errors.As(sources[0].Reason, &unavailable) || unavailable.Hint != slowlogEnableHint {
		t.Fatalf("disabled sources = %+v, err = %v", sources, err)
	}

	if err := client.ConfigSet(ctx, "slowlog-log-slower-than", "0").Err(); err != nil {
		t.Fatal(err)
	}
	marker := "qv:slowlog:" + strconv.FormatInt(time.Now().UnixNano(), 10)
	if err := client.Set(ctx, marker, "v", time.Minute).Err(); err != nil {
		t.Fatal(err)
	}
	sources, err = c.SlowQuerySources(ctx)
	if err != nil || !sources[0].Available || sources[0].Kind != engine.SlowQuerySlowlog {
		t.Fatalf("sources = %+v, err = %v", sources, err)
	}
	queries, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{})
	if err != nil {
		t.Fatal(err)
	}
	for _, q := range queries {
		if strings.Contains(q.Text, marker) {
			if q.Fingerprint == "" || *q.Calls != 1 || q.TotalMs == nil || q.LastSeen == nil || q.Source != engine.SlowQuerySlowlog {
				t.Fatalf("entry = %+v", q)
			}
			return
		}
	}
	t.Fatalf("no slowlog entry for the marker among %d entries", len(queries))
}

func TestIntegrationTopologyOfStandalone(t *testing.T) {
	c := connect(t, redisTarget()).(*Conn)
	got, err := c.Topology(t.Context())
	if err != nil || len(got.Groups) != 1 || !got.Groups[0].Members[0].IsCurrent {
		t.Fatalf("topology = %+v, err = %v", got, err)
	}
	if got.Kind != engine.TopologyStandalone && got.Kind != engine.TopologyPrimaryReplica {
		t.Fatalf("kind = %v", got.Kind)
	}
}

func TestIntegrationTopologyOfCluster(t *testing.T) {
	c := connect(t, clusterTarget()).(*Conn)
	got, err := c.Topology(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if got.Kind != engine.TopologyRedisCluster || len(got.Groups) != 3 || got.CurrentMemberID == "" {
		t.Fatalf("topology = %+v", got)
	}
	covered := map[string]bool{}
	for _, g := range got.Groups {
		if g.Kind != engine.TopologyGroupShard || len(g.Members) == 0 || g.Members[0].Role != engine.TopologyPrimary || len(g.Details) == 0 || g.Details[0].Key != "slots" {
			t.Fatalf("shard = %+v", g)
		}
		covered[g.Details[0].Value] = true
	}
	if len(covered) != 3 {
		t.Fatalf("slot ranges = %v", covered)
	}
}

func TestIntegrationSlowQueriesFromClusterNodes(t *testing.T) {
	c := connect(t, clusterTarget()).(*Conn)
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	sources, err := c.SlowQuerySources(ctx)
	if err != nil || len(sources) != 1 {
		t.Fatalf("sources = %+v, err = %v", sources, err)
	}
	if _, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{}); err != nil {
		t.Fatalf("list: %v", err)
	}
}
