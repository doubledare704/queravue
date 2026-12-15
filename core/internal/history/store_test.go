package history_test

import (
	"context"
	"database/sql"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/history"
)

func TestStore_CapAndSearch(t *testing.T) {
	ctx := context.Background()
	// Create store with small cap = 5
	store, err := history.NewStore(":memory:", 5, nil)
	if err != nil {
		t.Fatalf("new store: %v", err)
	}
	defer func() { _ = store.Close() }()

	// Insert 10 entries
	now := time.Now()
	for i := 1; i <= 10; i++ {
		_, err := store.Append(ctx, history.Entry{
			ConnectionID: "conn-1",
			QueryText:    fmt.Sprintf("SELECT %d;", i),
			StartedAt:    now.Add(time.Duration(i) * time.Minute),
			Duration:     10 * time.Millisecond,
			RowsAffected: uint64(i),
		})
		if err != nil {
			t.Fatalf("append %d: %v", i, err)
		}
	}

	// List without filters - should be capped at 5
	entries, total, err := store.List(ctx, "", "", 100, 0)
	if err != nil {
		t.Fatalf("list: %v", err)
	}

	if total != 5 {
		t.Errorf("total count = %d, want 5 (capped)", total)
	}
	if len(entries) != 5 {
		t.Fatalf("got %d entries, want 5", len(entries))
	}

	// Should be the newest 5 (entries 10 down to 6)
	if entries[0].QueryText != "SELECT 10;" {
		t.Errorf("entries[0] = %q, want SELECT 10;", entries[0].QueryText)
	}
	if entries[4].QueryText != "SELECT 6;" {
		t.Errorf("entries[4] = %q, want SELECT 6;", entries[4].QueryText)
	}

	// Search filter
	searchEntries, searchTotal, err := store.List(ctx, "", "SELECT 9", 10, 0)
	if err != nil {
		t.Fatalf("search: %v", err)
	}
	if searchTotal != 1 || len(searchEntries) != 1 || searchEntries[0].QueryText != "SELECT 9;" {
		t.Errorf("search unexpected result: %+v", searchEntries)
	}

	// Clear
	if err := store.Clear(ctx, "conn-1"); err != nil {
		t.Fatalf("clear: %v", err)
	}

	entriesAfterClear, totalAfterClear, err := store.List(ctx, "", "", 10, 0)
	if err != nil {
		t.Fatalf("list after clear: %v", err)
	}
	if totalAfterClear != 0 || len(entriesAfterClear) != 0 {
		t.Errorf("expected 0 entries after clear, got %d", totalAfterClear)
	}
}

func TestStore_CapBoundary(t *testing.T) {
	ctx := context.Background()
	cases := []struct {
		name       string
		maxEntries int
	}{
		{"cap one", 1},
		{"cap three", 3},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			store, err := history.NewStore(":memory:", tc.maxEntries, nil)
			if err != nil {
				t.Fatalf("new store: %v", err)
			}
			defer func() { _ = store.Close() }()

			base := time.Now()
			for i := 1; i <= tc.maxEntries+2; i++ {
				if _, err := store.Append(ctx, history.Entry{
					ConnectionID: "c1",
					QueryText:    fmt.Sprintf("SELECT %d;", i),
					StartedAt:    base.Add(time.Duration(i) * time.Second),
				}); err != nil {
					t.Fatalf("append %d: %v", i, err)
				}

				entries, total, err := store.List(ctx, "", "", 100, 0)
				if err != nil {
					t.Fatalf("list after %d: %v", i, err)
				}
				wantCount := min(i, tc.maxEntries)
				if total != int64(wantCount) || len(entries) != wantCount {
					t.Fatalf("after %d inserts: total=%d len=%d, want %d", i, total, len(entries), wantCount)
				}
				if entries[0].QueryText != fmt.Sprintf("SELECT %d;", i) {
					t.Errorf("newest = %q, want SELECT %d;", entries[0].QueryText, i)
				}
				oldest := max(1, i-tc.maxEntries+1)
				if entries[len(entries)-1].QueryText != fmt.Sprintf("SELECT %d;", oldest) {
					t.Errorf("oldest = %q, want SELECT %d;", entries[len(entries)-1].QueryText, oldest)
				}
			}
		})
	}
}

func TestStoreAddsSourceColumnsToAnOldDatabase(t *testing.T) {
	path := filepath.Join(t.TempDir(), "history.db")
	old, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	_, err = old.Exec(`CREATE TABLE query_history (id INTEGER PRIMARY KEY AUTOINCREMENT, connection_id TEXT NOT NULL, query_text TEXT NOT NULL,
started_at_ms INTEGER NOT NULL, duration_ns INTEGER NOT NULL, rows_affected INTEGER NOT NULL, error_text TEXT NOT NULL DEFAULT '');
INSERT INTO query_history (connection_id, query_text, started_at_ms, duration_ns, rows_affected) VALUES ('c', 'SELECT 1', 1, 1, 0);`)
	if err != nil {
		t.Fatal(err)
	}
	_ = old.Close()
	s, err := history.NewStore(path, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = s.Close() }()
	if _, err := s.Append(t.Context(), history.Entry{ConnectionID: "c", QueryText: "SELECT 2", Source: "mcp", ClientName: "cursor"}); err != nil {
		t.Fatal(err)
	}
	entries, _, err := s.List(t.Context(), "", "", 10, 0)
	if err != nil || len(entries) != 2 || entries[0].Source != "mcp" || entries[0].ClientName != "cursor" || entries[1].Source != "" {
		t.Fatalf("%v %+v", err, entries)
	}
}
