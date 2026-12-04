package completion

import (
	"fmt"
	"strings"
	"testing"
	"time"
)

func TestMatchNamePathologicalMultiWordCompletesFast(t *testing.T) {
	cases := []struct {
		name      string
		prefix    string
		target    string
		wantClass int
		wantOK    bool
	}{
		{
			name:   "no subsequence mismatch",
			prefix: strings.Repeat("a", 23) + "b",
			target: strings.Repeat("a_", 23) + "a",
			wantOK: false,
		},
		{
			name:      "ascii word matcher backtracking",
			prefix:    strings.Repeat("a", 23) + "b",
			target:    strings.Repeat("aa_", 24) + "xb",
			wantClass: matchFuzzy,
			wantOK:    true,
		},
		{
			name:      "unicode word matcher backtracking",
			prefix:    strings.Repeat("é", 23) + "b",
			target:    strings.Repeat("éé_", 24) + "xb",
			wantClass: matchFuzzy,
			wantOK:    true,
		},
		{
			name:      "ascii word matcher long match",
			prefix:    strings.Repeat("a", 24),
			target:    strings.Repeat("aa_", 23) + "aa",
			wantClass: matchWord,
			wantOK:    true,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			start := time.Now()
			class, ok := matchName(tc.prefix, tc.target)
			elapsed := time.Since(start)
			if ok != tc.wantOK || (ok && class != tc.wantClass) {
				t.Fatalf("matchName = (%d, %v), want (%d, %v)", class, ok, tc.wantClass, tc.wantOK)
			}
			if elapsed > 5*time.Millisecond {
				t.Errorf("matchName took %v, want <= 5ms", elapsed)
			}
		})
	}
}

func TestRecencyTouchHardCapsEntriesWithinWindow(t *testing.T) {
	rec := NewRecency()
	base := time.Date(2026, 1, 1, 12, 0, 0, 0, time.UTC)
	rec.SetClock(func() time.Time { return base })

	const total = recencyMaxEntries + 500
	for i := range total {
		rec.Touch(fmt.Sprintf("table_%04d", i))
	}
	if got := len(rec.last); got != recencyMaxEntries {
		t.Fatalf("len(rec.last) = %d, want %d", got, recencyMaxEntries)
	}

	rec2 := NewRecency()
	now := base
	rec2.SetClock(func() time.Time { return now })
	for i := range total {
		now = base.Add(time.Duration(i) * time.Millisecond)
		rec2.Touch(fmt.Sprintf("item_%04d", i))
	}
	if got := len(rec2.last); got != recencyMaxEntries {
		t.Fatalf("len(rec2.last) = %d, want %d", got, recencyMaxEntries)
	}
	snap := rec2.snapshot()
	defer snap.close()
	if b := snap.bucket("item_0000"); b != 2 {
		t.Errorf("oldest entry bucket = %d, want 2 (evicted)", b)
	}
	if b := snap.bucket(fmt.Sprintf("item_%04d", total-1)); b != 0 {
		t.Errorf("newest entry bucket = %d, want 0 (retained)", b)
	}
}
