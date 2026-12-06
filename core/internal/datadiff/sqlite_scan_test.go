package datadiff

import (
	"path/filepath"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
)

func TestSQLiteEngineScanMatchesCanonicalRow(t *testing.T) {
	ctx := t.Context()
	conn, err := sqlite.New().Connect(ctx, engine.Config{EngineID: sqlite.ID, Params: map[string]string{
		sqlite.ParamPath: filepath.Join(t.TempDir(), "data.db"), sqlite.ParamCreateIfMissing: "true",
	}}, engine.Secret{})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	executor, ok := engine.As[engine.Executor](conn)
	if !ok {
		t.Fatal("SQLite does not report an executor")
	}
	inspector, ok := engine.As[engine.SchemaInspector](conn)
	if !ok {
		t.Fatal("SQLite does not report a schema inspector")
	}
	sink := &hashSink{}
	for _, statement := range []string{
		"CREATE TABLE example (id INTEGER PRIMARY KEY, amount DECIMAL(10,2), active BOOLEAN, at DATETIME, doc JSON, guid UUID, fixed CHAR(5), empty TEXT)",
		`INSERT INTO example VALUES (1, 1.00, 1, '2026-12-05T12:30:59.123456789+02:00', '{"b":1.500,"a":2}', '12345678-9ABC-DEF0-0123-456789ABCDEF', 'ab', '')`,
	} {
		if _, err := executor.Execute(ctx, engine.Statement{SQL: statement}, sink); err != nil {
			t.Fatal(err)
		}
	}
	actual, err := inspector.DescribeTable(ctx, "", "", "example")
	if err != nil {
		t.Fatal(err)
	}
	reference := Table{Columns: []engine.ColumnDef{
		keyColumn("id", engine.VInt, 1),
		{Name: "amount", Kind: engine.VDecimal, TypeName: "numeric(10,2)"},
		{Name: "active", Kind: engine.VBool, TypeName: "boolean"},
		{Name: "at", Kind: engine.VText, TypeName: "timestamp(6) without time zone"},
		{Name: "doc", Kind: engine.VJSON, TypeName: "jsonb"},
		{Name: "guid", Kind: engine.VUUID, TypeName: "uuid"},
		{Name: "fixed", Kind: engine.VText, TypeName: "character(5)"},
		{Name: "empty", Kind: engine.VText, TypeName: "text"},
	}}
	pair, err := ResolvePair(nil, "postgres", sqlite.ID, reference, Table{Columns: actual.Columns})
	if err != nil {
		t.Fatal(err)
	}
	var sourceEncodings []Encoding
	for _, col := range pair.Columns {
		sourceEncodings = append(sourceEncodings, col.Encodings[Source])
		sink.encodings = append(sink.encodings, col.Encodings[Target])
	}
	datetime := time.Date(2026, 12, 5, 10, 30, 59, 123456000, time.UTC)
	want, err := HashRow([]engine.Value{
		engine.Int(1), engine.Decimal("1.00"), engine.Bool(true), engine.Timestamptz(datetime),
		engine.JSON(`{"a":2,"b":1.5}`), engine.UUID("12345678-9abc-def0-0123-456789abcdef"),
		engine.Text("ab   "), engine.Text(""),
	}, sourceEncodings)
	if err != nil {
		t.Fatal(err)
	}
	if summary, err := executor.Execute(ctx, engine.Statement{SQL: "SELECT * FROM example"}, sink); err != nil ||
		summary.RowsRead != 1 || sink.hash != want {
		t.Fatalf("SQLite scan did not match the reference row: %v", err)
	}
}

type hashSink struct {
	encodings []Encoding
	hash      RowHash
}

func (*hashSink) Columns([]engine.Column) error { return nil }

func (sink *hashSink) Batch(rows [][]engine.Value) error {
	for _, row := range rows {
		var err error
		sink.hash, err = HashRow(row, sink.encodings)
		if err != nil {
			return err
		}
	}
	return nil
}
