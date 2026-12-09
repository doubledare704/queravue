//go:build integration

package schemadiff

import (
	"context"
	"fmt"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
)

type countingQuerier struct {
	Querier
	queries int
}

func (c *countingQuerier) Query(ctx context.Context, query string, args ...any) (Rows, error) {
	c.queries++
	return c.Querier.Query(ctx, query, args...)
}

func perfExec(t *testing.T, ex engine.Executor, statements ...string) {
	t.Helper()
	for _, s := range statements {
		if _, err := ex.Execute(context.Background(), engine.Statement{SQL: s}, discardSink{}); err != nil {
			t.Fatalf("%.80s: %v", s, err)
		}
	}
}

type discardSink struct{}

func (discardSink) Columns([]engine.Column) error { return nil }
func (discardSink) Batch([][]engine.Value) error  { return nil }

func TestIntegrationPerfSchemaDiff500Tables(t *testing.T) {
	if os.Getenv("COMPARE_PERF") == "" {
		t.Skip("set COMPARE_PERF=1 to run the schema diff perf test")
	}
	port := os.Getenv("COMPARE_PERF_PG_PORT")
	if port == "" {
		t.Fatal("set COMPARE_PERF_PG_PORT to the dedicated perf database (make perf-compare); the dev database is never used")
	}
	suffix := fmt.Sprintf("%d", time.Now().UnixNano()%1_000_000)
	copied, small := "perf_b_"+suffix, "perf_small_"+suffix
	conn, err := postgres.New(postgres.VariantPostgres).Connect(t.Context(), engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
		postgres.ParamHost: "127.0.0.1", postgres.ParamPort: port, postgres.ParamUser: "queravue", postgres.ParamDatabase: "queravue",
	}}, engine.NewSecret("queravue"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	ex, _ := engine.As[engine.Executor](conn)
	t.Cleanup(func() {
		perfExec(t, ex, `DROP SCHEMA IF EXISTS `+copied+` CASCADE`, `DROP SCHEMA IF EXISTS `+small+` CASCADE`)
	})
	fill := strings.NewReplacer("@B@", copied, "@S@", small)
	perfExec(t, ex, `CREATE SCHEMA `+copied, `CREATE SCHEMA `+small,
		fill.Replace(`DO $$ DECLARE r record; BEGIN FOR r IN SELECT tablename FROM pg_tables WHERE schemaname='large' LOOP
			EXECUTE format('CREATE TABLE @B@.%I (LIKE large.%I INCLUDING ALL)', r.tablename, r.tablename); END LOOP; END $$`),
		fill.Replace(`DO $$ DECLARE r record; BEGIN FOR r IN SELECT tablename FROM pg_tables WHERE schemaname='large' ORDER BY 1 LIMIT 50 LOOP
			EXECUTE format('CREATE TABLE @S@.%I (LIKE large.%I INCLUDING ALL)', r.tablename, r.tablename); END LOOP; END $$`),
		fill.Replace(`DO $$ DECLARE r record; BEGIN FOR r IN SELECT tablename FROM pg_tables WHERE schemaname='@B@' ORDER BY 1 LIMIT 25 LOOP
			EXECUTE format('ALTER TABLE @B@.%I ADD COLUMN extra_col int', r.tablename); END LOOP; END $$`))

	read := func(schema string) (*Snapshot, int, time.Duration) {
		q := &countingQuerier{Querier: FromExecutor(ex)}
		start := time.Now()
		s, err := Read(t.Context(), q, Postgres, schema)
		if err != nil {
			t.Fatal(err)
		}
		return s, q.queries, time.Since(start)
	}
	var elapsed time.Duration
	for run := 1; run <= 3; run++ {
		start := time.Now()
		source, sq, sd := read("large")
		target, tq, td := read(copied)
		result := Diff(source, target)
		elapsed = time.Since(start)
		if len(source.Tables) != 500 || len(target.Tables) != 500 || len(result.Changes) < 25 {
			t.Fatalf("fixture is not the 500-table seed with 25 added columns: %d and %d tables, %d changes (run make perf-compare to seed)", len(source.Tables), len(target.Tables), len(result.Changes))
		}
		t.Logf("PERF schema run=%d tables=%d queries_per_side=%d/%d read=%s/%s total=%s changes=%d",
			run, len(source.Tables), sq, tq, sd.Round(time.Millisecond), td.Round(time.Millisecond), elapsed.Round(time.Millisecond), len(result.Changes))
	}
	smallSnapshot, smallQueries, _ := read(small)
	t.Logf("PERF schema tables=%d queries_per_side=%d", len(smallSnapshot.Tables), smallQueries)
	if len(smallSnapshot.Tables) != 50 {
		t.Fatalf("small fixture has %d tables, want 50", len(smallSnapshot.Tables))
	}
	if elapsed > 3*time.Second {
		t.Errorf("500-table diff took %s, budget 3s", elapsed)
	}
	if _, q500, _ := read("large"); q500 != smallQueries {
		t.Errorf("query count depends on table count: %d vs %d", q500, smallQueries)
	}
}
