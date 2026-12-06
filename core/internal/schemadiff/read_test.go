package schemadiff

import (
	"context"
	"database/sql"
	"fmt"
	"reflect"
	"strings"
	"testing"

	_ "modernc.org/sqlite"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func fakeCatalog(qs queries, tables int) *fakeQuerier {
	f := &fakeQuerier{results: map[string][][]any{}}
	for i := 0; i < tables; i++ {
		t := fmt.Sprintf("t%03d", i)
		f.results[qs.columns] = append(f.results[qs.columns],
			[]any{t, "id", 1, "integer", false, nil, true, nil, 1},
			[]any{t, "name", 2, "character varying(80)", true, "'x'::character varying", false, nil, 0},
			[]any{t, "parent_id", 3, "integer", true, nil, false, nil, 0})
		f.results[qs.indexes] = append(f.results[qs.indexes],
			[]any{t, t + "_name_idx", false, "btree", nil, 1, false, "name"},
			[]any{t, t + "_name_idx", false, "btree", nil, 2, true, "id"})
		f.results[qs.uniques] = append(f.results[qs.uniques], []any{t, t + "_u", 1, "name"})
		f.results[qs.checks] = append(f.results[qs.checks], []any{t, t + "_c", "CHECK ((id > 0))"})
		f.results[qs.foreignKeys] = append(f.results[qs.foreignKeys], []any{t, t + "_fk", 1, "parent_id", "", "t000", "id", "c", "a"})
	}
	f.results[qs.views] = [][]any{{"v1", "select name from t000"}}
	f.results[qs.viewDeps] = [][]any{{"v1", "t000", "name"}, {"v1", "t000", nil}}
	f.results[qs.unsupported] = [][]any{{"trigger", 2}, {"routine", 0}}
	return f
}

func TestReadFoldsBulkRowsPerFamily(t *testing.T) {
	for _, family := range []Family{Postgres, MySQL, MSSQL} {
		t.Run(string(family), func(t *testing.T) {
			qs, _ := queriesFor(family)
			snap, err := Read(context.Background(), fakeCatalog(qs, 2), family, "app")
			if err != nil {
				t.Fatal(err)
			}
			got := snap.Tables[0]
			if got.Name != "t000" || len(got.Columns) != 3 || got.primaryKey()[0] != "id" || !got.Columns[0].Identity {
				t.Fatalf("columns: %+v", got)
			}
			if got.Columns[1].TypeName != "varchar(80)" && family == Postgres {
				t.Errorf("type not normalised: %q", got.Columns[1].TypeName)
			}
			if !reflect.DeepEqual(got.Indexes[0].Columns, []string{"name", "id"}) || got.Indexes[0].Method != "" ||
				!reflect.DeepEqual(got.Indexes[0].Descending, []bool{false, true}) {
				t.Errorf("index: %+v", got.Indexes[0])
			}
			fk := got.ForeignKeys[0]
			if fk.OnDelete != engine.ReferentialCascade && family == Postgres || fk.ReferencedTable != "t000" {
				t.Errorf("foreign key: %+v", fk)
			}
			if got.Checks[0].Expression != "id > 0" {
				t.Errorf("check: %q", got.Checks[0].Expression)
			}
			if snap.Views[0] != "v1" || len(snap.ViewDeps) == 0 || snap.Unsupported["trigger"] != 2 || len(snap.Unsupported) != 1 {
				t.Errorf("views %v deps %v unsupported %v", snap.Views, snap.ViewDeps, snap.Unsupported)
			}
		})
	}
}

func TestReadQueryCountIsIndependentOfTableCount(t *testing.T) {
	qs, _ := queriesFor(Postgres)
	counts := map[int]int{}
	for _, n := range []int{1, 500} {
		f := fakeCatalog(qs, n)
		if _, err := Read(context.Background(), f, Postgres, "public"); err != nil {
			t.Fatal(err)
		}
		counts[n] = len(f.queries)
	}
	if counts[1] != counts[500] || counts[500] != 8 {
		t.Fatalf("queries per read: %v", counts)
	}
}

func TestReadBindsSchemaOncePerPlaceholder(t *testing.T) {
	for _, family := range []Family{Postgres, MySQL, MSSQL} {
		qs, _ := queriesFor(family)
		f := fakeCatalog(qs, 1)
		if _, err := Read(context.Background(), f, family, "app"); err != nil {
			t.Fatal(err)
		}
		for query, n := range f.args {
			want := 1
			if family == MySQL {
				want = strings.Count(query, "?")
			}
			if n != want {
				t.Errorf("%s: %d arguments for %d placeholders in %.40q", family, n, want, query)
			}
		}
	}
}

func TestReadRejectsUnknownFamilyAndSQLiteSchema(t *testing.T) {
	if _, err := Read(context.Background(), &fakeQuerier{}, "oracle", ""); err == nil {
		t.Error("oracle has no reader")
	}
	if _, err := Read(context.Background(), &fakeQuerier{}, SQLite, "aux"); err == nil {
		t.Error("attached schemas are not read")
	}
}

func openSQLite(t *testing.T, script string) Querier {
	t.Helper()
	db, err := sql.Open("sqlite", ":memory:")
	if err != nil {
		t.Fatal(err)
	}
	db.SetMaxOpenConns(1)
	t.Cleanup(func() { _ = db.Close() })
	if _, err := db.Exec(script); err != nil {
		t.Fatal(err)
	}
	return FromSQL(db)
}

const sqliteScript = `
CREATE TABLE customers (id INTEGER PRIMARY KEY, email TEXT NOT NULL UNIQUE, name VARCHAR(80) DEFAULT 'x');
CREATE TABLE orders (
  id INTEGER PRIMARY KEY, customer_id INTEGER NOT NULL REFERENCES customers ON DELETE CASCADE,
  total NUMERIC(10,2) CHECK (total >= 0), note TEXT);
CREATE INDEX orders_customer ON orders (customer_id, id);
CREATE VIEW order_totals AS SELECT customer_id, SUM(total) AS spent FROM orders GROUP BY customer_id;
CREATE TRIGGER orders_ai AFTER INSERT ON orders BEGIN SELECT 1; END;`

func TestReadSQLite(t *testing.T) {
	snap, err := Read(context.Background(), openSQLite(t, sqliteScript), SQLite, "")
	if err != nil {
		t.Fatal(err)
	}
	if len(snap.Tables) != 2 || snap.Tables[0].Name != "customers" {
		t.Fatalf("tables: %+v", snap.Tables)
	}
	customers, orders := snap.Tables[0], snap.Tables[1]
	if customers.Columns[1].Nullable || customers.Columns[0].PrimaryKeyOrder != 1 {
		t.Errorf("customers columns: %+v", customers.Columns)
	}
	if got := *customers.Columns[2].DefaultValue; got != "'x'" {
		t.Errorf("default %q", got)
	}
	if len(customers.Uniques) != 1 || customers.Uniques[0].Columns[0] != "email" {
		t.Errorf("uniques: %+v", customers.Uniques)
	}
	fk := orders.ForeignKeys[0]
	if fk.ReferencedTable != "customers" || fk.ReferencedColumns[0] != "id" || fk.OnDelete != engine.ReferentialCascade {
		t.Errorf("foreign key: %+v", fk)
	}
	if len(orders.Indexes) != 1 || !reflect.DeepEqual(orders.Indexes[0].Columns, []string{"customer_id", "id"}) {
		t.Errorf("indexes: %+v", orders.Indexes)
	}
	if !reflect.DeepEqual(snap.Views, []string{"order_totals"}) {
		t.Errorf("views: %v", snap.Views)
	}
	if snap.Unsupported["trigger"] != 1 || snap.Unsupported["check_constraint"] != 1 {
		t.Errorf("unsupported: %v", snap.Unsupported)
	}
	want := []ViewDependency{
		{View: "order_totals", Table: "orders", BestEffort: true},
		{View: "order_totals", Table: "orders", Column: "customer_id", BestEffort: true},
		{View: "order_totals", Table: "orders", Column: "total", BestEffort: true},
	}
	if !reflect.DeepEqual(snap.ViewDeps, want) {
		t.Errorf("view deps: %+v", snap.ViewDeps)
	}
}

func TestReadSQLiteKeepsIntegerKeyAndIndexShape(t *testing.T) {
	script := `CREATE TABLE t (id INTEGER PRIMARY KEY, v INT);
CREATE INDEX ix_desc ON t (v DESC) WHERE v > 0;
CREATE INDEX ix_asc ON t (v);`
	snap, err := Read(context.Background(), openSQLite(t, script), SQLite, "")
	if err != nil {
		t.Fatal(err)
	}
	table := snap.Tables[0]
	if table.Columns[0].TypeName != "integer" {
		t.Errorf("rowid alias must stay INTEGER: %q", table.Columns[0].TypeName)
	}
	ixAsc, ixDesc := table.Indexes[0], table.Indexes[1]
	if ixDesc.Predicate != "v > 0" || !ixDesc.Descending[0] || ixAsc.Predicate != "" || ixAsc.Descending[0] {
		t.Errorf("indexes: %+v", table.Indexes)
	}
	plain, _ := Read(context.Background(), openSQLite(t, `CREATE TABLE t (id INTEGER PRIMARY KEY, v INT); CREATE INDEX ix_desc ON t (v);`), SQLite, "")
	if len(Diff(snap, plain).Changes) == 0 {
		t.Error("descending partial index must differ from a plain one")
	}
}

func TestReadMySQLPicksChecksQueryByFlavor(t *testing.T) {
	for _, isMariaDB := range []bool{false, true} {
		qs, _ := queriesFor(MySQL)
		f := fakeCatalog(qs, 1)
		f.results[mysqlIsMariaDB] = [][]any{{isMariaDB}}
		if _, err := Read(context.Background(), f, MySQL, "app"); err != nil {
			t.Fatal(err)
		}
		ranMariaDBChecks := false
		for _, q := range f.queries {
			ranMariaDBChecks = ranMariaDBChecks || q == mariadbChecks
		}
		if ranMariaDBChecks != isMariaDB {
			t.Errorf("mariadb=%v: ran mariadb checks query = %v", isMariaDB, ranMariaDBChecks)
		}
	}
}
