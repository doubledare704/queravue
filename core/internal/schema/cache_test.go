package schema

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestCacheDottedIdentifierIsolation(t *testing.T) {
	c := NewCache()
	const sid = "s1"

	objsA := []engine.SchemaObject{{Name: "t1"}}
	objsB := []engine.SchemaObject{{Name: "t2"}}
	c.SetObjects(sid, "a.b", "c", objsA)
	c.SetObjects(sid, "a", "b.c", objsB)

	gotA, ok := c.GetObjects(sid, "a.b", "c")
	if !ok || len(gotA) != 1 || gotA[0].Name != "t1" {
		t.Fatalf("GetObjects(a.b, c) = %+v, %v; want t1", gotA, ok)
	}
	gotB, ok := c.GetObjects(sid, "a", "b.c")
	if !ok || len(gotB) != 1 || gotB[0].Name != "t2" {
		t.Fatalf("GetObjects(a, b.c) = %+v, %v; want t2", gotB, ok)
	}

	tdA := engine.TableDetails{Columns: []engine.ColumnDef{{Name: "colA"}}}
	tdB := engine.TableDetails{Columns: []engine.ColumnDef{{Name: "colB"}}}
	c.SetTableDetails(sid, "a.b", "c", "d", tdA)
	c.SetTableDetails(sid, "a", "b.c", "d", tdB)

	gotTDA, ok := c.GetTableDetails(sid, "a.b", "c", "d")
	if !ok || len(gotTDA.Columns) != 1 || gotTDA.Columns[0].Name != "colA" {
		t.Fatalf("GetTableDetails(a.b, c, d) = %+v, %v; want colA", gotTDA, ok)
	}
	gotTDB, ok := c.GetTableDetails(sid, "a", "b.c", "d")
	if !ok || len(gotTDB.Columns) != 1 || gotTDB.Columns[0].Name != "colB" {
		t.Fatalf("GetTableDetails(a, b.c, d) = %+v, %v; want colB", gotTDB, ok)
	}
}

func TestCacheInvalidateSchemaClearsTableDetails(t *testing.T) {
	c := NewCache()
	const sid = "s1"

	c.SetSchemas(sid, "db1", []string{"s1", "s2"})
	c.SetObjects(sid, "db1", "s1", []engine.SchemaObject{{Name: "t1"}})
	c.SetObjects(sid, "db1", "s2", []engine.SchemaObject{{Name: "t2"}})
	c.SetTableDetails(sid, "db1", "s1", "t1", engine.TableDetails{Columns: []engine.ColumnDef{{Name: "c1"}}})
	c.SetTableDetails(sid, "db1", "s2", "t2", engine.TableDetails{Columns: []engine.ColumnDef{{Name: "c2"}}})
	c.SetTableDetails(sid, "db2", "s1", "t3", engine.TableDetails{Columns: []engine.ColumnDef{{Name: "c3"}}})

	c.Invalidate(sid, &queravuev1.TableRef{Database: "db1", Schema: "s1"})

	if _, ok := c.GetSchemas(sid, "db1"); ok {
		t.Error("expected db1 schemas to be invalidated")
	}
	if _, ok := c.GetObjects(sid, "db1", "s1"); ok {
		t.Error("expected db1.s1 objects to be invalidated")
	}
	if _, ok := c.GetTableDetails(sid, "db1", "s1", "t1"); ok {
		t.Error("expected db1.s1.t1 table details to be invalidated")
	}
	if _, ok := c.GetObjects(sid, "db1", "s2"); !ok {
		t.Error("expected db1.s2 objects to remain cached")
	}
	if _, ok := c.GetTableDetails(sid, "db1", "s2", "t2"); !ok {
		t.Error("expected db1.s2.t2 table details to remain cached")
	}
	if _, ok := c.GetTableDetails(sid, "db2", "s1", "t3"); !ok {
		t.Error("expected db2.s1.t3 table details to remain cached")
	}
}

func TestCacheInvalidateDatabaseClearsObjectsAndTableDetails(t *testing.T) {
	c := NewCache()
	const sid = "s1"

	c.SetDatabases(sid, []string{"db1", "db2"})
	c.SetSchemas(sid, "db1", []string{"s1"})
	c.SetSchemas(sid, "db2", []string{"s1"})
	c.SetObjects(sid, "db1", "s1", []engine.SchemaObject{{Name: "t1"}})
	c.SetObjects(sid, "db2", "s1", []engine.SchemaObject{{Name: "t2"}})
	c.SetTableDetails(sid, "db1", "s1", "t1", engine.TableDetails{Columns: []engine.ColumnDef{{Name: "c1"}}})
	c.SetTableDetails(sid, "db2", "s1", "t2", engine.TableDetails{Columns: []engine.ColumnDef{{Name: "c2"}}})

	c.Invalidate(sid, &queravuev1.TableRef{Database: "db1"})

	if _, ok := c.GetDatabases(sid); ok {
		t.Error("expected databases list to be invalidated")
	}
	if _, ok := c.GetSchemas(sid, "db1"); ok {
		t.Error("expected db1 schemas to be invalidated")
	}
	if _, ok := c.GetObjects(sid, "db1", "s1"); ok {
		t.Error("expected db1.s1 objects to be invalidated")
	}
	if _, ok := c.GetTableDetails(sid, "db1", "s1", "t1"); ok {
		t.Error("expected db1.s1.t1 table details to be invalidated")
	}
	if _, ok := c.GetSchemas(sid, "db2"); !ok {
		t.Error("expected db2 schemas to remain cached")
	}
	if _, ok := c.GetObjects(sid, "db2", "s1"); !ok {
		t.Error("expected db2.s1 objects to remain cached")
	}
	if _, ok := c.GetTableDetails(sid, "db2", "s1", "t2"); !ok {
		t.Error("expected db2.s1.t2 table details to remain cached")
	}
}
