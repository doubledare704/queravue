//go:build integration

package main

import (
	"fmt"
	"os"
	"strings"
	"testing"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestIntegrationExplainFiftyJoinPlanTime(t *testing.T) {
	if os.Getenv("EXPLAIN_PERF") != "1" {
		t.Skip("set EXPLAIN_PERF=1 to time a 50-join plan (needs the workload tables: cd dev/workload && go run . -engine postgres -setup-only)")
	}
	cc, ctx, stop := startCoreRPC(t.Context(), t, t.TempDir(), "memory")
	defer stop()
	id := monitorPostgresTarget().open(ctx, t, cc)
	client := queravuev1.NewExplainServiceClient(cc)

	var sql strings.Builder
	sql.WriteString("SELECT count(*) FROM workload_users u0")
	for i := 1; i < 51; i++ {
		fmt.Fprintf(&sql, " JOIN workload_users u%d ON u%d.id = u%d.id", i, i, i-1)
	}
	for _, mode := range []queravuev1.ExplainMode{queravuev1.ExplainMode_EXPLAIN_MODE_ESTIMATE, queravuev1.ExplainMode_EXPLAIN_MODE_ANALYZE} {
		var samples []time.Duration
		var nodes int
		for range 10 {
			start := time.Now()
			resp, err := explainWhenFree(ctx, client, &queravuev1.ExplainRequest{
				SessionId: id, Mode: mode,
				Target: &queravuev1.ExplainTarget{Target: &queravuev1.ExplainTarget_Sql{Sql: &queravuev1.SqlExplainTarget{Text: sql.String()}}},
			})
			if err != nil || resp.GetError() != nil {
				t.Fatalf("explain: %v, %v", resp.GetError(), err)
			}
			samples = append(samples, time.Since(start))
			nodes = countNodes(resp.GetPlan().GetRoot())
			if len(samples) == 1 {
				t.Logf("%s: planning %.2f ms server-side, %d nodes", mode, resp.GetPlan().GetPlanningMs(), nodes)
			}
		}
		slowest, total := samples[0], time.Duration(0)
		for _, s := range samples {
			total += s
			slowest = max(slowest, s)
		}
		t.Logf("%s round trip over 10 runs: mean %s, max %s", mode, (total / time.Duration(len(samples))).Round(time.Millisecond), slowest.Round(time.Millisecond))
	}
}

func countNodes(n *queravuev1.PlanNode) int {
	count := 1
	for _, child := range n.GetChildren() {
		count += countNodes(child)
	}
	return count
}
