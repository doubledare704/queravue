package logical

import (
	"errors"
	"testing"

	"github.com/jackc/pglogrepl"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

func TestSlotName(t *testing.T) {
	tests := []struct {
		in   string
		want string
	}{
		{"", "queravue_sync"},
		{"job-123", "queravue_job_123"},
		{"QuErAvUe_MyJob", "queravue_myjob"},
		{"queravue_already", "queravue_already"},
		{"a_very_long_job_identifier_that_exceeds_sixty_three_bytes_in_postgresql_names", "queravue_a_very_long_job_identifier_that_exceeds_sixty_three_by"},
	}
	for _, tc := range tests {
		got := SlotName(tc.in)
		if got != tc.want {
			t.Errorf("SlotName(%q) = %q, want %q", tc.in, got, tc.want)
		}
		if len(got) > maxIdentBytes {
			t.Errorf("SlotName(%q) length %d > %d", tc.in, len(got), maxIdentBytes)
		}
	}
}

func TestDecoderUpdateToastAndKey(t *testing.T) {
	dec := newDecoder()
	rel := &relationInfo{
		ID:    1,
		Table: changesource.Table{Schema: "public", Name: "items"},
		Columns: []relationColumn{
			{Name: "id", DataType: 23, Flags: 1},   // int4
			{Name: "name", DataType: 25, Flags: 0}, // text
			{Name: "big", DataType: 25, Flags: 0},  // text (TOAST)
		},
	}

	upd := &pglogrepl.UpdateMessage{
		RelationID:   1,
		OldTupleType: 'K',
		OldTuple: &pglogrepl.TupleData{
			Columns: []*pglogrepl.TupleDataColumn{
				{DataType: pglogrepl.TupleDataTypeText, Data: []byte("41")},
				{DataType: pglogrepl.TupleDataTypeNull},
				{DataType: pglogrepl.TupleDataTypeNull},
			},
		},
		NewTuple: &pglogrepl.TupleData{
			Columns: []*pglogrepl.TupleDataColumn{
				{DataType: pglogrepl.TupleDataTypeText, Data: []byte("42")},
				{DataType: pglogrepl.TupleDataTypeText, Data: []byte("updated")},
				{DataType: pglogrepl.TupleDataTypeToast},
			},
		},
	}

	ch, err := dec.decodeUpdate(rel, upd, nil)
	if err != nil {
		t.Fatalf("decodeUpdate: %v", err)
	}
	if ch.Op != changesource.OpUpdate {
		t.Fatalf("op = %v, want OpUpdate", ch.Op)
	}
	if ch.Key["id"] != int32(41) {
		t.Fatalf("old key id = %#v, want int32(41)", ch.Key["id"])
	}
	if ch.Row["id"] != int32(42) || ch.Row["name"] != "updated" {
		t.Fatalf("unexpected row: %#v", ch.Row)
	}
	if _, exists := ch.Row["big"]; exists {
		t.Fatalf("unchanged TOAST column should be absent from Row")
	}
	if len(ch.UnchangedColumns) != 1 || ch.UnchangedColumns[0] != "big" {
		t.Fatalf("unchanged = %v, want [big]", ch.UnchangedColumns)
	}
}

func TestValidateRelationSchemaDrift(t *testing.T) {
	prev := &relationInfo{
		Table: changesource.Table{Schema: "public", Name: "t"},
		Columns: []relationColumn{
			{Name: "id", DataType: 23},
			{Name: "v", DataType: 25},
		},
	}
	if err := validateRelation(prev, prev, []string{"id", "v"}); err != nil {
		t.Fatalf("matching relation returned error: %v", err)
	}

	added := &relationInfo{
		Table: changesource.Table{Schema: "public", Name: "t"},
		Columns: []relationColumn{
			{Name: "id", DataType: 23},
			{Name: "v", DataType: 25},
			{Name: "extra", DataType: 23},
		},
	}
	if err := validateRelation(added, prev, []string{"id", "v"}); !errors.Is(err, changesource.ErrSchemaDrift) {
		t.Fatalf("expected ErrSchemaDrift on added column, got %v", err)
	}

	typeChanged := &relationInfo{
		Table: changesource.Table{Schema: "public", Name: "t"},
		Columns: []relationColumn{
			{Name: "id", DataType: 20}, // int8 instead of int4
			{Name: "v", DataType: 25},
		},
	}
	if err := validateRelation(typeChanged, prev, []string{"id", "v"}); !errors.Is(err, changesource.ErrSchemaDrift) {
		t.Fatalf("expected ErrSchemaDrift on type change, got %v", err)
	}
}

func TestManagedServiceFixes(t *testing.T) {
	if got := walLevelFix(providerRDS); got == "" || got == walLevelFix(providerSelfHosted) {
		t.Fatalf("expected RDS-specific wal_level fix, got %q", got)
	}
	if got := walLevelFix(providerCloudSQL); got == "" || got == walLevelFix(providerSelfHosted) {
		t.Fatalf("expected CloudSQL-specific wal_level fix, got %q", got)
	}
	if got := poolerFixMessage(providerSupabase); got == "" || got == poolerFixMessage(providerSelfHosted) {
		t.Fatalf("expected Supabase-specific pooler fix, got %q", got)
	}
	if !isPoolerError(errors.New("ERROR: unsupported startup parameter: replication")) {
		t.Fatalf("expected pooler error detection")
	}
}

func TestExtractKeyMissingColumnReturnsError(t *testing.T) {
	dec := newDecoder()
	rel := &relationInfo{
		ID:    1,
		Table: changesource.Table{Schema: "public", Name: "items"},
		Columns: []relationColumn{
			{Name: "id", DataType: 23, Flags: 1},
			{Name: "email", DataType: 25, Flags: 0},
		},
	}
	del := &pglogrepl.DeleteMessage{
		RelationID:   1,
		OldTupleType: 'K',
		OldTuple: &pglogrepl.TupleData{
			Columns: []*pglogrepl.TupleDataColumn{
				{DataType: pglogrepl.TupleDataTypeText, Data: []byte("1")},
				{DataType: pglogrepl.TupleDataTypeNull},
			},
		},
	}
	// When configured key_columns includes a column not in OldTuple (or missing from row):
	if _, err := extractKey(rel, map[string]any{"id": int32(1)}, []string{"email"}); err == nil {
		t.Fatalf("expected error when configured key column is missing from tuple")
	}
	// When no key columns are present at all:
	if _, err := dec.decodeDelete(&relationInfo{
		ID:      1,
		Table:   changesource.Table{Schema: "public", Name: "items"},
		Columns: []relationColumn{{Name: "a", DataType: 23, Flags: 0}},
	}, del, nil); err == nil {
		t.Fatalf("expected error when tuple has no replica identity key columns")
	}
}
