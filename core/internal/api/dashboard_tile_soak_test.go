package api

import (
	"context"
	"fmt"
	"runtime"
	"testing"
	"time"
)

// Ten minutes of a 12-tile dashboard at 5 s is 120 rounds; the budget asks
// for no goroutine or heap growth once the first rounds have warmed up.
func TestRunTileSoakKeepsGoroutinesAndHeapFlat(t *testing.T) {
	if testing.Short() {
		t.Skip("soak")
	}
	e := setupTileEnv(t, false)
	e.query("CREATE TABLE events (id INTEGER PRIMARY KEY, kind TEXT, value REAL)")
	e.query("WITH RECURSIVE g(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM g WHERE n < 5000) INSERT INTO events SELECT n, 'k' || (n % 10), n / 7.0 FROM g")
	tiles := []string{"SELECT id, kind, value FROM events"}
	for k := range 11 {
		tiles = append(tiles, fmt.Sprintf("SELECT kind, count(*) AS n, sum(value) AS v FROM events WHERE id %% %d = 0 GROUP BY kind ORDER BY kind", k+2))
	}
	round := func(i int) {
		for j, sql := range tiles {
			ctx := context.Background()
			var cancel context.CancelFunc = func() {}
			if (i+j)%17 == 0 {
				ctx, cancel = context.WithTimeout(ctx, time.Microsecond)
			}
			if _, err := e.svc.RunTile(ctx, inlineTile(e, sql)); err != nil && ctx.Err() == nil {
				t.Fatal(err)
			}
			cancel()
		}
	}
	sample := func() (int, uint64) {
		runtime.GC()
		runtime.GC()
		var m runtime.MemStats
		runtime.ReadMemStats(&m)
		return runtime.NumGoroutine(), m.HeapAlloc
	}
	const warmup, rounds = 24, 120
	for i := range warmup {
		round(i)
	}
	goroutines, heap := sample()
	maxGoroutines, maxHeap := goroutines, heap
	for i := warmup; i < rounds; i++ {
		round(i)
		g, h := sample()
		maxGoroutines, maxHeap = max(maxGoroutines, g), max(maxHeap, h)
	}
	t.Logf("after warm-up: %d goroutines, %.2f MiB heap; worst later: %d goroutines, %.2f MiB heap",
		goroutines, float64(heap)/(1<<20), maxGoroutines, float64(maxHeap)/(1<<20))
	if maxGoroutines > goroutines+2 {
		t.Errorf("goroutines grew from %d to %d", goroutines, maxGoroutines)
	}
	if maxHeap > heap+1<<20 {
		t.Errorf("heap grew from %d to %d bytes", heap, maxHeap)
	}
}
