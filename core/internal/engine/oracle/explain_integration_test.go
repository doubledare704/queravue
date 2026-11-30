//go:build integration

package oracle

import (
	"context"
	"database/sql"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

var explainCases = []struct{ name, sql string }{
	{"full_scan", `SELECT * FROM "million_items" WHERE "label" = 'item 5'`},
	{"index_lookup", `SELECT * FROM "million_items" WHERE "val" = 5`},
	{"index_only", `SELECT COUNT(*) FROM "million_items" WHERE "id" < 1000`},
	{"join_sort", `SELECT c."name", o."total_amount" FROM "customers" c JOIN "orders" o ON o."customer_id" = c."id" ORDER BY o."total_amount" DESC`},
	{"aggregate", `SELECT MOD("val", 10), COUNT(*) FROM "million_items" GROUP BY MOD("val", 10)`},
	{"update", `UPDATE "million_items" SET "label" = 'x' WHERE "val" < 10`},
}

type explainSession struct {
	conn engine.Conn
	ex   engine.Explainer
	ctx  context.Context
}

func openExplainSession(t *testing.T) explainSession {
	t.Helper()
	tg := target()
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	t.Cleanup(cancel)
	c, err := tg.Engine.Connect(ctx, tg.Config, tg.Secret)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	ex, ok := engine.As[engine.Explainer](c)
	if !ok {
		t.Fatal("oracle conn is not an Explainer")
	}
	return explainSession{conn: c, ex: ex, ctx: ctx}
}

func (s explainSession) estimate(sqlText string) (engine.Plan, error) {
	return s.ex.Explain(s.ctx, engine.ExplainRequest{SQL: &engine.SQLExplainTarget{Text: sqlText}, Mode: engine.ExplainEstimate})
}

func (s explainSession) lookups() explain.Lookups {
	l := explain.Lookups{Database: target().Database}
	l.Stats, _ = engine.As[engine.StatsProvider](s.conn)
	l.Indexes, _ = engine.As[engine.IndexManager](s.conn)
	return l
}

func (s explainSession) planTableRows(t *testing.T) int {
	t.Helper()
	conn, err := s.conn.(*Conn).live("test")
	if err != nil {
		t.Fatal(err)
	}
	var n int
	if err := conn.QueryRowContext(s.ctx, `SELECT COUNT(*) FROM plan_table WHERE statement_id LIKE 'QV%'`).Scan(&n); err != nil {
		t.Fatal(err)
	}
	return n
}

func captureRows(t *testing.T, s explainSession, name, sqlText string) {
	t.Helper()
	c := s.conn.(*Conn)
	conn, err := c.live("capture")
	if err != nil {
		t.Fatal(err)
	}
	const id = "QVCAPTURE"
	defer func() {
		_, _ = conn.ExecContext(context.Background(), "DELETE FROM plan_table WHERE statement_id = :1", id)
	}()
	if _, err := conn.ExecContext(s.ctx, "EXPLAIN PLAN SET STATEMENT_ID = '"+id+"' FOR "+sqlText); err != nil {
		t.Fatal(err)
	}
	rows, err := readPlanRows(s.ctx, conn, id)
	if err != nil {
		t.Fatal(err)
	}
	raw, err := json.MarshalIndent(rows, "", "  ")
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(explainDir, name+".plan.json"), append(raw, '\n'), 0o644); err != nil {
		t.Fatal(err)
	}
	plan, _ := planFromRows(rows, "")
	checkGolden(t, name, plan)
}

func TestIntegrationExplainEstimates(t *testing.T) {
	s := openExplainSession(t)
	for _, tc := range explainCases {
		t.Run(tc.name, func(t *testing.T) {
			if *update {
				captureRows(t, s, "ora23_"+tc.name, tc.sql)
			}
			plan, err := s.estimate(tc.sql)
			if err != nil {
				t.Fatal(err)
			}
			if plan.RawFormat != engine.PlanRawText || plan.Raw == "" || plan.Root.EstimatedTotalCost == nil {
				t.Errorf("raw %q, root %+v", plan.Raw, plan.Root)
			}
		})
	}
	if n := s.planTableRows(t); n != 0 {
		t.Errorf("%d PLAN_TABLE rows left behind", n)
	}
}

func TestIntegrationExplainFlagsALargeUnindexedScan(t *testing.T) {
	s := openExplainSession(t)
	plan, err := s.estimate(explainCases[0].sql)
	if err != nil {
		t.Fatal(err)
	}
	kinds := map[explain.FindingKind]bool{}
	for _, f := range explain.Analyze(s.ctx, plan, s.lookups()).Findings {
		kinds[f.Kind] = true
	}
	if !kinds[explain.FullScanLarge] || !kinds[explain.NoIndexForFilter] || !kinds[explain.HottestNode] {
		t.Errorf("findings = %v", kinds)
	}
}

func TestIntegrationExplainInsideATransactionKeepsIt(t *testing.T) {
	s := openExplainSession(t)
	ex, _ := engine.As[engine.Executor](s.conn)
	run := func(sqlText string) {
		t.Helper()
		if _, err := ex.Execute(s.ctx, engine.Statement{SQL: sqlText}, discard{}); err != nil {
			t.Fatalf("%s: %v", sqlText, err)
		}
	}
	run(`SET TRANSACTION READ WRITE`)
	run(`UPDATE "customers" SET "name" = 'Explain Probe' WHERE "id" = 1`)
	if _, err := s.estimate(explainCases[5].sql); err != nil {
		t.Fatal(err)
	}
	var name string
	if err := s.conn.(*Conn).runner(mustLive(t, s)).QueryRowContext(s.ctx, `SELECT "name" FROM "customers" WHERE "id" = 1`).Scan(&name); err != nil {
		t.Fatal(err)
	}
	run(`ROLLBACK`)
	if name != "Explain Probe" {
		t.Errorf("the open transaction was lost: name = %q", name)
	}
	if n := s.planTableRows(t); n != 0 {
		t.Errorf("%d PLAN_TABLE rows left behind", n)
	}
}

func TestIntegrationExplainRefusesAnalyzeAndReportsErrors(t *testing.T) {
	s := openExplainSession(t)
	_, err := s.ex.Explain(s.ctx, engine.ExplainRequest{SQL: &engine.SQLExplainTarget{Text: "SELECT 1 FROM dual"}, Mode: engine.ExplainAnalyze})
	if engine.KindOf(err) != engine.KindUnsupported {
		t.Errorf("analyze err = %v", err)
	}
	if _, err := s.estimate(`SELECT * FROM "no_such_table"`); err == nil {
		t.Error("explaining a missing table did not fail")
	}
	if n := s.planTableRows(t); n != 0 {
		t.Errorf("%d PLAN_TABLE rows left behind", n)
	}
}

func mustLive(t *testing.T, s explainSession) *sql.Conn {
	t.Helper()
	conn, err := s.conn.(*Conn).live("test")
	if err != nil {
		t.Fatal(err)
	}
	return conn
}
