//go:build integration

package datacompare

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/enginetest"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const (
	perfRowsEnv      = "COMPARE_PERF_ROWS"
	perfPortEnv      = "COMPARE_PERF_PG_PORT"
	perfRowsDefault  = 1_000_000
	perfPageSize     = 500
	perfSpillPerRow  = 120
	perfRSSBudgetMiB = 60
)

const perfTableDDL = `(id BIGINT PRIMARY KEY, name TEXT, email TEXT, qty INT, price NUMERIC(12,2),
	created TIMESTAMPTZ, active BOOLEAN, score DOUBLE PRECISION, code VARCHAR(16), note TEXT)`

func perfInsert(table, extra string, rows int) string {
	return fmt.Sprintf(`INSERT INTO %s SELECT g*2, 'name '||g, 'user'||g||'@example.com', g%%1000, (g%%100000)/100.0,
		timestamptz '2026-01-01' + g * interval '1 second', g%%2=0, g/7.0, 'c'||(g%%9999), md5(g::text)
		FROM generate_series(1, %d) g %s`, table, rows, extra)
}

func perfConn(t *testing.T) engine.Conn {
	t.Helper()
	port := os.Getenv(perfPortEnv)
	if port == "" {
		t.Fatalf("set %s to the dedicated perf database (make perf-compare); the dev database is never used", perfPortEnv)
	}
	conn, err := postgres.New(postgres.VariantPostgres).Connect(t.Context(), engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
		postgres.ParamHost: "127.0.0.1", postgres.ParamPort: port, postgres.ParamUser: "queravue", postgres.ParamDatabase: "queravue",
	}}, engine.NewSecret("queravue"))
	if err != nil {
		t.Fatalf("postgres unavailable: %v", err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	return conn
}

func TestIntegrationPerfDataDiffPostgres(t *testing.T) {
	if os.Getenv("COMPARE_PERF") == "" {
		t.Skip("set COMPARE_PERF=1 to run the data diff perf test")
	}
	rows := perfRowsDefault
	if v := os.Getenv(perfRowsEnv); v != "" {
		var err error
		if rows, err = strconv.Atoi(v); err != nil || rows < 1000 {
			t.Fatalf("%s=%q must be an integer of at least 1000", perfRowsEnv, v)
		}
	}
	source, target := perfConn(t), perfConn(t)
	ns := fmt.Sprintf("qv_perf_%d", time.Now().UnixNano()%1_000_000)
	t.Cleanup(func() { mustExecNoFail(source, `DROP SCHEMA IF EXISTS `+ns+` CASCADE`) })
	seedStart := time.Now()
	mustExec(t, source, `CREATE SCHEMA `+ns,
		`CREATE TABLE `+ns+`.src `+perfTableDDL, `CREATE TABLE `+ns+`.dst `+perfTableDDL,
		perfInsert(ns+".src", "", rows),
		perfInsert(ns+".dst", "WHERE g%20<>0", rows),
		`UPDATE `+ns+`.dst SET qty = qty + 1 WHERE (id/2)%25=0`,
		fmt.Sprintf(`INSERT INTO %s.dst SELECT g*2+1, 'extra', 'x', 1, 1, now(), true, 1, 'x', 'x' FROM generate_series(1, %d, 50) g`, ns, rows),
		`ANALYZE `+ns+`.src`, `ANALYZE `+ns+`.dst`)
	t.Logf("PERF seed %d rows per side in %s", rows, time.Since(seedStart).Round(time.Second))

	spec := &pb.TablePair{Source: &pb.TableRef{Schema: ns, Table: "src"}, Target: &pb.TableRef{Schema: ns, Table: "dst"}}
	pair, err := NewPair(t.Context(), spec, endpoint(t, postgres.IDPostgres, source, spec.Source), endpoint(t, postgres.IDPostgres, target, spec.Target))
	if err != nil {
		t.Fatal(err)
	}
	stateDir := t.TempDir()
	store, err := datadiff.CreateStore(t.Context(), stateDir, 0)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })

	sampler := enginetest.StartRSSSampler(t)
	start := time.Now()
	got, err := Run(t.Context(), store, 0, pair, func(uint64, uint64) error { return nil })
	elapsed := time.Since(start)
	baseline, peak := sampler.Stop()
	if err != nil {
		t.Fatal(err)
	}
	spill := spillBytes(t, stateDir)
	wantOnlySource, wantChanged, wantOnlyTarget := uint64(rows/20), uint64(rows/25-rows/100), uint64((rows+49)/50)
	want := datadiff.Counts{OnlySource: wantOnlySource, OnlyTarget: wantOnlyTarget, Changed: wantChanged, Same: uint64(rows) - wantOnlySource - wantChanged}
	if got != want {
		t.Fatalf("counts %+v, generated %+v", got, want)
	}
	t.Logf("PERF counts %+v", got)
	t.Logf("PERF diff rows=%d wall=%.1fs rss_baseline=%.1fMiB rss_peak=%.1fMiB rss_growth=%.1fMiB spill=%.1fMiB spill_per_row=%.1fB",
		rows, elapsed.Seconds(), baseline, peak, peak-baseline, float64(spill)/(1<<20), float64(spill)/float64(rows))

	page := measurePage(t, store, pair)
	t.Logf("PERF row page (%d rows) first=%s middle=%s last=%s", perfPageSize, page[0], page[1], page[2])
	for _, p := range page {
		if p > 200*time.Millisecond {
			t.Errorf("a page of rows took %s, budget 200ms", p)
		}
	}
	if peak-baseline > perfRSSBudgetMiB {
		t.Errorf("core RSS grew %.1f MiB, budget %d MiB", peak-baseline, perfRSSBudgetMiB)
	}
	if rows == perfRowsDefault && float64(spill)/float64(rows) > perfSpillPerRow {
		t.Errorf("spill %.1f B/row, budget %d", float64(spill)/float64(rows), perfSpillPerRow)
	}
}

func spillBytes(t *testing.T, stateDir string) int64 {
	t.Helper()
	files, _ := filepath.Glob(filepath.Join(stateDir, "data-diff", "*.sqlite"))
	var total int64
	for _, f := range files {
		if info, err := os.Stat(f); err == nil {
			total += info.Size()
		}
	}
	return total
}

// measurePage times the key page and the row fetch for both sides, at the first, a middle and the last page.
func measurePage(t *testing.T, store *datadiff.Store, pair Pair) [3]time.Duration {
	t.Helper()
	ctx := context.Background()
	counts, err := store.PairCounts(ctx, 0)
	if err != nil {
		t.Fatal(err)
	}
	total := int(counts.OnlySource + counts.OnlyTarget + counts.Changed)
	var out [3]time.Duration
	var after *datadiff.DiffRow
	pages := max(total/perfPageSize, 1)
	done := 0
	for i, targetPage := range []int{0, pages / 2, pages - 1} {
		for ; done < targetPage; done++ {
			rows, err := store.ListDiff(ctx, datadiff.ListQuery{Pair: 0, After: after, Limit: perfPageSize})
			if err != nil || len(rows) == 0 {
				break
			}
			after = &rows[len(rows)-1]
		}
		start := time.Now()
		rows, err := store.ListDiff(ctx, datadiff.ListQuery{Pair: 0, After: after, Limit: perfPageSize})
		if err != nil {
			t.Fatal(err)
		}
		keys := make([][]string, 0, len(rows))
		for _, r := range rows {
			text, err := datadiff.KeyText(r.Key)
			if err != nil {
				t.Fatal(err)
			}
			keys = append(keys, text)
		}
		if len(keys) > 0 {
			if _, err := pair.Rows(ctx, datadiff.Source, keys); err != nil {
				t.Fatal(err)
			}
			if _, err := pair.Rows(ctx, datadiff.Target, keys); err != nil {
				t.Fatal(err)
			}
		}
		out[i] = time.Since(start)
	}
	return out
}
