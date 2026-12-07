package schemamigrate_test

import (
	"errors"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/schemadiff"
	"github.com/doubledare704/queravue/core/internal/schemamigrate"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

func col(name, typ string, pk int) engine.ColumnDef {
	return engine.ColumnDef{Name: name, TypeName: typ, PrimaryKeyOrder: pk, IsPrimaryKey: pk > 0}
}

func snapshot(tables ...schemadiff.Table) *schemadiff.Snapshot {
	return &schemadiff.Snapshot{Family: schemadiff.Postgres, Schema: "public", Tables: tables, Unsupported: map[string]uint64{}}
}

func fixture() (source, target *schemadiff.Snapshot) {
	customers := schemadiff.Table{Name: "customers", Columns: []engine.ColumnDef{col("id", "integer", 1)}}
	orders := schemadiff.Table{
		Name: "orders", Columns: []engine.ColumnDef{col("id", "integer", 1), col("customer_id", "integer", 0)},
		ForeignKeys: []engine.ForeignKeyDef{{Name: "orders_customer_fk", Columns: []string{"customer_id"}, ReferencedTable: "customers", ReferencedColumns: []string{"id"}}},
	}
	old := schemadiff.Table{Name: "legacy", Columns: []engine.ColumnDef{col("id", "integer", 1)}}
	return snapshot(customers, orders), snapshot(old)
}

func convert(c *pb.SchemaChange) (sqldialect.Change, error) {
	switch v := c.GetChange().(type) {
	case *pb.SchemaChange_DropTable:
		return sqldialect.DropTable{}, nil
	case *pb.SchemaChange_CreateTable:
		d := v.CreateTable.GetDesign()
		var cols []sqldialect.ColumnSpec
		for _, c := range d.GetColumns() {
			cols = append(cols, sqldialect.ColumnSpec{Name: c.GetName(), TypeName: c.GetTypeName(), Nullable: c.GetNullable()})
		}
		return sqldialect.CreateTable{Design: sqldialect.TableDesign{Columns: cols, PrimaryKey: d.GetPrimaryKeyColumns()}}, nil
	case *pb.SchemaChange_AddForeignKey:
		fk := v.AddForeignKey.GetForeignKey()
		return sqldialect.AddForeignKey{ForeignKey: sqldialect.ForeignKeySpec{
			Name: fk.GetName(), Columns: fk.GetColumns(), RefTable: fk.GetReferencedTable().GetTable(), RefColumns: fk.GetReferencedColumns(),
		}}, nil
	}
	return nil, nil
}

func src(target *schemadiff.Snapshot) schemamigrate.Source {
	return schemamigrate.Source{Convert: convert, Current: target.TableDetails}
}

func ids(items []*pb.SchemaChangeItem) []string {
	out := make([]string, len(items))
	for i, it := range items {
		out[i] = it.Id
	}
	return out
}

func TestClosureAddsDependenciesAndKeepsDiffOrder(t *testing.T) {
	source, target := fixture()
	res := schemadiff.Diff(source, target)
	var fkID string
	for _, it := range res.Changes {
		if strings.HasPrefix(it.Id, "add_foreign_key") {
			fkID = it.Id
		}
	}
	if fkID == "" {
		t.Fatalf("no foreign key change in %v", ids(res.Changes))
	}
	sel, err := schemamigrate.Close(res.Changes, []string{fkID})
	if err != nil {
		t.Fatal(err)
	}
	if len(sel.Added) == 0 || len(sel.Warnings) != len(sel.Added) {
		t.Fatalf("added %v warnings %v", sel.Added, sel.Warnings)
	}
	script, err := schemamigrate.Build(sqldialect.Postgres, sel, src(target))
	if err != nil {
		t.Fatal(err)
	}
	if !script.Transactional || len(script.Statements) != len(sel.Changes) {
		t.Fatalf("transactional %v, %d statements for %v", script.Transactional, len(script.Statements), ids(sel.Changes))
	}
	last := script.Statements[len(script.Statements)-1].SQL
	if !strings.Contains(last, "FOREIGN KEY") {
		t.Fatalf("foreign key must come last, got %q", last)
	}
}

func TestBuildRunsDropsBeforeCreatesAndForeignKeysLast(t *testing.T) {
	source, target := fixture()
	res := schemadiff.Diff(source, target)
	sel, err := schemamigrate.Close(res.Changes, ids(res.Changes))
	if err != nil {
		t.Fatal(err)
	}
	script, err := schemamigrate.Build(sqldialect.Postgres, sel, src(target))
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(script.Statements[0].SQL, "DROP TABLE") || !script.Statements[0].Destructive {
		t.Fatalf("first statement %q", script.Statements[0].SQL)
	}
	if !strings.Contains(script.Statements[len(script.Statements)-1].SQL, "FOREIGN KEY") {
		t.Fatalf("last statement %q", script.Statements[len(script.Statements)-1].SQL)
	}
}

func TestCloseRejectsUnknownAndEmpty(t *testing.T) {
	source, target := fixture()
	res := schemadiff.Diff(source, target)
	for _, selected := range [][]string{nil, {"nope"}} {
		_, err := schemamigrate.Close(res.Changes, selected)
		var e *schemamigrate.Error
		if !asError(err, &e) || e.Kind != pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID {
			t.Fatalf("%v: %v", selected, err)
		}
	}
}

func TestCloseRefusesUnsupported(t *testing.T) {
	items := []*pb.SchemaChangeItem{{Id: "u", Risk: pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, Reason: "nope"}}
	_, err := schemamigrate.Close(items, []string{"u"})
	var e *schemamigrate.Error
	if !asError(err, &e) || e.Kind != pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED {
		t.Fatal(err)
	}
}

func asError(err error, target **schemamigrate.Error) bool {
	return errors.As(err, target)
}

func TestReviewMatrix(t *testing.T) {
	safe := &pb.SchemaChangeItem{Id: "a", Risk: pb.ChangeRisk_CHANGE_RISK_SAFE}
	drop := &pb.SchemaChangeItem{Id: "d", Risk: pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE}
	lossy := &pb.SchemaChangeItem{Id: "l", Risk: pb.ChangeRisk_CHANGE_RISK_LOSSY}
	view := &pb.SchemaChangeItem{Id: "v", Risk: pb.ChangeRisk_CHANGE_RISK_SAFE, BreaksViews: []string{"report"}}
	cases := []struct {
		name         string
		changes      []*pb.SchemaChangeItem
		production   bool
		confirmed    bool
		acknowledged []string
		want         pb.CompareErrorKind
	}{
		{"safe runs", []*pb.SchemaChangeItem{safe}, false, false, nil, 0},
		{"production unconfirmed", []*pb.SchemaChangeItem{safe}, true, false, nil, pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED},
		{"production confirmed", []*pb.SchemaChangeItem{safe}, true, true, nil, 0},
		{"destructive unconfirmed", []*pb.SchemaChangeItem{drop}, false, false, nil, pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED},
		{"lossy unconfirmed", []*pb.SchemaChangeItem{lossy}, false, false, nil, pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED},
		{"destructive confirmed", []*pb.SchemaChangeItem{drop}, true, true, nil, 0},
		{"view break confirmed but not acknowledged", []*pb.SchemaChangeItem{view}, false, true, nil, pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED},
		{"view break acknowledged", []*pb.SchemaChangeItem{view}, false, false, []string{"v"}, 0},
		{"acknowledged outside migration", []*pb.SchemaChangeItem{safe}, false, true, []string{"zzz"}, pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			err := schemamigrate.Review(&schemamigrate.Selection{Changes: tc.changes}, sqldialect.Script{}, tc.production, tc.confirmed, tc.acknowledged)
			if tc.want == 0 {
				if err != nil {
					t.Fatal(err)
				}
				return
			}
			var e *schemamigrate.Error
			if !asError(err, &e) || e.Kind != tc.want {
				t.Fatalf("got %v", err)
			}
		})
	}
}

func TestCloseRejectsDuplicateIDs(t *testing.T) {
	items := []*pb.SchemaChangeItem{{Id: "x"}, {Id: "x"}}
	var e *schemamigrate.Error
	if _, err := schemamigrate.Close(items, []string{"x"}); !asError(err, &e) {
		t.Fatalf("err = %v", err)
	}
}

func TestSQLiteInlineForeignKeyPullsInReferencedCreate(t *testing.T) {
	parent := schemadiff.Table{Name: "parent", Columns: []engine.ColumnDef{col("id", "integer", 1)}}
	child := schemadiff.Table{
		Name: "child", Columns: []engine.ColumnDef{col("id", "integer", 1), col("pid", "integer", 0)},
		ForeignKeys: []engine.ForeignKeyDef{{Name: "fk", Columns: []string{"pid"}, ReferencedTable: "parent", ReferencedColumns: []string{"id"}}},
	}
	source := &schemadiff.Snapshot{Family: schemadiff.SQLite, Schema: "main", Tables: []schemadiff.Table{child, parent}, Unsupported: map[string]uint64{}}
	target := &schemadiff.Snapshot{Family: schemadiff.SQLite, Schema: "main", Unsupported: map[string]uint64{}}
	res := schemadiff.Diff(source, target)
	sel, err := schemamigrate.Close(res.Changes, []string{"create_table:child"})
	if err != nil {
		t.Fatal(err)
	}
	if len(sel.Added) != 1 || sel.Added[0] != "create_table:parent" {
		t.Fatalf("added %v", sel.Added)
	}
}
