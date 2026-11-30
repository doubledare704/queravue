//go:build integration

package mssql

import (
	"context"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func connectInsights(t *testing.T) *Conn {
	t.Helper()
	tg := target()
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	conn, err := tg.Engine.Connect(ctx, tg.Config, tg.Secret)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	return conn.(*Conn)
}

func TestIntegrationSlowQueriesFromQueryStats(t *testing.T) {
	c := connectInsights(t)
	ctx, cancel := context.WithTimeout(t.Context(), 60*time.Second)
	defer cancel()
	sql, err := c.live("test")
	if err != nil {
		t.Fatal(err)
	}
	for range 3 {
		rows, err := sql.QueryContext(ctx, "SELECT COUNT_BIG(*) AS qv_slow_marker FROM sys.all_objects a CROSS JOIN sys.all_objects b")
		if err != nil {
			t.Fatal(err)
		}
		for rows.Next() {
		}
		_ = rows.Close()
	}
	sources, err := c.SlowQuerySources(ctx)
	if err != nil || len(sources) != 2 || !sources[0].Available || sources[0].Name != queryStatsSourceName {
		t.Fatalf("sources = %+v, err = %v", sources, err)
	}
	queries, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{})
	if err != nil {
		t.Fatal(err)
	}
	for _, q := range queries {
		if strings.Contains(q.Text, "qv_slow_marker") {
			if !strings.HasPrefix(q.Fingerprint, "0x") || q.Calls == nil || *q.Calls < 3 || q.TotalMs == nil || *q.TotalMs <= 0 || q.LastSeen == nil {
				t.Fatalf("statement = %+v", q)
			}
			return
		}
	}
	t.Fatalf("no statement for the marker among %d rows", len(queries))
}

func TestIntegrationTopologyIsStandalone(t *testing.T) {
	c := connectInsights(t)
	got, err := c.Topology(t.Context())
	if err != nil || got.Kind != engine.TopologyStandalone || len(got.Groups) != 1 || got.Groups[0].Members[0].Version == "" || !got.Groups[0].Members[0].IsCurrent {
		t.Fatalf("topology = %+v, err = %v", got, err)
	}
}
