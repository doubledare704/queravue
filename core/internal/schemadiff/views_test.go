package schemadiff

import (
	"context"
	"reflect"
	"strings"
	"testing"
)

func withViews(s *Snapshot, deps []ViewDependency, views ...string) *Snapshot {
	s.Views, s.ViewDeps = views, deps
	return s
}

func TestViewsPresentOnOneSideAreListedByNameOnly(t *testing.T) {
	source := withViews(snapshot(Postgres, users()), nil, "Report", "only_source")
	target := withViews(snapshot(Postgres, users()), nil, "Report", "only_target")
	r := Diff(source, target)
	want := []string{"view only_source (source only)", "view only_target (target only)"}
	if !reflect.DeepEqual(r.NotMigrated, want) || len(r.Changes) != 0 {
		t.Errorf("not migrated %v, changes %v", r.NotMigrated, r.Changes)
	}
	folded := Diff(withViews(snapshot(MySQL, users()), nil, "REPORT"), withViews(snapshot(MySQL, users()), nil, "report"))
	if len(folded.NotMigrated) != 0 {
		t.Errorf("case-folding dialect: %v", folded.NotMigrated)
	}
}

func TestChangesThatBreakTargetViewsAreFlagged(t *testing.T) {
	deps := []ViewDependency{
		{View: "active_users", Table: "users", Column: "email"},
		{View: "user_ages", Table: "users", Column: "age"},
		{View: "user_ages", Table: "users", Column: "id"},
	}
	cases := []struct {
		name   string
		source *Snapshot
		change string
		breaks []string
	}{
		{"drop column", snapshot(Postgres, with(users(), func(u *Table) { u.Columns = u.Columns[:2] })), "drop_column:users.age", []string{"user_ages"}},
		{"retype column", snapshot(Postgres, with(users(), func(u *Table) { u.Columns[1].TypeName = "text" })), "alter_column:users.email", []string{"active_users"}},
		{"drop table", snapshot(Postgres), "drop_table:users", []string{"active_users", "user_ages"}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			target := withViews(snapshot(Postgres, users()), deps, "active_users", "user_ages")
			item := find(t, Diff(c.source, target), c.change)
			if !reflect.DeepEqual(item.BreaksViews, c.breaks) || !strings.Contains(item.Reason, "breaks view") {
				t.Errorf("breaks %v reason %q", item.BreaksViews, item.Reason)
			}
		})
	}
}

func TestNullabilityChangeDoesNotBreakViews(t *testing.T) {
	target := withViews(snapshot(Postgres, users()), []ViewDependency{{View: "v", Table: "users", Column: "age"}}, "v")
	source := snapshot(Postgres, with(users(), func(u *Table) { u.Columns[2].Nullable = false }))
	if item := find(t, Diff(source, target), "alter_column:users.age"); len(item.BreaksViews) != 0 {
		t.Errorf("%v", item.BreaksViews)
	}
}

func TestSQLiteViewDependenciesSayMayBreak(t *testing.T) {
	script := `CREATE TABLE orders (id INTEGER PRIMARY KEY, customer_id INTEGER, total NUMERIC, note TEXT);
CREATE VIEW totals AS SELECT customer_id, SUM(total) AS spent FROM orders GROUP BY customer_id;`
	target, err := Read(context.Background(), openSQLite(t, script), SQLite, "")
	if err != nil {
		t.Fatal(err)
	}
	source, err := Read(context.Background(), openSQLite(t, `CREATE TABLE orders (id INTEGER PRIMARY KEY, customer_id INTEGER);`), SQLite, "")
	if err != nil {
		t.Fatal(err)
	}
	r := Diff(source, target)
	if got := find(t, r, "drop_column:orders.total"); !reflect.DeepEqual(got.BreaksViews, []string{"totals"}) || !strings.Contains(got.Reason, "may break view totals") {
		t.Errorf("total: %v %q", got.BreaksViews, got.Reason)
	}
	if got := find(t, r, "drop_column:orders.note"); len(got.BreaksViews) != 0 {
		t.Errorf("note is not used by the view: %v", got.BreaksViews)
	}
}
