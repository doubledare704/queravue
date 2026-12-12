package tilerun

import (
	"context"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type fakeBackend struct {
	docs []engine.Document
	spec engine.CursorSpec
	read int
}

func (*fakeBackend) RunCommand(context.Context, string, engine.Document) (engine.Document, error) {
	return "", nil
}

func (b *fakeBackend) OpenCursor(_ context.Context, spec engine.CursorSpec) (engine.DocCursor, error) {
	b.spec = spec
	return &fakeCursor{b: b}, nil
}

type fakeCursor struct{ b *fakeBackend }

func (c *fakeCursor) Next(context.Context) (engine.Document, bool, error) {
	if c.b.read == len(c.b.docs) {
		return "", false, nil
	}
	c.b.read++
	return c.b.docs[c.b.read-1], true, nil
}

func (*fakeCursor) Close() error { return nil }

func TestRunMongoSQLTurnsDocumentsIntoRows(t *testing.T) {
	b := &fakeBackend{docs: []engine.Document{
		`{"_id":{"$oid":"64b000000000000000000001"},"status":"paid","total":{"$numberInt":"10"}}`,
		`{"_id":{"$oid":"64b000000000000000000002"},"status":"open","total":{"$numberDouble":"2.5"},"note":"late"}`,
		`{"_id":{"$oid":"64b000000000000000000003"},"total":null}`,
	}}
	data, failure := RunMongoSQL(context.Background(), b, "shop", "SELECT * FROM orders", generous())
	if failure != nil {
		t.Fatal(failure)
	}
	if b.spec.Kind != engine.CursorFind || b.spec.Database != "shop" || b.spec.Collection != "orders" || b.spec.Limit != 5001 || b.spec.MaxTimeMS != 1000 {
		t.Errorf("spec %+v", b.spec)
	}
	wantCols := []struct {
		name string
		kind queravuev1.ValueKind
	}{
		{"_id", queravuev1.ValueKind_VALUE_KIND_TEXT},
		{"status", queravuev1.ValueKind_VALUE_KIND_TEXT},
		{"total", queravuev1.ValueKind_VALUE_KIND_FLOAT},
		{"note", queravuev1.ValueKind_VALUE_KIND_TEXT},
	}
	if len(data.GetColumns()) != len(wantCols) {
		t.Fatalf("columns %v", data.GetColumns())
	}
	for i, want := range wantCols {
		if c := data.GetColumns()[i]; c.GetName() != want.name || c.GetKind() != want.kind {
			t.Errorf("column %d = %s %v, want %s %v", i, c.GetName(), c.GetKind(), want.name, want.kind)
		}
	}
	rows := data.GetRows()
	if len(rows) != 3 || rows[0].GetValues()[2].GetIntValue() != 10 || rows[1].GetValues()[3].GetTextValue() != "late" {
		t.Fatalf("rows %v", rows)
	}
	if _, isNull := rows[2].GetValues()[1].GetKind().(*queravuev1.Value_NullValue); !isNull {
		t.Errorf("missing field = %v, want null", rows[2].GetValues()[1])
	}
}

func TestRunMongoSQLCapsAndLimits(t *testing.T) {
	docs := make([]engine.Document, 12)
	for i := range docs {
		docs[i] = `{"n":{"$numberInt":"1"}}`
	}
	small := Bounds{Rows: 10, Bytes: 1 << 20, Timeout: time.Second}

	b := &fakeBackend{docs: docs}
	data, _ := RunMongoSQL(context.Background(), b, "shop", "SELECT n FROM t", small)
	if len(data.GetRows()) != 10 || !data.GetTruncated() || data.GetRowCountSeen() != 11 || b.read != 11 {
		t.Errorf("row cap: rows %d truncated %v seen %d read %d", len(data.GetRows()), data.GetTruncated(), data.GetRowCountSeen(), b.read)
	}

	b = &fakeBackend{docs: docs}
	if _, failure := RunMongoSQL(context.Background(), b, "shop", "SELECT n FROM t LIMIT 3", small); failure != nil || b.spec.Limit != 3 {
		t.Errorf("query limit: spec limit %d, failure %v", b.spec.Limit, failure)
	}

	b = &fakeBackend{docs: docs}
	data, _ = RunMongoSQL(context.Background(), b, "shop", "SELECT n FROM t", Bounds{Rows: 100, Bytes: 20, Timeout: time.Second})
	if !data.GetTruncated() || len(data.GetRows()) >= 12 {
		t.Errorf("byte cap: rows %d truncated %v", len(data.GetRows()), data.GetTruncated())
	}
}

func TestRunMongoSQLAggregatesAndRefusesNonSelect(t *testing.T) {
	b := &fakeBackend{docs: []engine.Document{`{"status":"paid","n":{"$numberLong":"4"}}`}}
	data, failure := RunMongoSQL(context.Background(), b, "shop", "SELECT status, COUNT(*) AS n FROM orders GROUP BY status", generous())
	if failure != nil || b.spec.Kind != engine.CursorAggregate || b.spec.Pipeline == "" || len(data.GetRows()) != 1 {
		t.Fatalf("aggregate: spec %+v failure %v", b.spec, failure)
	}

	b = &fakeBackend{}
	if _, failure := RunMongoSQL(context.Background(), b, "shop", "DELETE FROM orders", generous()); failure == nil || b.spec.Collection != "" {
		t.Errorf("non-select: failure %v, cursor opened %v", failure, b.spec.Collection != "")
	}
}
