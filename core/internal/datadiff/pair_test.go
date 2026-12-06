package datadiff

import (
	"errors"
	"slices"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestPairRequiresExplicitIgnoresOnEachSide(t *testing.T) {
	source := Table{Columns: []engine.ColumnDef{
		keyColumn("id", engine.VInt, 1), {Name: "old_name", Kind: engine.VText}, {Name: "source_extra", Kind: engine.VText},
	}}
	target := Table{Columns: []engine.ColumnDef{
		keyColumn("target_id", engine.VInt, 1), {Name: "new_name", Kind: engine.VText}, {Name: "target_extra", Kind: engine.VText},
	}}
	spec := &pb.TablePair{ColumnMap: map[string]string{"id": "target_id", "old_name": "new_name"}}
	if _, err := ResolvePair(spec, "postgres", "sqlite", source, target); !errors.Is(err, ErrUnmappedColumns) {
		t.Fatalf("missing source ignore: %v", err)
	}
	spec.IgnoredColumns = []string{"source_extra"}
	if _, err := ResolvePair(spec, "postgres", "sqlite", source, target); !errors.Is(err, ErrUnmappedColumns) {
		t.Fatalf("missing target ignore: %v", err)
	}
	spec.IgnoredTargetColumns = []string{"target_extra"}
	pair, err := ResolvePair(spec, "postgres", "sqlite", source, target)
	if err != nil {
		t.Fatal(err)
	}
	if pair.Coverage() != "equal on 2 of 4 columns" || len(pair.Key) != 1 || pair.Key[0].Target != "target_id" ||
		!slices.Equal(pair.IgnoredSource, spec.IgnoredColumns) || !slices.Equal(pair.IgnoredTarget, spec.IgnoredTargetColumns) {
		t.Fatalf("unexpected mapping: %+v", pair)
	}
	spec.ColumnMap["old_name"] = "target_id"
	if _, err := ResolvePair(spec, "postgres", "sqlite", source, target); !errors.Is(err, ErrInvalid) {
		t.Fatalf("many-to-one mapping: %v", err)
	}
}

func TestResolveKey(t *testing.T) {
	tests := []struct {
		name      string
		columns   []engine.ColumnDef
		indexes   []engine.IndexInfo
		requested []string
		targetID  string
		want      []string
		err       error
	}{
		{name: "composite primary order", columns: []engine.ColumnDef{keyColumn("a", engine.VInt, 2), keyColumn("b", engine.VInt, 1)},
			targetID: "sqlite", want: []string{"b", "a"}},
		{name: "chosen unique", columns: []engine.ColumnDef{{Name: "a", Kind: engine.VInt}}, indexes: []engine.IndexInfo{uniqueIndex("a", "")},
			targetID: "sqlite", requested: []string{"a"}, want: []string{"a"}},
		{name: "no implicit unique selection", columns: []engine.ColumnDef{{Name: "a", Kind: engine.VInt}}, indexes: []engine.IndexInfo{uniqueIndex("a", "")},
			targetID: "sqlite", err: ErrKeyMissing},
		{name: "nullable unique", columns: []engine.ColumnDef{{Name: "a", Kind: engine.VInt, Nullable: true}}, indexes: []engine.IndexInfo{uniqueIndex("a", "")},
			targetID: "sqlite", requested: []string{"a"}, err: ErrKeyMissing},
		{name: "partial unique", columns: []engine.ColumnDef{{Name: "a", Kind: engine.VInt}}, indexes: []engine.IndexInfo{uniqueIndex("a", "a > 0")},
			targetID: "sqlite", requested: []string{"a"}, err: ErrKeyMissing},
		{name: "cross-engine text", columns: []engine.ColumnDef{keyColumn("a", engine.VText, 1)}, targetID: "mysql", err: ErrTypesNotComparable},
		{name: "cross-engine composite text", columns: []engine.ColumnDef{keyColumn("a", engine.VInt, 1), keyColumn("b", engine.VText, 2)}, targetID: "mssql", err: ErrTypesNotComparable},
		{name: "same-engine composite text", columns: []engine.ColumnDef{keyColumn("a", engine.VInt, 1), keyColumn("b", engine.VText, 2)}, targetID: "postgres", want: []string{"a", "b"}},
		{name: "cross-engine binary and UUID", columns: []engine.ColumnDef{keyColumn("a", engine.VBytes, 1), keyColumn("b", engine.VUUID, 2)}, targetID: "mssql", want: []string{"a", "b"}},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			table := Table{Columns: tc.columns, Indexes: tc.indexes}
			pair, err := ResolvePair(&pb.TablePair{KeyColumns: tc.requested}, "postgres", tc.targetID, table, table)
			if !errors.Is(err, tc.err) {
				t.Fatalf("got %v, want %v", err, tc.err)
			}
			var got []string
			for _, col := range pair.Key {
				got = append(got, col.Source)
			}
			if !slices.Equal(got, tc.want) {
				t.Fatalf("got key %v, want %v", got, tc.want)
			}
		})
	}
}

func TestPairRejectsIncompatibleKindsBeforeEncoding(t *testing.T) {
	key := keyColumn("id", engine.VInt, 1)
	source := Table{Columns: []engine.ColumnDef{key, {Name: "value", Kind: engine.VFloat}}}
	target := Table{Columns: []engine.ColumnDef{key, {Name: "value", Kind: engine.VDecimal}}}
	if _, err := ResolvePair(nil, "postgres", "mysql", source, target); !errors.Is(err, ErrTypesNotComparable) {
		t.Fatalf("expected TYPES_NOT_COMPARABLE: %v", err)
	}
	target.Columns[1].Kind = engine.VFloat
	pair, err := ResolvePair(nil, "postgres", "mysql", source, target)
	if err != nil || !slices.Equal(pair.Warnings, []string{WarningNaNUnsupported}) {
		t.Fatalf("NaN warning: %v, %v", pair.Warnings, err)
	}
}

func keyColumn(name string, kind engine.ValueKind, order int) engine.ColumnDef {
	return engine.ColumnDef{Name: name, Kind: kind, IsPrimaryKey: true, PrimaryKeyOrder: order}
}

func uniqueIndex(column, predicate string) engine.IndexInfo {
	return engine.IndexInfo{Spec: engine.IndexSpec{Unique: true, Keys: []engine.IndexKey{{Name: column}}, PartialPredicate: predicate}}
}

func TestMatchedColumnIgnoresCannotSilentlyDropCounterpart(t *testing.T) {
	table := Table{Columns: []engine.ColumnDef{keyColumn("id", engine.VInt, 1), {Name: "extra", Kind: engine.VText}}}
	spec := &pb.TablePair{IgnoredColumns: []string{"extra"}}
	if _, err := ResolvePair(spec, "postgres", "postgres", table, table); !errors.Is(err, ErrUnmappedColumns) {
		t.Fatalf("one-sided ignore: %v", err)
	}
	spec.IgnoredTargetColumns = []string{"extra"}
	pair, err := ResolvePair(spec, "postgres", "postgres", table, table)
	if err != nil || pair.Coverage() != "equal on 1 of 2 columns" {
		t.Fatalf("paired ignores: %+v, %v", pair, err)
	}
	spec.ColumnMap = map[string]string{"extra": "extra"}
	if _, err := ResolvePair(spec, "postgres", "postgres", table, table); !errors.Is(err, ErrInvalid) {
		t.Fatalf("explicit map of ignored columns: %v", err)
	}
}
