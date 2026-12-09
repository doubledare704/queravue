package logical

import (
	"context"
	"encoding/binary"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

func insertMessage(relationID uint32, id, payload string) []byte {
	msg := []byte{'I'}
	msg = binary.BigEndian.AppendUint32(msg, relationID)
	msg = append(msg, 'N')
	msg = binary.BigEndian.AppendUint16(msg, 2)
	for _, col := range []string{id, payload} {
		msg = append(msg, 't')
		msg = binary.BigEndian.AppendUint32(msg, uint32(len(col)))
		msg = append(msg, col...)
	}
	return msg
}

func testRelations() map[uint32]*relationInfo {
	return map[uint32]*relationInfo{1: {
		ID:    1,
		Table: changesource.Table{Schema: "public", Name: "items"},
		Columns: []relationColumn{
			{Name: "id", DataType: 23, Flags: 1},
			{Name: "payload", DataType: 25},
		},
	}}
}

func spillFiles(t *testing.T, dir string) int {
	t.Helper()
	files, err := filepath.Glob(filepath.Join(dir, "*.spill"))
	if err != nil {
		t.Fatal(err)
	}
	return len(files)
}

type emitted struct {
	changes int
	ends    []changesource.Checkpoint
	chunks  int
}

func collect(out *emitted) func(changesource.Transaction) error {
	return func(tx changesource.Transaction) error {
		out.chunks++
		out.changes += len(tx.Changes)
		out.ends = append(out.ends, tx.End)
		return nil
	}
}

func TestEmitBufferedChunksAndCheckpoint(t *testing.T) {
	tests := []struct {
		name       string
		count      int
		payload    int
		wantSpill  bool
		wantChunks int
	}{
		{"narrow rows stay in memory", 10, 10, false, 1},
		{"exactly one chunk", replayChunkChanges, 10, false, 1},
		{"one over the chunk size", replayChunkChanges + 1, 10, false, 2},
		{"wide rows spill to disk", 3000, 4000, true, 3},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			dir := t.TempDir()
			buf := newTxBuffer(dir, defaultSpillThreshold, defaultMaxTxBytes)
			payload := strings.Repeat("x", tc.payload)
			for i := 0; i < tc.count; i++ {
				if err := buf.add(insertMessage(1, "7", payload)); err != nil {
					t.Fatal(err)
				}
			}
			if got := spillFiles(t, dir) == 1; got != tc.wantSpill {
				t.Fatalf("spilled = %v, want %v", got, tc.wantSpill)
			}
			var out emitted
			err := emitBuffered(context.Background(), buf, testRelations(), newDecoder(), nil, "0/16", time.Now(), collect(&out))
			if err != nil {
				t.Fatal(err)
			}
			if out.changes != tc.count || out.chunks != tc.wantChunks {
				t.Fatalf("changes %d chunks %d, want %d and %d", out.changes, out.chunks, tc.count, tc.wantChunks)
			}
			for i, end := range out.ends {
				if last := i == len(out.ends)-1; last != (end != "") {
					t.Fatalf("chunk %d End = %q", i, end)
				}
			}
			buf.reset()
			if n := spillFiles(t, dir); n != 0 {
				t.Fatalf("%d spill files left after reset", n)
			}
		})
	}
}

func TestEmitBufferedCancelledAndEmitError(t *testing.T) {
	dir := t.TempDir()
	buf := newTxBuffer(dir, 1024, defaultMaxTxBytes)
	for i := 0; i < 2000; i++ {
		if err := buf.add(insertMessage(1, "1", strings.Repeat("y", 100))); err != nil {
			t.Fatal(err)
		}
	}
	cancelled, cancel := context.WithCancel(context.Background())
	cancel()
	err := emitBuffered(cancelled, buf, testRelations(), newDecoder(), nil, "0/1", time.Now(), func(changesource.Transaction) error { return nil })
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled replay err = %v", err)
	}
	boom := errors.New("boom")
	err = emitBuffered(context.Background(), buf, testRelations(), newDecoder(), nil, "0/1", time.Now(), func(changesource.Transaction) error { return boom })
	if !errors.Is(err, boom) {
		t.Fatalf("emit error not propagated: %v", err)
	}
	buf.reset()
	if n := spillFiles(t, dir); n != 0 {
		t.Fatalf("%d spill files left", n)
	}
}

func TestTxBufferLimitAndAbort(t *testing.T) {
	dir := t.TempDir()
	buf := newTxBuffer(dir, 100, 1000)
	var err error
	for i := 0; i < 100 && err == nil; i++ {
		err = buf.add(make([]byte, 100))
	}
	if !errors.Is(err, ErrTransactionTooLarge) {
		t.Fatalf("err = %v, want ErrTransactionTooLarge", err)
	}
	buf.reset()
	if n := spillFiles(t, dir); n != 0 {
		t.Fatalf("%d spill files after abort", n)
	}
	if buf.len() != 0 {
		t.Fatalf("buffer not empty after reset: %d", buf.len())
	}
	if _, err := os.Stat(dir); err != nil {
		t.Fatal(err)
	}
}

func TestEmitBufferedUnknownRelation(t *testing.T) {
	buf := newTxBuffer(t.TempDir(), defaultSpillThreshold, defaultMaxTxBytes)
	if err := buf.add(insertMessage(9, "1", "a")); err != nil {
		t.Fatal(err)
	}
	err := emitBuffered(context.Background(), buf, testRelations(), newDecoder(), nil, "0/1", time.Now(), func(changesource.Transaction) error { return nil })
	if err == nil || !strings.Contains(err.Error(), "unknown relation") {
		t.Fatalf("err = %v", err)
	}
}
