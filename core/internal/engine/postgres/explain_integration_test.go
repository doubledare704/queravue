//go:build integration

package postgres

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
	params  map[string]string
	secret  engine.Secret
	prefix  string
}

// Uses the postgres and cockroachdb services from dev/docker-compose.yml.
// CockroachDB runs in CRDB_DB, which defaults to defaultdb.
func explainTargets() []explainTarget {
	pgp, pgSecret := pgParams()
	get := func(k, def string) string {
		if v := os.Getenv(k); v != "" {
			return v
		}
		return def
	}
	return []explainTarget{
		{name: "postgres", variant: VariantPostgres, params: pgp, secret: pgSecret, prefix: "pg"},
		{name: "cockroachdb", variant: VariantCockroach, prefix: "crdb", secret: engine.NewSecret(get("CRDB_PASSWORD", "")), params: map[string]string{
			ParamHost:     get("CRDB_HOST", "127.0.0.1"),
			ParamPort:     get("CRDB_PORT", "26257"),
			ParamUser:     get("CRDB_USER", "root"),
			ParamDatabase: get("CRDB_DB", "defaultdb"),
			ParamSSLMode:  "disable",
		}},
	}
}

type explainSession struct {
	conn   engine.Conn
	exec   engine.Executor
	target explainTarget
}

func openExplainSession(t *testing.T, target explainTarget) explainSession {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	eng := New(target.variant)
	conn, err := eng.Connect(ctx, engine.Config{EngineID: eng.Descriptor().ID, Params: target.params}, target.secret)
	if err != nil {
		t.Fatalf("connect %s: %v (is `make db-up` running?)", target.name, err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	exec, _ := engine.As[engine.Executor](conn)
	s := explainSession{conn: conn, exec: exec, target: target}
	s.run(t, "DROP SCHEMA IF EXISTS explain_it CASCADE")
	t.Cleanup(func() { s.run(t, "DROP SCHEMA IF EXISTS explain_it CASCADE") })
	for _, stmt := range explainFixture(target.variant) {
		s.run(t, stmt)
	}
	return s
}

func explainFixture(v Variant) []string {
	stats := func(table string) string { return "ANALYZE explain_it." + table }
	if v == VariantCockroach {
		stats = func(table string) string { return "CREATE STATISTICS " + table + "_stats FROM explain_it." + table }
	}
	return []string{
		"CREATE SCHEMA explain_it",
		"CREATE TABLE explain_it.items (id int PRIMARY KEY, val int NOT NULL, label text NOT NULL)",
		"CREATE INDEX items_val ON explain_it.items (val)",
		"INSERT INTO explain_it.items SELECT i, i, 'item ' || i::text FROM generate_series(1, 20000) AS s(i)",
		"CREATE TABLE explain_it.orders (id int PRIMARY KEY, item_id int NOT NULL, n int NOT NULL)",
		"INSERT INTO explain_it.orders SELECT i, 1 + i % 20000, i % 97 FROM generate_series(1, 20000) AS s(i)",
		stats("items"),
		stats("orders"),
	}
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
	return explain.Lookups{Stats: stats, Indexes: indexes}
}

type tableDigest struct{ rows, sum string }

func (s explainSession) digest(t *testing.T, table string) tableDigest {
	t.Helper()
	sink := &textSink{}
	if _, err := s.exec.Execute(context.Background(), engine.Statement{SQL: "SELECT count(*), sum(val) FROM explain_it." + table}, sink); err != nil {
		t.Fatal(err)
	}
	return tableDigest{sink.cells[0], sink.cells[1]}
}

type textSink struct{ cells []string }

func (*textSink) Columns([]engine.Column) error { return nil }
func (s *textSink) Batch(rows [][]engine.Value) error {
	for _, v := range rows[0] {
		s.cells = append(s.cells, fmt.Sprintf("%d/%s", v.Int, v.Str))
	}
	return nil
}

func TestIntegrationExplainEstimateAndAnalyzeLeaveDataUnchanged(t *testing.T) {
	for _, target := range explainTargets() {
		t.Run(target.name, func(t *testing.T) {
			s := openExplainSession(t, target)
			before := s.digest(t, "items")
			for _, sql := range []string{
				"UPDATE explain_it.items SET val = val + 1",
				"DELETE FROM explain_it.items WHERE id > 10",
			} {
				for _, mode := range []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze} {
					plan, err := s.explain(context.Background(), sql, mode)
					if err != nil {
						t.Fatalf("%s mode %d: %v", sql, mode, err)
					}
					if mode == engine.ExplainAnalyze && !strings.Contains(strings.Join(plan.Warnings, " "), "rolled back") {
						t.Errorf("no rollback warning: %v", plan.Warnings)
					}
					if got := s.digest(t, "items"); got != before {
						t.Fatalf("%s mode %d changed the table: %+v, was %+v", sql, mode, got, before)
					}
				}
			}
		})
	}
}

func TestIntegrationExplainFlagsALargeUnindexedScan(t *testing.T) {
	for _, target := range explainTargets() {
		t.Run(target.name, func(t *testing.T) {
			s := openExplainSession(t, target)
			for _, mode := range []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze} {
				plan, err := s.explain(context.Background(), "SELECT * FROM explain_it.items WHERE label = 'item 5'", mode)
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
				if mode == engine.ExplainAnalyze && flagged[explain.HottestNode] != engine.PlanScan {
					t.Errorf("hottest node is not the scan: %+v", result.Findings)
				}
			}
		})
	}
}

func TestIntegrationExplainIndexedFilterIsNotFlagged(t *testing.T) {
	for _, target := range explainTargets() {
		t.Run(target.name, func(t *testing.T) {
			s := openExplainSession(t, target)
			plan, err := s.explain(context.Background(), "SELECT * FROM explain_it.items WHERE val = 5", engine.ExplainEstimate)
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
}

func TestIntegrationExplainCancelStopsAnalyzeAndKeepsTheSession(t *testing.T) {
	for _, target := range explainTargets() {
		t.Run(target.name, func(t *testing.T) {
			s := openExplainSession(t, target)
			ctx, cancel := context.WithCancel(context.Background())
			go func() {
				time.Sleep(300 * time.Millisecond)
				cancel()
			}()
			start := time.Now()
			_, err := s.explain(ctx, "SELECT pg_sleep(30)", engine.ExplainAnalyze)
			if engine.KindOf(err) != engine.KindCanceled || time.Since(start) > 10*time.Second {
				t.Fatalf("err = %v after %s", err, time.Since(start))
			}
			if err := s.conn.Ping(context.Background()); err != nil {
				t.Errorf("session unusable after cancel: %v", err)
			}
			s.run(t, "SELECT 1")
		})
	}
}

func TestIntegrationExplainAnalyzeKeepsAnOpenTransaction(t *testing.T) {
	for _, target := range explainTargets() {
		t.Run(target.name, func(t *testing.T) {
			s := openExplainSession(t, target)
			s.run(t, "BEGIN")
			s.run(t, "UPDATE explain_it.items SET val = val + 1000000 WHERE id = 1")
			_, err := s.explain(context.Background(), "SELECT * FROM explain_it.items", engine.ExplainAnalyze)
			if engine.KindOf(err) != engine.KindUnsupported {
				t.Fatalf("analyze in an open transaction: %v", err)
			}
			if _, err := s.explain(context.Background(), "SELECT * FROM explain_it.items", engine.ExplainEstimate); err != nil {
				t.Errorf("estimate in an open transaction: %v", err)
			}
			s.run(t, "COMMIT")
			sink := &textSink{}
			if _, err := s.exec.Execute(context.Background(), engine.Statement{SQL: "SELECT val FROM explain_it.items WHERE id = 1"}, sink); err != nil {
				t.Fatal(err)
			}
			if sink.cells[0] != "1000001/" {
				t.Errorf("the pending update was lost: val = %s", sink.cells[0])
			}
		})
	}
}

func TestIntegrationExplainSkipsLookupsForAnAmbiguousCockroachTable(t *testing.T) {
	var target explainTarget
	for _, tt := range explainTargets() {
		if tt.variant == VariantCockroach {
			target = tt
		}
	}
	s := openExplainSession(t, target)
	s.run(t, "DROP SCHEMA IF EXISTS explain_it2 CASCADE")
	t.Cleanup(func() { s.run(t, "DROP SCHEMA IF EXISTS explain_it2 CASCADE") })
	s.run(t, "CREATE SCHEMA explain_it2")
	s.run(t, "CREATE TABLE explain_it2.items (id int PRIMARY KEY, label text NOT NULL)")
	plan, err := s.explain(context.Background(), "SELECT * FROM explain_it.items WHERE label = 'item 5'", engine.ExplainEstimate)
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range explain.Analyze(context.Background(), plan, s.lookups()).Findings {
		if f.Kind == explain.NoIndexForFilter {
			t.Errorf("a lookup ran on a table the plan did not identify: %+v", f)
		}
	}
}

func TestIntegrationExplainReportsServerErrors(t *testing.T) {
	for _, target := range explainTargets() {
		t.Run(target.name, func(t *testing.T) {
			s := openExplainSession(t, target)
			_, err := s.explain(context.Background(), "SELEC 1", engine.ExplainEstimate)
			var ee *engine.Error
			if !errors.As(err, &ee) || ee.Kind != engine.KindSQL {
				t.Errorf("err = %v", err)
			}
		})
	}
}

type captureCase struct {
	name    string
	pre     []string
	sql     string
	analyze bool
}

var postgresCaptures = []captureCase{
	{name: "seq_scan_estimate", sql: "SELECT * FROM explain_it.items WHERE label = 'item 5'"},
	{name: "index_scan_estimate", sql: "SELECT * FROM explain_it.items WHERE val = 5"},
	{name: "join_sort_analyze", sql: "SELECT i.id, o.n FROM explain_it.items i JOIN explain_it.orders o ON o.item_id = i.id WHERE i.label LIKE 'item 1%' ORDER BY o.n DESC", analyze: true},
	{name: "sort_spill_analyze", pre: []string{"SET work_mem = '64kB'"}, sql: "SELECT * FROM explain_it.items ORDER BY label DESC", analyze: true},
	{name: "aggregate_analyze", sql: "SELECT val % 10, count(*) FROM explain_it.items GROUP BY 1", analyze: true},
	{name: "update_analyze", sql: "UPDATE explain_it.items SET val = val + 1 WHERE label = 'item 5'", analyze: true},
}

var cockroachCaptures = []captureCase{
	{name: "seq_scan_estimate", sql: "SELECT * FROM explain_it.items WHERE label = 'item 5'"},
	{name: "index_scan_estimate", sql: "SELECT * FROM explain_it.items WHERE val = 5"},
	{name: "join_sort_analyze", sql: "SELECT i.id, o.n FROM explain_it.items i JOIN explain_it.orders o ON o.item_id = i.id WHERE i.label LIKE 'item 1%' ORDER BY o.n DESC", analyze: true},
	{name: "aggregate_analyze", sql: "SELECT val % 10, count(*) FROM explain_it.items GROUP BY 1", analyze: true},
	{name: "update_analyze", sql: "UPDATE explain_it.items SET val = val + 1 WHERE label = 'item 5'", analyze: true},
}

// Run with -update to capture the native plans again and rewrite the goldens.
func TestIntegrationCaptureExplainGoldens(t *testing.T) {
	if !*update {
		t.Skip("run with -update to capture plans")
	}
	for _, target := range explainTargets() {
		t.Run(target.name, func(t *testing.T) {
			s := openExplainSession(t, target)
			info, err := s.conn.ServerInfo(context.Background())
			if err != nil {
				t.Fatal(err)
			}
			major, _, _ := strings.Cut(info.Version, ".")
			cases := postgresCaptures
			if target.variant == VariantCockroach {
				cases = cockroachCaptures
			}
			for _, c := range cases {
				for _, pre := range c.pre {
					s.run(t, pre)
				}
				mode := engine.ExplainEstimate
				if c.analyze {
					mode = engine.ExplainAnalyze
				}
				plan, err := s.explain(context.Background(), c.sql, mode)
				if err != nil {
					t.Fatalf("%s: %v", c.name, err)
				}
				ext := "json"
				if target.variant == VariantCockroach {
					ext = "txt"
				}
				name := target.prefix + major + "_" + c.name
				path := filepath.Join(explainDir, name+".plan."+ext)
				if err := os.WriteFile(path, []byte(plan.Raw+"\n"), 0o644); err != nil {
					t.Fatal(err)
				}
				checkGolden(t, name, parseNative(t, path, plan.Raw+"\n"))
				for range c.pre {
					s.run(t, "RESET work_mem")
				}
			}
		})
	}
}
