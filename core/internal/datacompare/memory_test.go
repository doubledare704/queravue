package datacompare

import (
	"runtime"
	"sync/atomic"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/datadiff"
)

const memoryGateRows = 1_000_000

// memoryGateBytes is the PRD budget for a 1M-row result.
const memoryGateBytes = 200 << 20

func TestMemoryGateAtOneMillionRows(t *testing.T) {
	if testing.Short() || raceEnabled {
		t.Skip("1M-row run is measured without the race detector")
	}
	source, target := openSQLite(t), openSQLite(t)
	mustExec(t, source, itemsDDL,
		"WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<1000000) INSERT INTO items SELECT i*2, 'name'||i, i%97 FROM n")
	mustExec(t, target, itemsDDL,
		"WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<1000000) INSERT INTO items SELECT i*2, 'name'||i, CASE WHEN i%25=0 THEN 5000 ELSE i%97 END FROM n WHERE i%20<>0",
		"WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<1000000) INSERT INTO items SELECT i*2+1, 'extra', 1 FROM n WHERE i%50=0")
	var want datadiff.Counts
	for i := 1; i <= memoryGateRows; i++ {
		switch {
		case i%20 == 0:
			want.OnlySource++
		case i%25 == 0:
			want.Changed++
		default:
			want.Same++
		}
		if i%50 == 0 {
			want.OnlyTarget++
		}
	}
	runtime.GC()
	var base runtime.MemStats
	runtime.ReadMemStats(&base)
	var peak atomic.Uint64
	stop := make(chan struct{})
	done := make(chan struct{})
	go func() {
		defer close(done)
		ticker := time.NewTicker(25 * time.Millisecond)
		defer ticker.Stop()
		for {
			select {
			case <-stop:
				return
			case <-ticker.C:
				var m runtime.MemStats
				runtime.ReadMemStats(&m)
				if m.HeapAlloc > peak.Load() {
					peak.Store(m.HeapAlloc)
				}
			}
		}
	}()
	got, err := runPair(t, endpoint(t, "sqlite", source, itemsPair().Source), endpoint(t, "sqlite", target, itemsPair().Target), itemsPair())
	close(stop)
	<-done
	if err != nil {
		t.Fatal(err)
	}
	if got != want {
		t.Fatalf("counts %+v, want %+v", got, want)
	}
	growth := int64(peak.Load()) - int64(base.HeapAlloc)
	t.Logf("heap grew %d MiB over %d rows", growth>>20, memoryGateRows)
	if growth > memoryGateBytes {
		t.Fatalf("heap grew %d MiB, budget %d MiB", growth>>20, memoryGateBytes>>20)
	}
}
