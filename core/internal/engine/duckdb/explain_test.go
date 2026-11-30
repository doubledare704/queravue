//go:build duckdb

package duckdb

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

const explainFixture = `
CREATE TABLE items AS SELECT i AS id, i % 100 AS val, 'item ' || i AS label FROM range(20000) t(i);
CREATE TABLE orders AS SELECT i AS id, i % 20000 AS item_id, i % 97 AS n FROM range(60000) t(i);
CREATE TABLE keyed (id INTEGER PRIMARY KEY, v INTEGER);
INSERT INTO keyed SELECT i, i FROM range(20000) t(i);
`

var explainCases = []struct {
	name, sql string
	mode      engine.ExplainMode
}{
	{"seq_scan_estimate", `SELECT * FROM orders WHERE n = 5`, engine.ExplainEstimate},
	{"key_filter_estimate", `SELECT * FROM keyed WHERE id = 42`, engine.ExplainEstimate},
	{"join_sort_estimate", `SELECT i.label, o.n FROM items i JOIN orders o ON o.item_id = i.id WHERE i.val = 5 ORDER BY o.n`, engine.ExplainEstimate},
	{"aggregate_analyze", `SELECT n, count(*) FROM orders GROUP BY n`, engine.ExplainAnalyze},
	{"join_sort_analyze", `SELECT i.label, o.n FROM items i JOIN orders o ON o.item_id = i.id WHERE i.val = 5 ORDER BY o.n`, engine.ExplainAnalyze},
	{"update_analyze", `UPDATE orders SET n = n + 1 WHERE item_id < 100`, engine.ExplainAnalyze},
}

func explainConn(t *testing.T) (engine.Conn, engine.Explainer) {
	t.Helper()
	c := connectTo(t, map[string]string{ParamPath: MemoryPath})
	runScript(t, c, explainFixture)
	ex, ok := engine.As[engine.Explainer](c)
	if !ok {
		t.Fatal("duckdb conn is not an Explainer")
	}
	return c, ex
}

func explainStmt(ex engine.Explainer, sqlText string, mode engine.ExplainMode) (engine.Plan, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	return ex.Explain(ctx, engine.ExplainRequest{SQL: &engine.SQLExplainTarget{Text: sqlText}, Mode: mode})
}

func TestCaptureExplainPlans(t *testing.T) {
	if !*update {
		t.Skip("run with -update to capture the native plans again")
	}
	_, ex := explainConn(t)
	for _, tc := range explainCases {
		plan, err := explainStmt(ex, tc.sql, tc.mode)
		if err != nil {
			t.Fatalf("%s: %v", tc.name, err)
		}
		name := "duckdb2_" + tc.name
		if err := os.WriteFile(filepath.Join(explainDir, name+".plan.json"), []byte(plan.Raw+"\n"), 0o644); err != nil {
			t.Fatal(err)
		}
		parsed, err := parseCaptured(name, plan.Raw)
		if err != nil {
			t.Fatal(err)
		}
		checkGolden(t, name, parsed)
	}
}

func TestExplainEstimateAndAnalyze(t *testing.T) {
	_, ex := explainConn(t)
	for _, tc := range explainCases {
		t.Run(tc.name, func(t *testing.T) {
			plan, err := explainStmt(ex, tc.sql, tc.mode)
			if err != nil {
				t.Fatal(err)
			}
			result := explain.Analyze(context.Background(), plan, explain.Lookups{})
			if plan.Mode != tc.mode || result.Plan.Root.ID == "" {
				t.Errorf("mode %v, root %+v", plan.Mode, result.Plan.Root)
			}
			if tc.mode == engine.ExplainEstimate && plan.Root.EstimatedRows == nil {
				t.Errorf("estimated plan has no rows: %+v", plan.Root)
			}
			if tc.mode == engine.ExplainAnalyze && plan.Root.ActualTotalMs == nil {
				t.Errorf("analysed plan has no time: %+v", plan.Root)
			}
		})
	}
}

func TestExplainAnalyzeOfAWriteIsRolledBack(t *testing.T) {
	c, ex := explainConn(t)
	plan, err := explainStmt(ex, `UPDATE orders SET n = n + 1000`, engine.ExplainAnalyze)
	if err != nil {
		t.Fatal(err)
	}
	if len(plan.Warnings) != 1 || plan.Warnings[0] != rolledBackWarning {
		t.Errorf("warnings = %v", plan.Warnings)
	}
	if got, _ := query(t, c, `SELECT count(*) FROM orders WHERE n >= 1000`); got.rows[0][0].Int != 0 {
		t.Errorf("%d rows kept the update", got.rows[0][0].Int)
	}
}

func TestExplainAnalyzeRefusesAnOpenTransactionAndKeepsIt(t *testing.T) {
	c, ex := explainConn(t)
	query(t, c, `BEGIN TRANSACTION`)
	query(t, c, `DELETE FROM keyed WHERE id < 10`)
	_, err := explainStmt(ex, `SELECT count(*) FROM keyed`, engine.ExplainAnalyze)
	var engineErr *engine.Error
	if !errors.As(err, &engineErr) || engineErr.Kind != engine.KindUnsupported {
		t.Fatalf("err = %v", err)
	}
	got, _ := query(t, c, `SELECT count(*) FROM keyed`)
	query(t, c, `ROLLBACK`)
	if got.rows[0][0].Int != 19990 {
		t.Errorf("open transaction lost: count = %d", got.rows[0][0].Int)
	}
}

func TestExplainEstimateFlagsALargeScan(t *testing.T) {
	_, ex := explainConn(t)
	plan, err := explainStmt(ex, `SELECT * FROM orders`, engine.ExplainEstimate)
	if err != nil {
		t.Fatal(err)
	}
	result := explain.Analyze(context.Background(), plan, explain.Lookups{})
	for _, f := range result.Findings {
		if f.Kind == explain.FullScanLarge {
			return
		}
	}
	t.Errorf("no FULL_SCAN_LARGE in %+v", result.Findings)
}

func TestExplainReportsSQLErrors(t *testing.T) {
	_, ex := explainConn(t)
	_, err := explainStmt(ex, `SELECT * FROM missing_table`, engine.ExplainEstimate)
	var engineErr *engine.Error
	if !errors.As(err, &engineErr) || engineErr.Kind != engine.KindSQL {
		t.Errorf("err = %v", err)
	}
}
