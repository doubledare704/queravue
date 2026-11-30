//go:build integration

package clickhouse

import (
	"context"
	"os"
	"path/filepath"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

var explainFixture = []string{
	`DROP TABLE IF EXISTS qx_events`,
	`DROP TABLE IF EXISTS qx_users`,
	`CREATE TABLE qx_events (id UInt64, user_id UInt32, kind String, ts DateTime,
	   INDEX kind_idx kind TYPE bloom_filter GRANULARITY 1) ENGINE = MergeTree ORDER BY (user_id, ts)`,
	`CREATE TABLE qx_users (id UInt32, name String) ENGINE = MergeTree ORDER BY id`,
	`INSERT INTO qx_events SELECT number, number % 5000, ['a', 'b', 'c'][number % 3 + 1], toDateTime('2026-01-01') + number FROM numbers(200000)`,
	`INSERT INTO qx_users SELECT number, concat('u', toString(number)) FROM numbers(5000)`,
}

var explainCases = []struct{ name, sql string }{
	{"full_scan", `SELECT kind, count() FROM qx_events WHERE id % 7 = 0 GROUP BY kind`},
	{"primary_key", `SELECT count() FROM qx_events WHERE user_id < 100`},
	{"join_sort", `SELECT u.name, count() FROM qx_events e JOIN qx_users u ON u.id = e.user_id WHERE e.user_id < 100 GROUP BY u.name ORDER BY 2 DESC LIMIT 5`},
	{"union", `SELECT kind FROM qx_events WHERE kind = 'b' UNION ALL SELECT name FROM qx_users`},
}

func explainSession(t *testing.T) (engine.Conn, engine.Explainer, context.Context) {
	t.Helper()
	c, ctx := connect(t)
	ex, _ := engine.As[engine.Executor](c)
	for _, stmt := range explainFixture {
		if _, err := ex.Execute(ctx, engine.Statement{SQL: stmt}, &collectRows{}); err != nil {
			t.Fatalf("%s: %v", stmt, err)
		}
	}
	t.Cleanup(func() {
		for _, table := range []string{"qx_events", "qx_users"} {
			_, _ = ex.Execute(context.Background(), engine.Statement{SQL: "DROP TABLE IF EXISTS " + table}, &collectRows{})
		}
	})
	explainer, ok := engine.As[engine.Explainer](c)
	if !ok {
		t.Fatal("clickhouse conn is not an Explainer")
	}
	return c, explainer, ctx
}

func explainEstimate(ctx context.Context, ex engine.Explainer, sqlText string) (engine.Plan, error) {
	return ex.Explain(ctx, engine.ExplainRequest{SQL: &engine.SQLExplainTarget{Text: sqlText}, Mode: engine.ExplainEstimate})
}

func TestIntegrationExplainEstimates(t *testing.T) {
	_, ex, ctx := explainSession(t)
	for _, tc := range explainCases {
		t.Run(tc.name, func(t *testing.T) {
			plan, err := explainEstimate(ctx, ex, tc.sql)
			if err != nil {
				t.Fatal(err)
			}
			if *update {
				if err := os.WriteFile(filepath.Join(explainDir, "ch263_"+tc.name+".plan.json"), []byte(plan.Raw+"\n"), 0o644); err != nil {
					t.Fatal(err)
				}
				parsed, err := parsePlanJSON(plan.Raw)
				if err != nil {
					t.Fatal(err)
				}
				checkGolden(t, "ch263_"+tc.name, parsed)
			}
			if result := explain.Analyze(ctx, plan, explain.Lookups{}); result.Plan.Root.ID == "" {
				t.Errorf("root = %+v", result.Plan.Root)
			}
		})
	}
}

func TestIntegrationExplainReadsIndexesAndRows(t *testing.T) {
	_, ex, ctx := explainSession(t)
	plan, err := explainEstimate(ctx, ex, explainCases[1].sql)
	if err != nil {
		t.Fatal(err)
	}
	var read *engine.PlanNode
	explain.Walk(&plan.Root, func(n *engine.PlanNode) {
		if n.Object == "qx_events" {
			read = n
		}
	})
	if read == nil || read.Operation != engine.PlanIndexScan || read.EstimatedRows == nil || *read.EstimatedRows >= 200000 {
		t.Fatalf("read = %+v", read)
	}
}

func TestIntegrationExplainFlagsALargeScan(t *testing.T) {
	_, ex, ctx := explainSession(t)
	plan, err := explainEstimate(ctx, ex, explainCases[0].sql)
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range explain.Analyze(ctx, plan, explain.Lookups{}).Findings {
		if f.Kind == explain.FullScanLarge {
			return
		}
	}
	t.Errorf("no FULL_SCAN_LARGE on a 200,000-row scan: %+v", plan.Root)
}

func TestIntegrationExplainRefusesAnalyzeAndReportsErrors(t *testing.T) {
	_, ex, ctx := explainSession(t)
	_, err := ex.Explain(ctx, engine.ExplainRequest{SQL: &engine.SQLExplainTarget{Text: "SELECT 1"}, Mode: engine.ExplainAnalyze})
	if engine.KindOf(err) != engine.KindUnsupported {
		t.Errorf("analyze err = %v", err)
	}
	if _, err := explainEstimate(ctx, ex, "SELECT * FROM no_such_table"); engine.KindOf(err) != engine.KindNotFound {
		t.Errorf("missing table err = %v", err)
	}
	if _, err := explainEstimate(ctx, ex, "INSERT INTO qx_users SELECT * FROM qx_users"); engine.KindOf(err) != engine.KindSQL {
		t.Errorf("insert err = %v", err)
	}
}
