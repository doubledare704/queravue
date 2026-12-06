package schemadiff

import (
	"reflect"
	"slices"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func col(name, typ string, nullable bool) engine.ColumnDef {
	return engine.ColumnDef{Name: name, TypeName: typ, Nullable: nullable}
}

func pk(c engine.ColumnDef) engine.ColumnDef {
	c.PrimaryKeyOrder, c.IsPrimaryKey = 1, true
	return c
}

func snapshot(f Family, tables ...Table) *Snapshot {
	return &Snapshot{Family: f, Schema: "app", Tables: tables, Unsupported: map[string]uint64{}}
}

func users() Table {
	return Table{Name: "users", Columns: []engine.ColumnDef{pk(col("id", "integer", false)), col("email", "varchar(80)", false), col("age", "integer", true)}}
}

func orders() Table {
	return Table{
		Name:    "orders",
		Columns: []engine.ColumnDef{pk(col("id", "integer", false)), col("user_id", "integer", false)},
		ForeignKeys: []engine.ForeignKeyDef{{
			Name: "orders_user_fk", Columns: []string{"user_id"}, ReferencedTable: "users", ReferencedColumns: []string{"id"},
		}},
	}
}

func with(t Table, edit func(*Table)) Table {
	t.Columns = slices.Clone(t.Columns)
	t.Indexes = slices.Clone(t.Indexes)
	t.Uniques = slices.Clone(t.Uniques)
	t.Checks = slices.Clone(t.Checks)
	t.ForeignKeys = slices.Clone(t.ForeignKeys)
	edit(&t)
	return t
}

type want struct {
	id   string
	risk pb.ChangeRisk
}

func summarize(r *Result) []want {
	var out []want
	for _, c := range r.Changes {
		out = append(out, want{c.Id, c.Risk})
	}
	return out
}

const (
	safe        = pb.ChangeRisk_CHANGE_RISK_SAFE
	destructive = pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE
	lossy       = pb.ChangeRisk_CHANGE_RISK_LOSSY
	unsupported = pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED
)

func TestDiffTableScenariosPerFamily(t *testing.T) {
	cases := []struct {
		name           string
		source, target []Table
		want           []want
	}{
		{"identical", []Table{users(), orders()}, []Table{users(), orders()}, nil},
		{"new table with foreign key", []Table{users(), orders()}, []Table{users()},
			[]want{{"create_table:orders", safe}, {"add_foreign_key:orders.orders_user_fk", safe}}},
		{"dropped table", []Table{users()}, []Table{users(), {Name: "audit", Columns: []engine.ColumnDef{col("id", "integer", false)}}},
			[]want{{"drop_table:audit", destructive}}},
		{"added nullable column", []Table{with(users(), func(u *Table) { u.Columns = append(u.Columns, col("nick", "text", true)) })}, []Table{users()},
			[]want{{"add_column:users.nick", safe}}},
		{"added NOT NULL column without default", []Table{with(users(), func(u *Table) { u.Columns = append(u.Columns, col("nick", "text", false)) })}, []Table{users()},
			[]want{{"add_column:users.nick", lossy}}},
		{"dropped column", []Table{with(users(), func(u *Table) { u.Columns = u.Columns[:2] })}, []Table{users()},
			[]want{{"drop_column:users.age", destructive}}},
		{"widened varchar", []Table{with(users(), func(u *Table) { u.Columns[1].TypeName = "varchar(200)" })}, []Table{users()},
			[]want{{"alter_column:users.email", safe}}},
		{"narrowed varchar", []Table{with(users(), func(u *Table) { u.Columns[1].TypeName = "varchar(20)" })}, []Table{users()},
			[]want{{"alter_column:users.email", lossy}}},
		{"integer widened to bigint", []Table{with(users(), func(u *Table) { u.Columns[2].TypeName = "bigint" })}, []Table{users()},
			[]want{{"alter_column:users.age", safe}}},
		{"bigint narrowed to integer", []Table{users()}, []Table{with(users(), func(u *Table) { u.Columns[2].TypeName = "bigint" })},
			[]want{{"alter_column:users.age", lossy}}},
		{"nullable to NOT NULL", []Table{with(users(), func(u *Table) { u.Columns[2].Nullable = false })}, []Table{users()},
			[]want{{"alter_column:users.age", lossy}}},
		{"NOT NULL to nullable", []Table{users()}, []Table{with(users(), func(u *Table) { u.Columns[2].Nullable = false })},
			[]want{{"alter_column:users.age", safe}}},
		{"identity change", []Table{with(users(), func(u *Table) { u.Columns[0].Identity = true })}, []Table{users()},
			[]want{{"alter_column:users.id", unsupported}}},
		{"primary key change", []Table{with(users(), func(u *Table) { u.Columns[0].PrimaryKeyOrder = 0; u.Columns[1].PrimaryKeyOrder = 1 })}, []Table{users()},
			[]want{{"alter_primary_key:users", unsupported}}},
		{"added index", []Table{with(users(), func(u *Table) {
			u.Indexes = []Index{{IndexDef: engine.IndexDef{Name: "users_email", Columns: []string{"email"}}}}
		})}, []Table{users()}, []want{{"add_index:users.users_email", safe}}},
		{"changed index", []Table{with(users(), func(u *Table) {
			u.Indexes = []Index{{IndexDef: engine.IndexDef{Name: "users_email", Columns: []string{"email"}, IsUnique: true}}}
		})}, []Table{with(users(), func(u *Table) {
			u.Indexes = []Index{{IndexDef: engine.IndexDef{Name: "users_email", Columns: []string{"email"}}}}
		})}, []want{{"drop_index:users.users_email", destructive}, {"add_index:users.users_email", safe}}},
		{"added check", []Table{with(users(), func(u *Table) { u.Checks = []Check{{Name: "age_ok", Expression: "age > 0"}} })}, []Table{users()},
			[]want{{"add_check:users.age_ok", safe}}},
		{"unique matched by columns not name", []Table{with(users(), func(u *Table) { u.Uniques = []Unique{{Name: "a", Columns: []string{"email"}}} })},
			[]Table{with(users(), func(u *Table) { u.Uniques = []Unique{{Name: "b", Columns: []string{"email"}}} })}, nil},
		{"foreign key action change", []Table{users(), with(orders(), func(o *Table) { o.ForeignKeys[0].OnDelete = engine.ReferentialCascade })}, []Table{users(), orders()},
			[]want{{"drop_foreign_key:orders.orders_user_fk", destructive}, {"add_foreign_key:orders.orders_user_fk", safe}}},
		{"foreign key renamed only", []Table{users(), with(orders(), func(o *Table) { o.ForeignKeys[0].Name = "other" })}, []Table{users(), orders()}, nil},
	}
	for _, family := range []Family{Postgres, MySQL, MSSQL} {
		for _, c := range cases {
			t.Run(string(family)+"/"+c.name, func(t *testing.T) {
				got := summarize(Diff(snapshot(family, c.source...), snapshot(family, c.target...)))
				if !reflect.DeepEqual(got, c.want) {
					t.Fatalf("changes\n got %v\nwant %v", got, c.want)
				}
			})
		}
	}
}

func TestDiffSQLiteCannotAlterConstraintsOfExistingTables(t *testing.T) {
	source := snapshot(SQLite, users(), orders())
	target := snapshot(SQLite, users(), with(orders(), func(o *Table) { o.ForeignKeys = nil }))
	got := Diff(source, target).Changes
	if len(got) != 1 || got[0].Risk != unsupported || !strings.Contains(got[0].Reason, "SQLite") {
		t.Fatalf("changes: %v", got)
	}
}

func TestDiffMatchesNamesCaseInsensitivelyWhereDialectFolds(t *testing.T) {
	upper := with(users(), func(u *Table) {
		u.Name = "USERS"
		u.Columns[1].Name = "EMAIL"
	})
	for _, f := range []Family{MySQL, MSSQL, SQLite} {
		if got := Diff(snapshot(f, upper), snapshot(f, users())).Changes; len(got) != 0 {
			t.Errorf("%s: %v", f, got)
		}
	}
	if got := Diff(snapshot(Postgres, upper), snapshot(Postgres, users())).Changes; len(got) != 2 {
		t.Errorf("postgres keeps case: %v", got)
	}
}

func TestDiffOrdersChangesAndLinksDependencies(t *testing.T) {
	source := snapshot(Postgres,
		with(users(), func(u *Table) { u.Columns = append(u.Columns, col("tag", "text", true)) }),
		orders(),
		Table{Name: "tags", Columns: []engine.ColumnDef{pk(col("id", "integer", false)), col("user_id", "integer", false)},
			ForeignKeys: []engine.ForeignKeyDef{{Name: "tags_fk", Columns: []string{"user_id"}, ReferencedTable: "users", ReferencedColumns: []string{"id"}}}})
	target := snapshot(Postgres, users(), with(orders(), func(o *Table) { o.ForeignKeys = nil }),
		Table{Name: "legacy", Columns: []engine.ColumnDef{col("id", "integer", false)},
			ForeignKeys: []engine.ForeignKeyDef{{Name: "legacy_fk", Columns: []string{"id"}, ReferencedTable: "users", ReferencedColumns: []string{"id"}}}})
	r := Diff(source, target)
	var ids []string
	for _, c := range r.Changes {
		ids = append(ids, c.Id)
	}
	wantIDs := []string{"drop_table:legacy", "create_table:tags", "add_column:users.tag", "add_foreign_key:orders.orders_user_fk", "add_foreign_key:tags.tags_fk"}
	wantOrder := []string{"drop_table:legacy", "create_table:tags", "add_column:users.tag", "add_foreign_key:orders.orders_user_fk", "add_foreign_key:tags.tags_fk"}
	slices.Sort(ids)
	slices.Sort(wantIDs)
	if !reflect.DeepEqual(ids, wantIDs) {
		t.Fatalf("ids %v", ids)
	}
	var gotOrder []string
	for _, c := range r.Changes {
		gotOrder = append(gotOrder, c.Id)
	}
	if !reflect.DeepEqual(gotOrder, wantOrder) {
		t.Errorf("order\n got %v\nwant %v", gotOrder, wantOrder)
	}
	fk := find(t, r, "add_foreign_key:tags.tags_fk")
	if !slices.Contains(fk.DependsOn, "create_table:tags") {
		t.Errorf("foreign key must wait for its table: %v", fk.DependsOn)
	}
	counts := r.CountByRisk()
	if counts["DESTRUCTIVE"] != 1 || counts["SAFE"] != 4 {
		t.Errorf("risk counts: %v", counts)
	}
}

func TestDiffDropTableWaitsForForeignKeysPointingAtIt(t *testing.T) {
	source := snapshot(Postgres, with(orders(), func(o *Table) { o.ForeignKeys = nil }))
	target := snapshot(Postgres, users(), orders())
	r := Diff(source, target)
	drop := find(t, r, "drop_table:users")
	if !slices.Contains(drop.DependsOn, "drop_foreign_key:orders.orders_user_fk") {
		t.Errorf("depends_on %v", drop.DependsOn)
	}
	dropColumn := Diff(snapshot(Postgres, with(orders(), func(o *Table) { o.Columns = o.Columns[:1]; o.ForeignKeys = nil }), users()), target)
	if c := find(t, dropColumn, "drop_column:orders.user_id"); !slices.Contains(c.DependsOn, "drop_foreign_key:orders.orders_user_fk") {
		t.Errorf("column drop must wait for the key on it: %v", c.DependsOn)
	}
}

func TestDiffDifferentFamiliesIsUnsupported(t *testing.T) {
	r := Diff(snapshot(Postgres, users()), snapshot(MySQL, users()))
	if len(r.Changes) != 1 || r.Changes[0].Risk != unsupported || !strings.Contains(r.Changes[0].Reason, "different families") {
		t.Fatalf("%v", r.Changes)
	}
}

func TestDiffReportsUnsupportedObjectsAsLargerCount(t *testing.T) {
	a, b := snapshot(Postgres), snapshot(Postgres)
	a.Unsupported["trigger"], b.Unsupported["trigger"], b.Unsupported["routine"] = 3, 5, 1
	if got := Diff(a, b).Unsupported; !reflect.DeepEqual(got, map[string]uint64{"trigger": 5, "routine": 1}) {
		t.Errorf("%v", got)
	}
}

func find(t *testing.T, r *Result, id string) *pb.SchemaChangeItem {
	t.Helper()
	for _, c := range r.Changes {
		if c.Id == id {
			return c
		}
	}
	t.Fatalf("no change %s in %v", id, summarize(r))
	return nil
}

func TestDiffDropsMutuallyReferencingTablesWithoutCycle(t *testing.T) {
	a := Table{Name: "a", Columns: []engine.ColumnDef{pk(col("id", "integer", false)), col("b_id", "integer", true)},
		ForeignKeys: []engine.ForeignKeyDef{{Name: "a_b", Columns: []string{"b_id"}, ReferencedTable: "b", ReferencedColumns: []string{"id"}}}}
	b := Table{Name: "b", Columns: []engine.ColumnDef{pk(col("id", "integer", false)), col("a_id", "integer", true)},
		ForeignKeys: []engine.ForeignKeyDef{{Name: "b_a", Columns: []string{"a_id"}, ReferencedTable: "a", ReferencedColumns: []string{"id"}}}}
	r := Diff(snapshot(Postgres), snapshot(Postgres, a, b))
	for _, id := range []string{"drop_table:a", "drop_table:b"} {
		for _, dep := range find(t, r, id).DependsOn {
			if strings.HasPrefix(dep, "drop_table:") {
				t.Errorf("%s waits for another table drop: %v", id, dep)
			}
		}
	}
	if find(t, r, "drop_table:a").DependsOn[0] != "drop_foreign_key:b.b_a" {
		t.Errorf("%v", find(t, r, "drop_table:a").DependsOn)
	}
}

func TestDiffForeignKeyWaitsForNewColumnAndItsUniqueKey(t *testing.T) {
	source := snapshot(Postgres,
		with(users(), func(u *Table) {
			u.Columns = append(u.Columns, col("code", "text", false))
			u.Uniques = []Unique{{Name: "users_code", Columns: []string{"code"}}}
		}),
		with(orders(), func(o *Table) {
			o.ForeignKeys = []engine.ForeignKeyDef{{Name: "orders_code", Columns: []string{"user_id"}, ReferencedTable: "users", ReferencedColumns: []string{"code"}}}
		}))
	fk := find(t, Diff(source, snapshot(Postgres, users(), orders())), "add_foreign_key:orders.orders_code")
	for _, want := range []string{"add_column:users.code", "add_unique:users.users_code"} {
		if !slices.Contains(fk.DependsOn, want) {
			t.Errorf("%s missing from %v", want, fk.DependsOn)
		}
	}
}

func TestDiffUniqueWithSameNameAndNewColumnsDropsFirst(t *testing.T) {
	old := with(users(), func(u *Table) { u.Uniques = []Unique{{Name: "u", Columns: []string{"email"}}} })
	now := with(users(), func(u *Table) { u.Uniques = []Unique{{Name: "u", Columns: []string{"email", "age"}}} })
	r := Diff(snapshot(Postgres, now), snapshot(Postgres, old))
	if got := find(t, r, "add_unique:users.u").DependsOn; !reflect.DeepEqual(got, []string{"drop_unique:users.u"}) {
		t.Errorf("%v", got)
	}
}

func TestDiffColumnDropWaitsForForeignKeyOfAnotherTable(t *testing.T) {
	source := snapshot(Postgres, with(users(), func(u *Table) { u.Columns = u.Columns[:1] }), with(orders(), func(o *Table) { o.ForeignKeys = nil }))
	source.Tables[0].Columns = append(source.Tables[0].Columns, col("email", "varchar(80)", false))
	target := snapshot(Postgres, with(users(), func(u *Table) {
		u.Uniques = []Unique{{Name: "u", Columns: []string{"email"}}}
	}), with(orders(), func(o *Table) {
		o.ForeignKeys = []engine.ForeignKeyDef{{Name: "by_email", Columns: []string{"user_id"}, ReferencedTable: "users", ReferencedColumns: []string{"age"}}}
	}))
	r := Diff(source, target)
	if got := find(t, r, "drop_column:users.age").DependsOn; !slices.Contains(got, "drop_foreign_key:orders.by_email") {
		t.Errorf("%v", got)
	}
}

func TestDiffUsesTargetNamesForExistingTables(t *testing.T) {
	upper := with(users(), func(u *Table) { u.Name = "USERS"; u.Columns = append(u.Columns, col("nick", "text", true)) })
	r := Diff(snapshot(MySQL, upper), snapshot(MySQL, users()))
	if item := find(t, r, "add_column:users.nick"); item.Table.Table != "users" {
		t.Errorf("table %q", item.Table.Table)
	}
}

func TestDiffCheckReplacementDependsOnDropUnderTargetName(t *testing.T) {
	old := with(users(), func(u *Table) { u.Checks = []Check{{Name: "age_ok", Expression: "age > 0"}} })
	now := with(users(), func(u *Table) { u.Checks = []Check{{Name: "AGE_OK", Expression: "age > 1"}} })
	r := Diff(snapshot(MySQL, now), snapshot(MySQL, old))
	if got := find(t, r, "add_check:users.AGE_OK").DependsOn; !reflect.DeepEqual(got, []string{"drop_check:users.age_ok"}) {
		t.Errorf("%v", got)
	}
}

func TestDiffSQLiteNewTableCarriesItsForeignKeys(t *testing.T) {
	r := Diff(snapshot(SQLite, users(), orders()), snapshot(SQLite, users()))
	if len(r.Changes) != 1 {
		t.Fatalf("%v", summarize(r))
	}
	if n := len(r.Changes[0].Change.GetCreateTable().Design.ForeignKeys); n != 1 {
		t.Errorf("foreign keys in design: %d", n)
	}
}

func TestDiffTableOnlyViewDependencyFlagsEveryColumnChange(t *testing.T) {
	target := withViews(snapshot(MSSQL, users()), []ViewDependency{{View: "v", Table: "users"}}, "v")
	r := Diff(snapshot(MSSQL, with(users(), func(u *Table) { u.Columns = u.Columns[:2] })), target)
	item := find(t, r, "drop_column:users.age")
	if !reflect.DeepEqual(item.BreaksViews, []string{"v"}) || !strings.Contains(item.Reason, "may break view v") {
		t.Errorf("%v %q", item.BreaksViews, item.Reason)
	}
}
