package sqlite

import (
	"context"
	"errors"
	"path/filepath"
	"slices"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func indexFixture(t *testing.T) (engine.IndexManager, engine.StatsProvider) {
	t.Helper()
	c, err := connect(t, map[string]string{ParamPath: filepath.Join(t.TempDir(), "i.db"), ParamCreateIfMissing: "true"})
	if err != nil {
		t.Fatal(err)
	}
	ex, _ := engine.As[engine.Executor](c)
	for _, stmt := range []string{
		`CREATE TABLE orders (id INTEGER PRIMARY KEY, customer INTEGER, created TEXT, note TEXT)`,
		`CREATE INDEX orders_customer_created ON orders (customer, created DESC)`,
		`CREATE UNIQUE INDEX orders_note ON orders (note) WHERE note IS NOT NULL`,
		`CREATE INDEX orders_lower_note ON orders (lower(note))`,
	} {
		if _, err := ex.Execute(context.Background(), engine.Statement{SQL: stmt}, &collectSink{}); err != nil {
			t.Fatal(err)
		}
	}
	im, ok := engine.As[engine.IndexManager](c)
	if !ok {
		t.Fatal("no IndexManager")
	}
	sp, ok := engine.As[engine.StatsProvider](c)
	if !ok {
		t.Fatal("no StatsProvider")
	}
	return im, sp
}

func TestListIndexes(t *testing.T) {
	im, _ := indexFixture(t)
	got, err := im.ListIndexes(context.Background(), "", "main", "orders")
	if err != nil {
		t.Fatal(err)
	}
	byName := map[string]engine.IndexInfo{}
	for _, ix := range got {
		byName[ix.Spec.Name] = ix
	}

	composite := byName["orders_customer_created"]
	if len(composite.Spec.Keys) != 2 || composite.Spec.Keys[0].Name != "customer" ||
		composite.Spec.Keys[1].Name != "created" || composite.Spec.Keys[1].Kind != engine.IndexKeyDescending {
		t.Errorf("composite keys = %+v", composite.Spec.Keys)
	}
	partial := byName["orders_note"]
	if !partial.Spec.Unique || partial.Spec.PartialPredicate != "note IS NOT NULL" {
		t.Errorf("partial = %+v", partial.Spec)
	}
	if expr := byName["orders_lower_note"]; len(expr.Spec.Keys) != 1 || !expr.Spec.Keys[0].IsExpression {
		t.Errorf("expression index keys = %+v", expr.Spec.Keys)
	}
	for _, ix := range got {
		if ix.Usage.Available {
			t.Errorf("%s: sqlite has no usage statistics", ix.Spec.Name)
		}
	}
}

func TestListIndexesUnknownTable(t *testing.T) {
	im, _ := indexFixture(t)
	_, err := im.ListIndexes(context.Background(), "", "main", "missing")
	var ee *engine.Error
	if !errors.As(err, &ee) || ee.Kind != engine.KindNotFound {
		t.Fatalf("error = %v, want not found", err)
	}
}

func TestTableStatsUnknownTable(t *testing.T) {
	_, sp := indexFixture(t)
	_, err := sp.TableStats(context.Background(), "", "main", "missing")
	var ee *engine.Error
	if !errors.As(err, &ee) || ee.Kind != engine.KindNotFound {
		t.Fatalf("error = %v, want not found", err)
	}
}

func TestTableStatsReportsPages(t *testing.T) {
	_, sp := indexFixture(t)
	st, err := sp.TableStats(context.Background(), "", "main", "orders")
	if err != nil {
		t.Fatal(err)
	}
	keys := map[string]bool{}
	for _, e := range st.Extras {
		keys[e.Key] = true
	}
	if !keys["page_size"] || !keys["page_count"] {
		t.Errorf("extras = %+v", st.Extras)
	}
}

func TestDescribeTableAndListIndexesMultipleIndexes(t *testing.T) {
	c, err := connect(t, map[string]string{ParamPath: ":memory:"})
	if err != nil {
		t.Fatal(err)
	}
	ctx := t.Context()
	conn := c.(*Conn)
	for _, stmt := range []string{
		`CREATE TABLE events (
			tenant_id INTEGER NOT NULL,
			id INTEGER NOT NULL,
			customer INTEGER,
			created TEXT,
			note TEXT,
			PRIMARY KEY (tenant_id, id)
		)`,
		`CREATE INDEX idx_events_cust_created ON events (customer, created DESC, id)`,
		`CREATE UNIQUE INDEX idx_events_note_partial ON events (note) WHERE note IS NOT NULL`,
		`CREATE INDEX idx_events_active_cust ON events (customer) WHERE customer > 0`,
		`CREATE INDEX idx_events_lower_note ON events (lower(note))`,
	} {
		if _, err := conn.Execute(ctx, engine.Statement{SQL: stmt}, nil); err != nil {
			t.Fatalf("exec %q: %v", stmt, err)
		}
	}

	details, err := conn.DescribeTable(ctx, "main", "main", "events")
	if err != nil {
		t.Fatalf("DescribeTable: %v", err)
	}
	byDef := map[string]engine.IndexDef{}
	for _, ix := range details.Indexes {
		byDef[ix.Name] = ix
	}
	if len(byDef) != 5 {
		t.Fatalf("DescribeTable indexes = %d, want 5 (%+v)", len(byDef), details.Indexes)
	}
	var pkDef engine.IndexDef
	for _, ix := range details.Indexes {
		if ix.IsPrimary {
			pkDef = ix
		}
	}
	if !pkDef.IsPrimary || !pkDef.IsUnique || !slices.Equal(pkDef.Columns, []string{"tenant_id", "id"}) {
		t.Errorf("DescribeTable pk = %+v", pkDef)
	}
	if got := byDef["idx_events_cust_created"]; got.IsUnique || got.IsPrimary || !slices.Equal(got.Columns, []string{"customer", "created", "id"}) {
		t.Errorf("DescribeTable composite = %+v", got)
	}
	if got := byDef["idx_events_note_partial"]; !got.IsUnique || got.IsPrimary || !slices.Equal(got.Columns, []string{"note"}) {
		t.Errorf("DescribeTable unique partial = %+v", got)
	}
	if got := byDef["idx_events_active_cust"]; got.IsUnique || !slices.Equal(got.Columns, []string{"customer"}) {
		t.Errorf("DescribeTable partial = %+v", got)
	}
	if got := byDef["idx_events_lower_note"]; got.IsUnique || len(got.Columns) != 0 {
		t.Errorf("DescribeTable expression = %+v", got)
	}

	listed, err := conn.ListIndexes(ctx, "main", "main", "events")
	if err != nil {
		t.Fatalf("ListIndexes: %v", err)
	}
	byInfo := map[string]engine.IndexInfo{}
	for _, ix := range listed {
		byInfo[ix.Spec.Name] = ix
	}
	if len(byInfo) != 5 {
		t.Fatalf("ListIndexes count = %d, want 5", len(byInfo))
	}
	if got := byInfo[pkDef.Name]; !got.IsPrimary || !got.Spec.Unique ||
		len(got.Spec.Keys) != 2 || got.Spec.Keys[0].Name != "tenant_id" || got.Spec.Keys[1].Name != "id" {
		t.Errorf("ListIndexes pk = %+v", got)
	}
	if got := byInfo["idx_events_cust_created"]; got.Spec.Unique || len(got.Spec.Keys) != 3 ||
		got.Spec.Keys[0] != (engine.IndexKey{Name: "customer"}) ||
		got.Spec.Keys[1] != (engine.IndexKey{Name: "created", Kind: engine.IndexKeyDescending}) ||
		got.Spec.Keys[2] != (engine.IndexKey{Name: "id"}) {
		t.Errorf("ListIndexes composite = %+v", got.Spec)
	}
	if got := byInfo["idx_events_note_partial"]; !got.Spec.Unique || got.Spec.PartialPredicate != "note IS NOT NULL" {
		t.Errorf("ListIndexes unique partial = %+v", got.Spec)
	}
	if got := byInfo["idx_events_active_cust"]; got.Spec.Unique || got.Spec.PartialPredicate != "customer > 0" {
		t.Errorf("ListIndexes partial = %+v", got.Spec)
	}
	if got := byInfo["idx_events_lower_note"]; len(got.Spec.Keys) != 1 || !got.Spec.Keys[0].IsExpression || got.Spec.Keys[0].Name != "<expression>" {
		t.Errorf("ListIndexes expression = %+v", got.Spec)
	}
}
