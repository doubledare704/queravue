package datadiff

import (
	"strings"
	"testing"
)

func TestKeysetPageSeeksInsteadOfScanningFromTheStart(t *testing.T) {
	ctx := t.Context()
	store := testStore(ctx, t, 0)
	rows, err := store.db.QueryContext(ctx,
		"EXPLAIN QUERY PLAN SELECT span, key, kind FROM diff_rows WHERE pair=? AND (span, key) > (?, ?) ORDER BY span, key LIMIT ?",
		1, 0, []byte("k"), 100)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = rows.Close() }()
	var plan []string
	for rows.Next() {
		var id, parent, unused int
		var detail string
		if err := rows.Scan(&id, &parent, &unused, &detail); err != nil {
			t.Fatal(err)
		}
		plan = append(plan, detail)
	}
	if err := rows.Err(); err != nil {
		t.Fatal(err)
	}
	if got := strings.Join(plan, "; "); !strings.Contains(got, "(span,key)>") {
		t.Errorf("page query does not seek on (span, key): %s", got)
	}
}
