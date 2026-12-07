package schemadiff

import (
	"context"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestSchemaExistsTellsMissingFromEmpty(t *testing.T) {
	for _, f := range []Family{Postgres, MySQL, MSSQL} {
		q := &fakeQuerier{results: map[string][][]any{schemaExistsQuery[f]: {{1}}}}
		if ok, err := SchemaExists(context.Background(), q, f, "present"); err != nil || !ok {
			t.Errorf("%s: existing schema: %v %v", f, ok, err)
		}
		q = &fakeQuerier{results: map[string][][]any{}}
		if ok, err := SchemaExists(context.Background(), q, f, "typo"); err != nil || ok {
			t.Errorf("%s: missing schema: %v %v", f, ok, err)
		}
	}
	if ok, _ := SchemaExists(context.Background(), &fakeQuerier{}, SQLite, "main"); !ok {
		t.Error("sqlite has one schema")
	}
}

func TestChangeIDsAreUniqueForDottedNames(t *testing.T) {
	col := func(table, column string) Table {
		return Table{Name: table, Columns: []engine.ColumnDef{{Name: "id", TypeName: "integer", PrimaryKeyOrder: 1}, {Name: column, TypeName: "integer"}}}
	}
	source := &Snapshot{Family: Postgres, Schema: "public", Tables: []Table{
		{Name: "a", Columns: []engine.ColumnDef{{Name: "id", TypeName: "integer", PrimaryKeyOrder: 1}}},
		{Name: "a.b", Columns: []engine.ColumnDef{{Name: "id", TypeName: "integer", PrimaryKeyOrder: 1}}},
	}}
	target := &Snapshot{Family: Postgres, Schema: "public", Tables: []Table{col("a", "b.c"), col("a.b", "c")}}
	seen := map[string]bool{}
	for _, it := range Diff(source, target).Changes {
		if seen[it.Id] {
			t.Fatalf("duplicate id %q", it.Id)
		}
		seen[it.Id] = true
	}
	if len(seen) < 2 {
		t.Fatalf("ids = %v", seen)
	}
}
