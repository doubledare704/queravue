//go:build integration

package mysql

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
)

type explainTarget struct {
	name    string
	variant Variant
	prefix  string
	port    string
	user    string
	pass    string
	product string
}

var explainTargets = []explainTarget{
	{"mysql", VariantMySQL, "MYSQL", "3306", "root", "queravue", "my"},
	{"mariadb", VariantMariaDB, "MARIADB", "3307", "root", "queravue", "maria"},
	{"tidb", VariantTiDB, "TIDB", "4000", "root", "", "tidb"},
}

type explainSession struct {
	conn   engine.Conn
	exec   engine.Executor
	target explainTarget
}

func openExplainSession(t *testing.T, tg explainTarget) explainSession {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	e := New(tg.variant)
	cfg := engine.Config{EngineID: e.Descriptor().ID, Params: map[string]string{
		ParamHost: env(tg.prefix+"_HOST", "127.0.0.1"), ParamPort: env(tg.prefix+"_PORT", tg.port),
		ParamUser: env(tg.prefix+"_ROOT_USER", tg.user), ParamTLS: "disable",
	}}
	conn, err := e.Connect(ctx, cfg, engine.NewSecret(env(tg.prefix+"_ROOT_PASSWORD", tg.pass)))
	if err != nil {
		t.Fatalf("connect %s: %v (is `make db-up` running?)", tg.name, err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	exec, _ := engine.As[engine.Executor](conn)
	s := explainSession{conn: conn, exec: exec, target: tg}
	s.run(t, "DROP DATABASE IF EXISTS explain_it")
	t.Cleanup(func() { s.run(t, "DROP DATABASE IF EXISTS explain_it") })
	for _, stmt := range explainFixture() {
		s.run(t, stmt)
	}
	s.run(t, "USE explain_it")
	if tg.variant == VariantMySQL {
		s.run(t, "SET SESSION information_schema_stats_expiry = 0")
	}
	return s
}

const digits = "(SELECT 0 AS d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9)"

func explainFixture() []string {
	numbers := fmt.Sprintf("SELECT a.d + 10 * b.d + 100 * c.d + 1000 * e.d + 10000 * f.d + 1 AS n FROM %[1]s a, %[1]s b, %[1]s c, %[1]s e, %[1]s f", digits)
	return []string{
		"CREATE DATABASE explain_it",
		"CREATE TABLE explain_it.customers (id INT PRIMARY KEY, name VARCHAR(40), region VARCHAR(10))",
		"CREATE TABLE explain_it.orders (id INT PRIMARY KEY, customer_id INT, status VARCHAR(10), total DECIMAL(10,2), KEY orders_customer (customer_id))",
		"INSERT INTO explain_it.customers SELECT n, CONCAT('c', n), IF(n % 2, 'eu', 'us') FROM (" + numbers + ") nums WHERE n <= 500",
		"INSERT INTO explain_it.orders SELECT n, 1 + n % 500, IF(n % 3, 'open', 'done'), n / 10 FROM (" + numbers + ") nums WHERE n <= 20000",
		"ANALYZE TABLE explain_it.customers",
		"ANALYZE TABLE explain_it.orders",
	}
}

type discardSink struct{}

func (discardSink) Columns([]engine.Column) error { return nil }
func (discardSink) Batch([][]engine.Value) error  { return nil }

type textSink struct{ cells []string }

func (*textSink) Columns([]engine.Column) error { return nil }
func (s *textSink) Batch(rows [][]engine.Value) error {
	for _, v := range rows[0] {
		s.cells = append(s.cells, fmt.Sprintf("%d/%s", v.Int, v.Str))
	}
	return nil
}

func (s explainSession) run(t *testing.T, sql string) {
	t.Helper()
	if _, err := s.exec.Execute(context.Background(), engine.Statement{SQL: sql}, discardSink{}); err != nil {
		t.Fatalf("%s: %v", sql, err)
	}
}

func (s explainSession) explain(ctx context.Context, sql string, mode engine.ExplainMode) (engine.Plan, error) {
	ex, _ := engine.As[engine.Explainer](s.conn)
	return ex.Explain(ctx, engine.ExplainRequest{SQL: &engine.SQLExplainTarget{Text: sql}, Mode: mode})
}

func (s explainSession) lookups() explain.Lookups {
	stats, _ := engine.As[engine.StatsProvider](s.conn)
	indexes, _ := engine.As[engine.IndexManager](s.conn)
	return explain.Lookups{Stats: stats, Indexes: indexes, Database: "explain_it"}
}

func (s explainSession) digest(t *testing.T) string {
	t.Helper()
	sink := &textSink{}
	if _, err := s.exec.Execute(context.Background(), engine.Statement{SQL: "SELECT COUNT(*), SUM(total) FROM explain_it.orders"}, sink); err != nil {
		t.Fatal(err)
	}
	return strings.Join(sink.cells, " ")
}

func forEachTarget(t *testing.T, fn func(t *testing.T, s explainSession)) {
	for _, tg := range explainTargets {
		t.Run(tg.name, func(t *testing.T) { fn(t, openExplainSession(t, tg)) })
	}
}

const joinSortQuery = "SELECT c.name, o.total FROM explain_it.customers c JOIN explain_it.orders o ON o.customer_id = c.id WHERE c.region = 'eu' ORDER BY o.total DESC"

func TestIntegrationExplainEstimateAndAnalyze(t *testing.T) {
	forEachTarget(t, func(t *testing.T, s explainSession) {
		for _, mode := range []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze} {
			plan, err := s.explain(context.Background(), joinSortQuery, mode)
			if err != nil {
				t.Fatalf("mode %d: %v", mode, err)
			}
			if plan.Mode != mode || plan.Raw == "" || plan.Root.Label == "" {
				t.Fatalf("mode %d: plan = %+v", mode, plan)
			}
			measured := false
			explain.Walk(&plan.Root, func(n *engine.PlanNode) { measured = measured || n.ActualRows != nil })
			if measured != (mode == engine.ExplainAnalyze) {
				t.Errorf("mode %d: measured = %v", mode, measured)
			}
		}
	})
}

func TestIntegrationExplainAnalyzeOfWritesLeavesDataUnchanged(t *testing.T) {
	forEachTarget(t, func(t *testing.T, s explainSession) {
		before := s.digest(t)
		for _, sql := range []string{
			"UPDATE explain_it.orders SET total = total + 1 WHERE status = 'open'",
			"DELETE FROM explain_it.orders WHERE id > 10",
			"UPDATE explain_it.orders o JOIN explain_it.customers c ON c.id = o.customer_id SET o.total = o.total + 1 WHERE c.region = 'eu'",
			"INSERT INTO explain_it.orders SELECT id + 100000, customer_id, status, total FROM explain_it.orders WHERE id < 50",
		} {
			for _, mode := range []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze} {
				plan, err := s.explain(context.Background(), sql, mode)
				if err != nil {
					t.Fatalf("%s mode %d: %v", sql, mode, err)
				}
				if plan.Mode == engine.ExplainAnalyze && !strings.Contains(strings.Join(plan.Warnings, " "), "rolled back") {
					t.Errorf("%s: no rollback warning: %v", sql, plan.Warnings)
				}
				if got := s.digest(t); got != before {
					t.Fatalf("%s mode %d changed the table: %s, was %s", sql, mode, got, before)
				}
			}
		}
	})
}

func TestIntegrationExplainFlagsALargeUnindexedScan(t *testing.T) {
	forEachTarget(t, func(t *testing.T, s explainSession) {
		for _, mode := range []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze} {
			plan, err := s.explain(context.Background(), "SELECT * FROM explain_it.orders WHERE status = 'open'", mode)
			if err != nil {
				t.Fatal(err)
			}
			result := explain.Analyze(context.Background(), plan, s.lookups())
			flagged := map[explain.FindingKind]engine.PlanOperation{}
			explain.Walk(&result.Plan.Root, func(n *engine.PlanNode) {
				for _, f := range result.Findings {
					if f.NodeID == n.ID {
						flagged[f.Kind] = n.Operation
					}
				}
			})
			for _, kind := range []explain.FindingKind{explain.FullScanLarge, explain.NoIndexForFilter} {
				if flagged[kind] != engine.PlanScan {
					t.Errorf("mode %d: finding %d not on the scan; findings = %+v", mode, kind, result.Findings)
				}
			}
		}
	})
}

func TestIntegrationExplainIndexedFilterIsNotFlagged(t *testing.T) {
	forEachTarget(t, func(t *testing.T, s explainSession) {
		plan, err := s.explain(context.Background(), "SELECT * FROM explain_it.orders WHERE customer_id = 5", engine.ExplainEstimate)
		if err != nil {
			t.Fatal(err)
		}
		for _, f := range explain.Analyze(context.Background(), plan, s.lookups()).Findings {
			if f.Kind == explain.FullScanLarge || f.Kind == explain.NoIndexForFilter {
				t.Errorf("unexpected finding %+v", f)
			}
		}
	})
}

func TestIntegrationExplainCancelStopsAnalyzeAndKeepsTheSession(t *testing.T) {
	forEachTarget(t, func(t *testing.T, s explainSession) {
		ctx, cancel := context.WithCancel(context.Background())
		go func() {
			time.Sleep(300 * time.Millisecond)
			cancel()
		}()
		start := time.Now()
		_, err := s.explain(ctx, "SELECT SLEEP(30)", engine.ExplainAnalyze)
		if engine.KindOf(err) != engine.KindCanceled || time.Since(start) > 10*time.Second {
			t.Fatalf("err = %v after %s", err, time.Since(start))
		}
		if err := s.conn.Ping(context.Background()); err != nil {
			t.Errorf("session unusable after cancel: %v", err)
		}
		s.run(t, "SELECT 1")
	})
}

func TestIntegrationExplainAnalyzeOfAWriteKeepsAnOpenTransaction(t *testing.T) {
	forEachTarget(t, func(t *testing.T, s explainSession) {
		s.run(t, "BEGIN")
		s.run(t, "UPDATE explain_it.orders SET total = 0 WHERE id = 1")
		_, err := s.explain(context.Background(), "DELETE FROM explain_it.orders WHERE id > 10", engine.ExplainAnalyze)
		if engine.KindOf(err) != engine.KindUnsupported {
			t.Fatalf("analyze of a write in an open transaction: %v", err)
		}
		if _, err := s.explain(context.Background(), "SELECT * FROM explain_it.orders", engine.ExplainAnalyze); err != nil {
			t.Errorf("analyze of a read in an open transaction: %v", err)
		}
		s.run(t, "COMMIT")
		sink := &textSink{}
		if _, err := s.exec.Execute(context.Background(), engine.Statement{SQL: "SELECT total FROM explain_it.orders WHERE id = 1"}, sink); err != nil {
			t.Fatal(err)
		}
		if !strings.Contains(sink.cells[0], "0.00") {
			t.Errorf("the pending update was lost: %v", sink.cells)
		}
	})
}

func TestIntegrationExplainRefusesWritesOnTablesThatCannotRollBack(t *testing.T) {
	for _, tg := range explainTargets {
		if tg.variant == VariantTiDB {
			continue
		}
		t.Run(tg.name, func(t *testing.T) {
			s := openExplainSession(t, tg)
			s.run(t, "CREATE TABLE explain_it.legacy (id INT) ENGINE=MyISAM")
			s.run(t, "INSERT INTO explain_it.legacy VALUES (1)")
			_, err := s.explain(context.Background(), "DELETE FROM explain_it.legacy", engine.ExplainAnalyze)
			if engine.KindOf(err) != engine.KindUnsupported {
				t.Fatalf("err = %v", err)
			}
			if _, err := s.explain(context.Background(), "DELETE FROM explain_it.legacy", engine.ExplainEstimate); err != nil {
				t.Errorf("estimate: %v", err)
			}
		})
	}
}

func TestIntegrationExplainReportsServerErrors(t *testing.T) {
	forEachTarget(t, func(t *testing.T, s explainSession) {
		_, err := s.explain(context.Background(), "SELEC 1", engine.ExplainEstimate)
		var ee *engine.Error
		if !errors.As(err, &ee) || ee.Kind != engine.KindSQL {
			t.Errorf("err = %v", err)
		}
	})
}

type captureCase struct {
	name    string
	sql     string
	analyze bool
}

var mysqlCaptures = []captureCase{
	{"seq_scan_estimate", "SELECT * FROM explain_it.orders WHERE status = 'open'", false},
	{"index_lookup_estimate", "SELECT * FROM explain_it.orders WHERE customer_id = 5", false},
	{"join_sort_analyze", joinSortQuery, true},
	{"aggregate_analyze", "SELECT status, COUNT(*) FROM explain_it.orders GROUP BY status", true},
	{"update_estimate", "UPDATE explain_it.orders SET total = total + 1 WHERE status = 'open'", false},
	{"update_analyze", "UPDATE explain_it.orders SET total = total + 1 WHERE status = 'open'", true},
	{"multi_update_analyze", "UPDATE explain_it.orders o JOIN explain_it.customers c ON c.id = o.customer_id SET o.total = o.total + 1 WHERE c.region = 'eu'", true},
}

var mariadbCaptures = []captureCase{
	{"seq_scan_estimate", "SELECT * FROM explain_it.orders WHERE status = 'open'", false},
	{"index_lookup_estimate", "SELECT * FROM explain_it.orders WHERE customer_id = 5", false},
	{"join_sort_analyze", joinSortQuery, true},
	{"aggregate_analyze", "SELECT status, COUNT(*) FROM explain_it.orders GROUP BY status", true},
	{"update_analyze", "UPDATE explain_it.orders SET total = total + 1 WHERE status = 'open'", true},
}

var tidbCaptures = mariadbCaptures

// Run with -update to capture the native plans again and rewrite the goldens.
func TestIntegrationCaptureExplainGoldens(t *testing.T) {
	if !*update {
		t.Skip("run with -update to capture plans")
	}
	forEachTarget(t, func(t *testing.T, s explainSession) {
		info, err := s.conn.ServerInfo(context.Background())
		if err != nil {
			t.Fatal(err)
		}
		parts := strings.SplitN(info.Version, ".", 3)
		version := parts[0] + parts[1]
		cases := map[Variant][]captureCase{VariantMySQL: mysqlCaptures, VariantMariaDB: mariadbCaptures, VariantTiDB: tidbCaptures}[s.target.variant]
		for _, c := range cases {
			mode := engine.ExplainEstimate
			if c.analyze {
				mode = engine.ExplainAnalyze
			}
			plan, err := s.explain(context.Background(), c.sql, mode)
			if err != nil {
				t.Fatalf("%s: %v", c.name, err)
			}
			writeCapture(t, s.target.product+version+"_"+c.name, plan.Raw)
		}
		if s.target.variant == VariantMySQL {
			s.run(t, "SET SESSION explain_json_format_version = 1")
			tree, err := queryOneColumn(t, s, "EXPLAIN ANALYZE "+joinSortQuery)
			if err != nil {
				t.Fatal(err)
			}
			writeCapture(t, s.target.product+version+"_join_sort_tree_analyze", tree)
		}
	})
}

func writeCapture(t *testing.T, name, raw string) {
	t.Helper()
	ext := "json"
	if !strings.HasPrefix(strings.TrimSpace(raw), "{") && !strings.HasPrefix(strings.TrimSpace(raw), "[") {
		ext = "txt"
	}
	path := filepath.Join(explainDir, name+".plan."+ext)
	if err := os.WriteFile(path, []byte(raw+"\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	checkGolden(t, name, parseNative(t, raw+"\n"))
}

type lineSink struct{ lines []string }

func (*lineSink) Columns([]engine.Column) error { return nil }
func (s *lineSink) Batch(rows [][]engine.Value) error {
	for _, r := range rows {
		s.lines = append(s.lines, r[0].Str)
	}
	return nil
}

func queryOneColumn(t *testing.T, s explainSession, sql string) (string, error) {
	t.Helper()
	sink := &lineSink{}
	_, err := s.exec.Execute(context.Background(), engine.Statement{SQL: sql}, sink)
	return strings.Join(sink.lines, "\n"), err
}
