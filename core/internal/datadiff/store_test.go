package datadiff

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestSpillClassifiesAndPersistsPerRangeCounts(t *testing.T) {
	ctx := t.Context()
	store := testStore(ctx, t, 0)
	first := Range{Pair: 1, Ordinal: 0}
	second := Range{Pair: 1, Ordinal: 1}
	third := Range{Pair: 2}
	write := func(span Range, side Side, entries ...Entry) {
		t.Helper()
		if err := store.Insert(ctx, span, side, entries); err != nil {
			t.Fatal(err)
		}
	}
	entry := func(key string, hash byte) Entry { return Entry{Key: []byte(key), Hash: RowHash{hash}} }
	write(first, Source, entry("a", 1), entry("b", 2), entry("c", 3))
	write(first, Target, entry("b", 2), entry("c", 4), entry("d", 0))
	write(second, Target, entry("z", 9))
	write(third, Source, entry("a", 9))
	for _, tc := range []struct {
		span Range
		want Counts
	}{
		{first, Counts{OnlySource: 1, OnlyTarget: 1, Changed: 1, Same: 1}},
		{second, Counts{OnlyTarget: 1}},
		{third, Counts{OnlySource: 1}},
		{Range{Pair: 3}, Counts{}},
	} {
		for i := 0; i < 2; i++ {
			got, err := store.FinalizeRange(ctx, tc.span)
			if err != nil || got != tc.want {
				t.Fatalf("span %v: got %+v, want %+v, err %v", tc.span, got, tc.want, err)
			}
		}
		got, err := store.RangeCounts(ctx, tc.span)
		if err != nil || got != tc.want {
			t.Fatalf("stored counts: %+v, %v", got, err)
		}
	}
	if _, err := store.RangeCounts(ctx, Range{Pair: 999}); !errors.Is(err, sql.ErrNoRows) {
		t.Fatalf("unfinished range: %v", err)
	}
	if counts, err := store.PairCounts(ctx, 1); err != nil ||
		counts != (Counts{OnlySource: 1, OnlyTarget: 2, Changed: 1, Same: 1}) {
		t.Fatalf("pair totals: %+v, %v", counts, err)
	}
	if err := store.Insert(ctx, first, Source, []Entry{entry("late", 5)}); !errors.Is(err, ErrRangeFinalized) {
		t.Fatalf("write to finalized range: %v", err)
	}
	var differences int
	if err := store.db.QueryRowContext(ctx, "SELECT COUNT(*) FROM diff_rows").Scan(&differences); err != nil || differences != 5 {
		t.Fatalf("materialized differences: %d, %v", differences, err)
	}
}

func TestSpillCapStopsBeforeGrowingAndRollsBackBatch(t *testing.T) {
	ctx := t.Context()
	const capBytes = 10 * pageSize
	store := testStore(ctx, t, capBytes)
	batch := make([]Entry, 64)
	for i := range batch {
		batch[i] = Entry{Key: []byte(fmt.Sprintf("%03d%s", i, strings.Repeat("x", 1000)))}
	}
	err := store.Insert(ctx, Range{}, Source, batch)
	if !errors.Is(err, ErrTooLarge) {
		t.Fatalf("expected TOO_LARGE, got %v", err)
	}
	info, err := os.Stat(store.path)
	if err != nil {
		t.Fatal(err)
	}
	if info.Size() > capBytes {
		t.Fatalf("file size %d exceeds cap %d", info.Size(), capBytes)
	}
	got, err := store.FinalizeRange(ctx, Range{})
	if err != nil || got != (Counts{}) {
		t.Fatalf("failed batch leaked data: %+v, %v", got, err)
	}
	if _, err := CreateStore(ctx, t.TempDir(), 1); !errors.Is(err, ErrTooLarge) {
		t.Fatalf("invalid disk cap: %v", err)
	}
}

func TestSpillSweepRemovesOnlyAbandonedFiles(t *testing.T) {
	stateDir := t.TempDir()
	dir := spillDir(stateDir)
	if err := os.Mkdir(dir, 0700); err != nil {
		t.Fatal(err)
	}
	cutoff := time.Now().Add(-time.Hour)
	for _, tc := range []struct {
		name   string
		mtime  time.Time
		remove bool
	}{
		{"diff-123.sqlite", cutoff, true},
		{"diff-123.sqlite-wal", cutoff, true},
		{"diff-123.sqlite-shm", cutoff, true},
		{"diff-123.sqlite-journal", cutoff, true},
		{"diff-456.sqlite", time.Now(), false},
		{"history.sqlite", cutoff, false},
		{"diff-123.sqlite.backup", cutoff, false},
	} {
		path := filepath.Join(dir, tc.name)
		if err := os.WriteFile(path, nil, 0600); err != nil {
			t.Fatal(err)
		}
		if err := os.Chtimes(path, tc.mtime, tc.mtime); err != nil {
			t.Fatal(err)
		}
		t.Run(tc.name, func(t *testing.T) {
			if err := Sweep(t.Context(), stateDir, cutoff); err != nil {
				t.Fatal(err)
			}
			_, err := os.Stat(path)
			if (tc.remove && !errors.Is(err, os.ErrNotExist)) || (!tc.remove && err != nil) {
				t.Fatalf("remove=%v, stat err=%v", tc.remove, err)
			}
		})
	}
}

func TestSpillCancelAndRetain(t *testing.T) {
	t.Run("canceled run deletes spill", func(t *testing.T) {
		ctx, cancel := context.WithCancel(t.Context())
		defer cancel()
		store := testStore(ctx, t, 0)
		cancel()
		deadline := time.Now().Add(2 * time.Second)
		for time.Now().Before(deadline) {
			if _, err := os.Stat(store.path); errors.Is(err, os.ErrNotExist) {
				return
			}
			time.Sleep(time.Millisecond)
		}
		t.Fatal("canceled run left a spill file")
	})
	t.Run("retained result stays until close", func(t *testing.T) {
		ctx, cancel := context.WithCancel(t.Context())
		defer cancel()
		store := testStore(ctx, t, 0)
		if !store.Retain() {
			t.Fatal("could not retain store")
		}
		cancel()
		if _, err := store.FinalizeRange(t.Context(), Range{}); err != nil {
			t.Fatal(err)
		}
		if err := store.Close(); err != nil {
			t.Fatal(err)
		}
		if _, err := os.Stat(store.path); !errors.Is(err, os.ErrNotExist) {
			t.Fatalf("closed spill still exists: %v", err)
		}
	})
}

func TestSpillDuplicateKeyRollsBackAndRedacts(t *testing.T) {
	store := testStore(t.Context(), t, 0)
	canary := "key-canary"
	err := store.Insert(t.Context(), Range{}, Target, []Entry{
		{Key: []byte(canary)}, {Key: []byte(canary)},
	})
	if err == nil || strings.Contains(err.Error(), canary) {
		t.Fatalf("duplicate-key error should redact values: %v", err)
	}
	counts, err := store.FinalizeRange(t.Context(), Range{})
	if err != nil || counts != (Counts{}) {
		t.Fatalf("duplicate key leaked a partial batch: %+v, %v", counts, err)
	}
}

func testStore(ctx context.Context, t *testing.T, capBytes uint64) *Store {
	t.Helper()
	store, err := CreateStore(ctx, t.TempDir(), capBytes)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		if err := store.Close(); err != nil {
			t.Error(err)
		}
	})
	return store
}

func TestReclassifyChangedUpdatesPersistedCountsAtomically(t *testing.T) {
	ctx := t.Context()
	store := testStore(ctx, t, 0)
	span := Range{Pair: 1}
	for _, input := range []struct {
		side    Side
		entries []Entry
	}{
		{Source, []Entry{{Key: []byte("near")}, {Key: []byte("far")}, {Key: []byte("only-source")}}},
		{Target, []Entry{{Key: []byte("near"), Hash: RowHash{1}}, {Key: []byte("far"), Hash: RowHash{2}}}},
	} {
		if err := store.Insert(ctx, span, input.side, input.entries); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := store.ReclassifyChanged(ctx, span, nil); !errors.Is(err, ErrInvalid) {
		t.Fatalf("unfinished range: %v", err)
	}
	if _, err := store.FinalizeRange(ctx, span); err != nil {
		t.Fatal(err)
	}
	if _, err := store.ReclassifyChanged(ctx, span, [][]byte{[]byte("far"), nil}); !errors.Is(err, ErrKeyMissing) {
		t.Fatalf("invalid key: %v", err)
	}
	want := Counts{OnlySource: 1, Changed: 1, Same: 1}
	for range 2 {
		got, err := store.ReclassifyChanged(ctx, span, [][]byte{[]byte("near"), []byte("only-source"), []byte("near")})
		if err != nil || got != want {
			t.Fatalf("reclassify: %+v, %v", got, err)
		}
	}
	got, err := store.PairCounts(ctx, span.Pair)
	if err != nil || got != want {
		t.Fatalf("persisted counts: %+v, %v", got, err)
	}
	var changedKey string
	if err := store.db.QueryRowContext(ctx, "SELECT key FROM diff_rows WHERE kind=3").Scan(&changedKey); err != nil || changedKey != "far" {
		t.Fatalf("persisted mismatch after reclassification: %v", err)
	}
}

func TestCancelWaitsForInFlightConnectionBeforeRemovingSpill(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	store := testStore(ctx, t, 0)
	opCtx, done, err := store.beginOperation(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	defer done()
	conn, err := store.db.Conn(opCtx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()
	cancel()
	select {
	case <-opCtx.Done():
	case <-time.After(2 * time.Second):
		t.Fatal("store cancellation did not reach the operation")
	}
	if _, err := os.Stat(store.path); err != nil {
		t.Fatalf("spill removed before connection release: %v", err)
	}
}

func TestSpillURIUsesAbsolutePathAndEscapesReservedCharacters(t *testing.T) {
	uri := spillURI(filepath.FromSlash("C:/Data #1/diff?.sqlite"))
	if got := uri.String(); got != "file:///C:/Data%20%231/diff%3F.sqlite" {
		t.Fatalf("unexpected URI %q", got)
	}
}
