//go:build integration

package mysql

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

func TestIntegrationSlowQueriesFromDigests(t *testing.T) {
	for _, tg := range []struct {
		name string
		v    Variant
		pfx  string
		port string
	}{{"mysql", VariantMySQL, "MYSQL", "3306"}, {"mariadb", VariantMariaDB, "MARIADB", "3307"}} {
		t.Run(tg.name, func(t *testing.T) {
			target := target(tg.v, tg.pfx, tg.port, "queravue", "queravue", tg.name)
			ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
			defer cancel()
			conn, err := target.Engine.Connect(ctx, target.Config, target.Secret)
			if err != nil {
				t.Fatal(err)
			}
			defer func() { _ = conn.Close() }()
			c := conn.(*Conn)
			sql, err := c.live("test")
			if err != nil {
				t.Fatal(err)
			}
			for range 3 {
				rows, err := sql.QueryContext(ctx, "SELECT SLEEP(0.05) AS qv_slow_marker")
				if err != nil {
					t.Fatal(err)
				}
				for rows.Next() {
				}
				_ = rows.Close()
			}
			sources, err := c.SlowQuerySources(ctx)
			if err != nil || len(sources) != 1 {
				t.Fatalf("sources = %+v, err = %v", sources, err)
			}
			if !sources[0].Available {
				var unavailable *monitorutil.UnavailableError
				var grant *monitorutil.GrantError
				if !errors.As(sources[0].Reason, &unavailable) && !errors.As(sources[0].Reason, &grant) {
					t.Fatalf("reason = %v", sources[0].Reason)
				}
				if unavailable == nil {
					t.Skipf("digest summary not readable: %v", sources[0].Reason)
				}
				if unavailable.Hint == "" {
					t.Fatalf("unavailable without a hint: %v", unavailable)
				}
				if _, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{}); !errors.As(err, &unavailable) {
					t.Fatalf("list err = %v", err)
				}
				return
			}
			queries, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{})
			if err != nil {
				t.Fatal(err)
			}
			for _, q := range queries {
				if strings.Contains(q.Text, "qv_slow_marker") {
					if q.Fingerprint == "" || q.Calls == nil || *q.Calls < 3 || q.MeanMs == nil || *q.MeanMs < 40 || q.TotalMs == nil || q.LastSeen == nil {
						t.Fatalf("digest = %+v", q)
					}
					return
				}
			}
			t.Fatalf("no digest for the marker among %d rows", len(queries))
		})
	}
}

func TestIntegrationTopologyStandalone(t *testing.T) {
	target := target(VariantMySQL, "MYSQL", "3306", "queravue", "queravue", "MySQL")
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	conn, err := target.Engine.Connect(ctx, target.Config, target.Secret)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()
	got, err := conn.(*Conn).Topology(ctx)
	var grant *monitorutil.GrantError
	if errors.As(err, &grant) {
		t.Skipf("replication grants missing: %v", err)
	}
	if err != nil || got.Kind != engine.TopologyStandalone || len(got.Groups[0].Members) != 1 || got.Groups[0].Members[0].Version == "" {
		t.Fatalf("topology = %+v, err = %v", got, err)
	}
}
