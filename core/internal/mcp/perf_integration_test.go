//go:build integration

package mcp

import (
	"context"
	"os"
	"runtime"
	"slices"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
)

const (
	perfSQL        = "SELECT g AS id, md5(g::text) AS hash, (g * 1.5)::numeric(10,2) AS amount, now() AS at FROM generate_series(1, 1000) g"
	perfIterations = 300
	perfWarmup     = 20
)

type perfRowCounter struct{ rows int }

func (*perfRowCounter) Columns([]engine.Column) error { return nil }
func (s *perfRowCounter) Batch(b [][]engine.Value) error {
	s.rows += len(b)
	return nil
}

type timing struct {
	p50, p95 time.Duration
	alloc    uint64
}

func measure(iterations int, run func()) timing {
	for range perfWarmup {
		run()
	}
	runtime.GC()
	var before, after runtime.MemStats
	runtime.ReadMemStats(&before)
	took := make([]time.Duration, iterations)
	for i := range took {
		began := time.Now()
		run()
		took[i] = time.Since(began)
	}
	runtime.ReadMemStats(&after)
	slices.Sort(took)
	return timing{p50: took[len(took)/2], p95: took[len(took)*95/100], alloc: (after.TotalAlloc - before.TotalAlloc) / uint64(iterations)}
}

func TestIntegrationPerfRunQueryOverhead(t *testing.T) {
	if os.Getenv("MCP_PERF") == "" {
		t.Skip("MCP_PERF=1 runs the run_query overhead measurement")
	}
	e := postgres.New(postgres.VariantPostgres)
	conn := connectLive(t, e, engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
		postgres.ParamHost: env("PG_HOST", "127.0.0.1"), postgres.ParamPort: env("PG_PORT", "5432"),
		postgres.ParamUser: env("PG_USER", "queravue"), postgres.ParamDatabase: env("PG_DB", "queravue"), postgres.ParamSSLMode: "disable",
	}}, env("PG_PASSWORD", "queravue"))
	h := liveHarness(t, e, conn, connections.McpAccessRead)
	executor, _ := engine.As[engine.Executor](conn)

	direct := measure(perfIterations, func() {
		sink := &perfRowCounter{}
		if _, err := executor.Execute(context.Background(), engine.Statement{SQL: perfSQL}, sink); err != nil || sink.rows != 1000 {
			t.Fatalf("direct: %d rows, %v", sink.rows, err)
		}
	})
	var replyBytes int
	tool := measure(perfIterations, func() {
		res := h.call("run_query", map[string]any{"connection": "live", "sql": perfSQL, "limit": 1000})
		if res.IsError {
			t.Fatalf("run_query: %s", text(res))
		}
		replyBytes = len(text(res))
	})
	t.Logf("direct Execute, 1,000 rows:  p50 %v  p95 %v  allocated %.2f MiB/call", direct.p50, direct.p95, float64(direct.alloc)/(1<<20))
	t.Logf("run_query, in-memory MCP:    p50 %v  p95 %v  allocated %.2f MiB/call  reply %d KiB", tool.p50, tool.p95, float64(tool.alloc)/(1<<20), replyBytes>>10)
	t.Logf("overhead:                    p50 %v  p95 %v  allocated %.2f MiB/call", tool.p50-direct.p50, tool.p95-direct.p95, float64(tool.alloc-min(tool.alloc, direct.alloc))/(1<<20))
}
