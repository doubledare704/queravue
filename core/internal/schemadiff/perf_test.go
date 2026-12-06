package schemadiff

import (
	"context"
	"fmt"
	"testing"
	"time"
)

func largeCatalog(qs queries, tables, columns int, tweak bool) *fakeQuerier {
	f := &fakeQuerier{results: map[string][][]any{}}
	for i := 0; i < tables; i++ {
		t := fmt.Sprintf("table_%03d", i)
		for c := 0; c < columns; c++ {
			typ := "character varying(80)"
			if tweak && i%50 == 0 && c == 1 {
				typ = "character varying(20)"
			}
			pkPos := 0
			if c == 0 {
				pkPos = 1
			}
			f.results[qs.columns] = append(f.results[qs.columns], []any{t, fmt.Sprintf("c%02d", c), c + 1, typ, c != 0, nil, false, nil, pkPos})
		}
		if i > 0 {
			f.results[qs.foreignKeys] = append(f.results[qs.foreignKeys], []any{t, t + "_fk", 1, "c02", "", "table_000", "c00", "a", "a"})
		}
	}
	return f
}

func TestLargeSchemaDiffsWithinBudget(t *testing.T) {
	qs, _ := queriesFor(Postgres)
	start := time.Now()
	read := func(tweak bool) (*Snapshot, int) {
		f := largeCatalog(qs, 500, 15, tweak)
		s, err := Read(context.Background(), f, Postgres, "large")
		if err != nil {
			t.Fatal(err)
		}
		return s, len(f.queries)
	}
	source, queries := read(false)
	target, _ := read(true)
	r := Diff(source, target)
	if elapsed := time.Since(start); elapsed > 3*time.Second {
		t.Errorf("500 tables took %s", elapsed)
	}
	if queries != 8 || len(source.Tables) != 500 {
		t.Errorf("%d queries, %d tables", queries, len(source.Tables))
	}
	if len(r.Changes) != 10 || r.CountByRisk()["SAFE"] != 10 {
		t.Errorf("changes: %d %v", len(r.Changes), r.CountByRisk())
	}
}
