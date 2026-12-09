package datadiff

import (
	"context"
	"encoding/binary"
	"os"
	"strconv"
	"testing"
	"time"
)

func benchmarkSpillRows(b *testing.B, rows int) {
	for range b.N {
		store, err := CreateStore(context.Background(), b.TempDir(), 0)
		if err != nil {
			b.Fatal(err)
		}
		start := time.Now()
		const span = 10000
		for ordinal := 0; ordinal*span < rows; ordinal++ {
			r := Range{Ordinal: uint32(ordinal)}
			for _, side := range []Side{Source, Target} {
				batch := make([]Entry, 0, 500)
				for i := ordinal * span; i < min(rows, (ordinal+1)*span); i++ {
					if side == Target && i%20 == 0 {
						continue
					}
					key := make([]byte, 9)
					key[0] = 1
					binary.BigEndian.PutUint64(key[1:], uint64(i))
					entry := Entry{Key: key}
					binary.BigEndian.PutUint64(entry.Hash[:], uint64(i)*0x9e3779b97f4a7c15)
					batch = append(batch, entry)
					if len(batch) == 500 {
						if err := store.Insert(context.Background(), r, side, batch); err != nil {
							b.Fatal(err)
						}
						batch = batch[:0]
					}
				}
				if err := store.Insert(context.Background(), r, side, batch); err != nil {
					b.Fatal(err)
				}
			}
			if _, err := store.FinalizeRange(context.Background(), r); err != nil {
				b.Fatal(err)
			}
		}
		info, _ := os.Stat(store.path)
		b.ReportMetric(float64(info.Size())/float64(rows), "spill-B/row")
		b.ReportMetric(float64(time.Since(start).Nanoseconds())/float64(rows), "ns/row")
		_ = store.Close()
	}
}

func BenchmarkSpillRows(b *testing.B) {
	rows, _ := strconv.Atoi(os.Getenv("SPILL_ROWS"))
	if rows == 0 {
		rows = 1_000_000
	}
	benchmarkSpillRows(b, rows)
}
