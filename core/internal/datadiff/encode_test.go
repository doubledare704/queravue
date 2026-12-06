package datadiff

import (
	"bytes"
	"errors"
	"math"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestCanonicalValueMatrix(t *testing.T) {
	instant := time.Date(2026, 12, 5, 12, 30, 59, 123456789, time.FixedZone("plus two", 7200))
	type input struct {
		id, native string
		value      engine.Value
	}
	pg := func(native string, value engine.Value) input { return input{"postgres", native, value} }
	my := func(native string, value engine.Value) input { return input{"mysql", native, value} }
	ms := func(native string, value engine.Value) input { return input{"mssql", native, value} }
	sq := func(native string, value engine.Value) input { return input{"sqlite", native, value} }
	cases := []struct {
		name   string
		kind   engine.ValueKind
		inputs []input
	}{
		{"null", engine.VText, []input{pg("text", engine.Null()), my("varchar", engine.Null()), ms("varchar", engine.Null()), sq("text", engine.Null())}},
		{"bool", engine.VBool, []input{pg("bool", engine.Bool(true)), my("tinyint(1)", engine.Int(1)), ms("bit", engine.Bool(true)), sq("boolean", engine.Int(1))}},
		{"bigint", engine.VInt, []input{pg("int8", engine.Int(math.MaxInt64)), my("bigint", engine.Int(math.MaxInt64)), ms("bigint", engine.Int(math.MaxInt64)), sq("integer", engine.Int(math.MaxInt64))}},
		{"decimal", engine.VDecimal, []input{pg("numeric", engine.Decimal("1.00")), my("decimal", engine.Decimal("1.00000")), ms("decimal", engine.Decimal("10e-1")), sq("numeric", engine.Int(1))}},
		{"float negative zero", engine.VFloat, []input{pg("float8", engine.Float(math.Copysign(0, -1))), my("double", engine.Float(0)), ms("float", engine.Float(0)), sq("real", engine.Float(0))}},
		{"text", engine.VText, []input{pg("text", engine.Text("é𐍈  ")), my("varchar", engine.Text("é𐍈  ")), ms("nvarchar", engine.Text("é𐍈  ")), sq("text", engine.Text("é𐍈  "))}},
		{"char", engine.VText, []input{pg("character(5)", engine.Text("ab   ")), my("char(5)", engine.Text("ab")), ms("nchar(5)", engine.Text("ab   ")), sq("char(5)", engine.Text("ab"))}},
		{"bytes", engine.VBytes, []input{pg("bytea", engine.Bytes([]byte{0, 255})), my("blob", engine.Bytes([]byte{0, 255})), ms("varbinary", engine.Bytes([]byte{0, 255})), sq("blob", engine.Bytes([]byte{0, 255}))}},
		{"zoned time", engine.VTimestamptz, []input{
			pg("timestamp(6) with time zone", engine.Timestamptz(instant.Truncate(time.Microsecond))),
			my("timestamp(6)", engine.Text("2026-12-05 10:30:59.123456")),
			ms("datetimeoffset(7)", engine.Timestamptz(instant.Truncate(100*time.Nanosecond))),
			sq("datetime", engine.Text("2026-12-05T12:30:59.123456789+02:00")),
		}},
		{"date", engine.VTimestamptz, []input{
			pg("date", engine.Text("2026-12-05")), my("date", engine.Text("2026-12-05")),
			ms("date", engine.Text("2026-12-05")), sq("date", engine.Timestamptz(time.Date(2026, 12, 5, 0, 0, 0, 0, time.UTC))),
		}},
		{"JSON", engine.VJSON, []input{
			pg("jsonb", engine.JSON(`{"a":2,"b":1,"c":1.50,"arr":[0,-0,1e1]}`)),
			my("json", engine.JSON(`{"a":2,"b":1,"c":1.5,"arr":[-0,0.0,10]}`)),
			ms("nvarchar", engine.Text(`{"b":1.0,"a":2,"arr":[0,0,10],"c":1.500}`)),
			sq("text", engine.Text(`{"c":15e-1,"arr":[0,0,10],"a":2.0,"b":1e0}`)),
		}},
		{"UUID", engine.VUUID, []input{
			pg("uuid", engine.UUID("12345678-9abc-def0-0123-456789abcdef")),
			my("char(36)", engine.Text("12345678-9ABC-DEF0-0123-456789ABCDEF")),
			ms("uniqueidentifier", engine.Bytes([]byte{0x78, 0x56, 0x34, 0x12, 0xbc, 0x9a, 0xf0, 0xde, 0x01, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef})),
			sq("uuid", engine.Text("12345678-9ABC-DEF0-0123-456789ABCDEF")),
		}},
		{"array", engine.VArray, []input{
			pg("integer[]", engine.Array([]engine.Value{engine.Null(), engine.Array([]engine.Value{engine.Int(100)})})),
			pg("numeric[]", engine.Array([]engine.Value{engine.Null(), engine.Array([]engine.Value{engine.Decimal("1e2")})})),
		}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			for i, source := range tc.inputs {
				for _, target := range tc.inputs[i+1:] {
					src := engine.ColumnDef{Name: "a", Kind: tc.kind, TypeName: source.native}
					dst := engine.ColumnDef{Name: "b", Kind: tc.kind, TypeName: target.native}
					column, err := resolveColumn(source.id, target.id, src, dst)
					if err != nil {
						t.Fatal(err)
					}
					a, err := HashRow([]engine.Value{source.value}, column.Encodings[Source:Source+1])
					if err != nil {
						t.Fatalf("%s: %v", source.id, err)
					}
					b, err := HashRow([]engine.Value{target.value}, column.Encodings[Target:Target+1])
					if err != nil || a != b {
						t.Errorf("%s vs %s: hashes should match (%v)", source.id, target.id, err)
					}
				}
			}
		})
	}
}

func TestCanonicalDistinctions(t *testing.T) {
	cases := []struct {
		name        string
		kind        engine.ValueKind
		left, right engine.Value
	}{
		{"null and empty string", engine.VText, engine.Null(), engine.Text("")},
		{"null and empty bytes", engine.VBytes, engine.Null(), engine.Bytes(nil)},
		{"null and empty array", engine.VArray, engine.Null(), engine.Array(nil)},
		{"SQL null and JSON null", engine.VJSON, engine.Null(), engine.JSON("null")},
		{"trailing spaces", engine.VText, engine.Text("ab"), engine.Text("ab ")},
		{"Unicode codepoints", engine.VText, engine.Text("é"), engine.Text("e\u0301")},
		{"array element bounds", engine.VArray, engine.Array([]engine.Value{engine.Text("ab"), engine.Text("c")}), engine.Array([]engine.Value{engine.Text("a"), engine.Text("bc")})},
		{"array order", engine.VArray, engine.Array([]engine.Value{engine.Int(1), engine.Int(2)}), engine.Array([]engine.Value{engine.Int(2), engine.Int(1)})},
		{"JSON precision", engine.VJSON, engine.JSON("9007199254740992"), engine.JSON("9007199254740993")},
		{"negative decimal", engine.VDecimal, engine.Decimal("-0.01"), engine.Decimal("0.01")},
		{"NaN and null on supporting engine", engine.VFloat, engine.Float(math.NaN()), engine.Null()},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			encoding := Encoding{Kind: tc.kind}
			a, errA := EncodeValue(tc.left, encoding)
			b, errB := EncodeValue(tc.right, encoding)
			if errA != nil || errB != nil || bytes.Equal(a, b) {
				t.Fatalf("values must encode differently: %v, %v", errA, errB)
			}
		})
	}
}

func TestCompositeKeyUsesUnambiguousFrames(t *testing.T) {
	enc := []Encoding{{Kind: engine.VText}, {Kind: engine.VText}}
	a, err := EncodeKey([]engine.Value{engine.Text("ab"), engine.Text("c")}, enc)
	if err != nil {
		t.Fatal(err)
	}
	b, err := EncodeKey([]engine.Value{engine.Text("a"), engine.Text("bc")}, enc)
	if err != nil || bytes.Equal(a, b) {
		t.Fatalf("keys must be distinct: %v", err)
	}
	_, err = EncodeKey([]engine.Value{engine.Null(), engine.Text("")}, enc)
	if !errors.Is(err, ErrKeyMissing) {
		t.Fatalf("null key: %v", err)
	}
}

func TestNaNFoldsOnlyWhenCounterpartCannotStoreIt(t *testing.T) {
	col := engine.ColumnDef{Kind: engine.VFloat}
	for _, other := range []string{"mysql", "mssql", "sqlite", "postgres"} {
		plan, err := resolveColumn("postgres", other, col, col)
		if err != nil {
			t.Fatal(err)
		}
		equal, err := plan.Equal(engine.Float(math.NaN()), engine.Null())
		if err != nil || equal != (other != "postgres") {
			t.Fatalf("%s: equal=%t, err=%v", other, equal, err)
		}
	}
}

func TestAbsoluteToleranceNearDecimalBoundary(t *testing.T) {
	column := ColumnPair{Tolerance: 0.125, Encodings: [2]Encoding{{Kind: engine.VDecimal}, {Kind: engine.VDecimal}}}
	for _, tc := range []struct {
		right string
		equal bool
	}{
		{"9007199254740993.124", true}, {"9007199254740993.125", true}, {"9007199254740993.126", false},
	} {
		equal, err := column.Equal(engine.Decimal("9007199254740993"), engine.Decimal(tc.right))
		if err != nil || equal != tc.equal {
			t.Fatalf("equal=%v, err=%v", equal, err)
		}
	}
}

func FuzzEncodeValue(f *testing.F) {
	for i, seed := range []string{"", "true", "42", "0", "10.0e-5", "é𐍈", "\x00", "1999-12-31T23:59:59.9Z", `{"b":1,"a":[-0]}`, "12345678-9abc-def0-0123-456789abcdef", "array"} {
		f.Add(uint8(i), seed, uint64(0x8000000000000000))
	}
	f.Fuzz(func(t *testing.T, kind uint8, text string, bits uint64) {
		value := engine.Value{Kind: engine.ValueKind(kind), Str: text, Bytes: []byte(text), Float: math.Float64frombits(bits), Int: int64(bits), Bool: bits&1 != 0, Time: time.Unix(int64(bits)%86400, 0)}
		if value.Kind == engine.VArray {
			value.Array = []engine.Value{engine.Text(text), engine.Array([]engine.Value{engine.Decimal(text)})}
		}
		enc := Encoding{Kind: value.Kind, SQLServerWireUUID: bits&1 != 0}
		a, errA := EncodeValue(value, enc)
		b, errB := EncodeValue(value, enc)
		if (errA == nil) != (errB == nil) || !bytes.Equal(a, b) {
			t.Fatal("encoding is not deterministic")
		}
	})
}

func TestNonFiniteDecimalRowsHaveCanonicalHashes(t *testing.T) {
	enc := []Encoding{{Kind: engine.VDecimal}}
	for _, tc := range []struct {
		decimal string
		float   float64
	}{
		{"NaN", math.NaN()},
		{"Infinity", math.Inf(1)},
		{"-Infinity", math.Inf(-1)},
	} {
		a, errA := HashRow([]engine.Value{engine.Decimal(tc.decimal)}, enc)
		b, errB := HashRow([]engine.Value{engine.Float(tc.float)}, enc)
		if errA != nil || errB != nil || a != b {
			t.Fatalf("%s: hashes should match: %v, %v", tc.decimal, errA, errB)
		}
	}
	column := ColumnPair{Tolerance: 1, Encodings: [2]Encoding{enc[0], enc[0]}}
	equal, err := column.Equal(engine.Decimal("NaN"), engine.Decimal("1"))
	if equal || err != nil {
		t.Fatalf("NaN vs finite under tolerance: equal=%t, err=%v", equal, err)
	}
}

func TestArrayElementEncodingFromColumnPair(t *testing.T) {
	instant := time.Date(2026, 12, 5, 9, 0, 0, 123456000, time.UTC)
	for _, tc := range []struct {
		sourceType, targetType string
		source, target         engine.Value
	}{
		{"character(5)[]", "character(2)[]", engine.Text("ab   "), engine.Text("ab")},
		{"timestamp(6) with time zone[]", "timestamp(3) without time zone[]",
			engine.Timestamptz(instant), engine.Text("2026-12-05 09:00:00.123")},
		{"uniqueidentifier[]", "uuid[]",
			engine.Bytes([]byte{0x78, 0x56, 0x34, 0x12, 0xbc, 0x9a, 0xf0, 0xde, 0x01, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef}),
			engine.UUID("12345678-9abc-def0-0123-456789abcdef")},
	} {
		a := engine.ColumnDef{Kind: engine.VArray, TypeName: tc.sourceType}
		b := engine.ColumnDef{Kind: engine.VArray, TypeName: tc.targetType}
		pair, err := resolveColumn("mssql", "postgres", a, b)
		if err != nil {
			t.Fatal(err)
		}
		equal, err := pair.Equal(engine.Array([]engine.Value{tc.source}), engine.Array([]engine.Value{tc.target}))
		if !equal || err != nil {
			t.Fatalf("%s vs %s: equal=%t, err=%v", tc.sourceType, tc.targetType, equal, err)
		}
	}
	a := engine.ColumnDef{Kind: engine.VArray, TypeName: "integer[]"}
	b := engine.ColumnDef{Kind: engine.VArray, TypeName: "text[]"}
	if _, err := resolveColumn("postgres", "postgres", a, b); !errors.Is(err, ErrTypesNotComparable) {
		t.Fatalf("incompatible element kinds: %v", err)
	}
}

func TestMySQLAndMariaDBBareTimestampsUseWholeSeconds(t *testing.T) {
	col := engine.ColumnDef{Kind: engine.VTimestamptz}
	for _, id := range []string{"mysql", "mariadb"} {
		for _, native := range []string{"timestamp", "datetime"} {
			a, b := col, col
			a.TypeName, b.TypeName = "timestamp(6)", native
			pair, err := resolveColumn("postgres", id, a, b)
			if err != nil {
				t.Fatal(err)
			}
			equal, err := pair.Equal(engine.Text("2026-12-05 10:30:59.123456"), engine.Text("2026-12-05 10:30:59"))
			if err != nil || !equal {
				t.Fatalf("%s %s: equal=%t, err=%v", id, native, equal, err)
			}
		}
	}
}
