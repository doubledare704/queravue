//go:build integration

package postgres

import (
	"context"
	"errors"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

func connectInsights(t *testing.T, params map[string]string) *Conn {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 20*time.Second)
	defer cancel()
	_, secret := pgParams()
	c, err := New(VariantPostgres).Connect(ctx, engine.Config{EngineID: IDPostgres, Params: params}, secret)
	if err != nil {
		t.Fatalf("connect: %v (make db-postgres-replica-up for the replica)", err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c.(*Conn)
}

func TestIntegrationSlowQueriesFromStatements(t *testing.T) {
	params, _ := pgParams()
	c := connectInsights(t, params)
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	for range 3 {
		if _, err := c.conn.Exec(ctx, "SELECT pg_sleep(0.05), 'qv-slow-marker'"); err != nil {
			t.Fatal(err)
		}
	}
	sources, err := c.SlowQuerySources(ctx)
	if err != nil || len(sources) != 2 || !sources[0].Available || sources[0].Kind != engine.SlowQueryStatementSummary {
		t.Fatalf("sources = %+v, err = %v", sources, err)
	}
	queries, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{Sources: []engine.SlowQuerySourceKind{engine.SlowQueryStatementSummary}})
	if err != nil {
		t.Fatal(err)
	}
	for _, q := range queries {
		if strings.Contains(q.Text, "qv-slow-marker") || strings.Contains(q.Text, "pg_sleep($1)") {
			if q.Fingerprint == "" || q.Calls == nil || *q.Calls < 3 || q.MeanMs == nil || *q.MeanMs < 40 || q.MaxMs == nil || q.Database != params[ParamDatabase] {
				t.Fatalf("statement = %+v", q)
			}
			return
		}
	}
	t.Fatalf("no statement for the marker among %d rows", len(queries))
}

func TestIntegrationSlowQueriesListRunning(t *testing.T) {
	params, _ := pgParams()
	c := connectInsights(t, params)
	runner := connectInsights(t, params)
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	done := make(chan struct{})
	go func() {
		defer close(done)
		_, _ = runner.conn.Exec(ctx, "SELECT pg_sleep(4), 'qv-running-marker'")
	}()
	time.Sleep(1800 * time.Millisecond)
	queries, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{Sources: []engine.SlowQuerySourceKind{engine.SlowQueryRunning}})
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, q := range queries {
		if strings.Contains(q.Sample, "qv-running-marker") && q.Source == engine.SlowQueryRunning && q.TotalMs != nil && *q.TotalMs >= 1000 {
			found = true
		}
	}
	if !found {
		t.Fatalf("running queries = %+v", queries)
	}
	<-done
}

func TestIntegrationSlowQueriesUnavailableWithoutExtension(t *testing.T) {
	params, _ := pgParams()
	admin := connectInsights(t, params)
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	const name = "qv_no_statements"
	if _, err := admin.conn.Exec(ctx, "DROP DATABASE IF EXISTS "+name); err != nil {
		t.Fatal(err)
	}
	if _, err := admin.conn.Exec(ctx, "CREATE DATABASE "+name); err != nil {
		t.Skipf("cannot create a database: %v", err)
	}
	t.Cleanup(func() { _, _ = admin.conn.Exec(context.Background(), "DROP DATABASE IF EXISTS "+name) })
	c := connectInsights(t, with(params, ParamDatabase, name))
	sources, err := c.SlowQuerySources(ctx)
	if err != nil || sources[0].Available {
		t.Fatalf("sources = %+v, err = %v", sources, err)
	}
	var unavailable *monitorutil.UnavailableError
	if !errors.As(sources[0].Reason, &unavailable) || !strings.Contains(unavailable.Hint, "CREATE EXTENSION pg_stat_statements") {
		t.Fatalf("reason = %v", sources[0].Reason)
	}
	_, err = c.ListSlowQueries(ctx, engine.SlowQueryRequest{Sources: []engine.SlowQuerySourceKind{engine.SlowQueryStatementSummary}})
	if !errors.As(err, &unavailable) {
		t.Fatalf("list err = %v", err)
	}
}

func replicaParams() map[string]string {
	params, _ := pgParams()
	return with(params, ParamPort, env("PG_REPLICA_PORT", "5433"))
}

func env(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

func TestIntegrationTopologyOfPrimaryAndReplica(t *testing.T) {
	params, _ := pgParams()
	primary := connectInsights(t, params)
	replica := connectInsights(t, replicaParams())
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()

	var got engine.Topology
	deadline := time.Now().Add(20 * time.Second)
	for {
		var err error
		if got, err = primary.Topology(ctx); err != nil {
			t.Fatal(err)
		}
		if len(got.Groups[0].Members) == 2 || time.Now().After(deadline) {
			break
		}
		time.Sleep(time.Second)
	}
	if got.Kind != engine.TopologyPrimaryReplica || len(got.Groups[0].Members) != 2 {
		t.Fatalf("primary topology = %+v", got)
	}
	standby := got.Groups[0].Members[1]
	if standby.Role != engine.TopologyReplica || standby.State != "streaming" || !standby.Healthy {
		t.Fatalf("standby = %+v", standby)
	}

	got, err := replica.Topology(ctx)
	if err != nil {
		t.Fatal(err)
	}
	members := got.Groups[0].Members
	if got.Kind != engine.TopologyPrimaryReplica || len(members) != 2 || members[0].Role != engine.TopologyPrimary ||
		members[1].Role != engine.TopologyReplica || !members[1].IsCurrent || members[1].State != "streaming" || members[1].SyncSource == "" {
		t.Fatalf("replica topology = %+v", got)
	}
}
