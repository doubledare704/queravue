package schemadiff

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestDiffMarksPossibleRename(t *testing.T) {
	id := pk(col("id", "integer", false))
	cases := []struct {
		name   string
		source []engine.ColumnDef
		target []engine.ColumnDef
		pairs  map[string]string
	}{
		{"same type at the same position",
			[]engine.ColumnDef{id, col("full_name", "text", true), col("age", "integer", true)},
			[]engine.ColumnDef{id, col("name", "text", true), col("age", "integer", true)},
			map[string]string{"drop_column:people.name": "add_column:people.full_name"}},
		{"same enum labels",
			[]engine.ColumnDef{id, col("active", "enum('Y','N')", true)},
			[]engine.ColumnDef{id, col("enabled", "enum('Y','N')", true)},
			map[string]string{"drop_column:people.enabled": "add_column:people.active"}},
		{"enum labels differ in case",
			[]engine.ColumnDef{id, col("active", "enum('Y','N')", true)},
			[]engine.ColumnDef{id, col("enabled", "enum('y','n')", true)},
			nil},
		{"set labels differ in case",
			[]engine.ColumnDef{id, col("tags", "set('Red','Blue')", true)},
			[]engine.ColumnDef{id, col("labels", "set('red','blue')", true)},
			nil},
		{"nullability does not matter",
			[]engine.ColumnDef{id, col("full_name", "text", false)},
			[]engine.ColumnDef{id, col("name", "text", true)},
			map[string]string{"drop_column:people.name": "add_column:people.full_name"}},
		{"two renames in one table",
			[]engine.ColumnDef{id, col("first", "text", true), col("born", "date", true)},
			[]engine.ColumnDef{id, col("given", "text", true), col("birthday", "date", true)},
			map[string]string{"drop_column:people.given": "add_column:people.first", "drop_column:people.birthday": "add_column:people.born"}},
		{"different type",
			[]engine.ColumnDef{id, col("full_name", "varchar(80)", true)},
			[]engine.ColumnDef{id, col("name", "text", true)},
			nil},
		{"different position",
			[]engine.ColumnDef{id, col("age", "integer", true), col("full_name", "text", true)},
			[]engine.ColumnDef{id, col("name", "text", true), col("age", "integer", true)},
			nil},
		{"drop without an add",
			[]engine.ColumnDef{id},
			[]engine.ColumnDef{id, col("name", "text", true)},
			nil},
		{"add without a drop",
			[]engine.ColumnDef{id, col("name", "text", true)},
			[]engine.ColumnDef{id},
			nil},
	}
	for _, c := range cases {
		for _, f := range []Family{Postgres, MySQL, MSSQL, SQLite} {
			t.Run(c.name+"/"+string(f), func(t *testing.T) {
				r := Diff(snapshot(f, Table{Name: "people", Columns: c.source}), snapshot(f, Table{Name: "people", Columns: c.target}))
				want := map[string]string{}
				for drop, add := range c.pairs {
					want[drop], want[add] = add, drop
				}
				for _, item := range r.Changes {
					if item.PossibleRenameWith != want[item.Id] {
						t.Errorf("%s: possible rename with %q, want %q", item.Id, item.PossibleRenameWith, want[item.Id])
					}
				}
			})
		}
	}
}

func TestPossibleRenameKeepsDropAndAdd(t *testing.T) {
	id := pk(col("id", "integer", false))
	r := Diff(snapshot(Postgres, Table{Name: "people", Columns: []engine.ColumnDef{id, col("full_name", "text", true)}}),
		snapshot(Postgres, Table{Name: "people", Columns: []engine.ColumnDef{id, col("name", "text", true)}}))
	if got := find(t, r, "drop_column:people.name"); got.Risk != destructive {
		t.Errorf("drop risk %v", got.Risk)
	}
	if got := find(t, r, "add_column:people.full_name"); got.GetChange().GetAddColumn() == nil {
		t.Errorf("add change %v", got.GetChange())
	}
}
