package syncpg

import (
	"slices"
	"testing"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

func TestResolveTableValidAndErrors(t *testing.T) {
	tbl := changesource.Table{Schema: "public", Name: "users"}
	src := []ColumnMeta{
		{Name: "id", TypeName: "integer", NotNull: true, IsPK: true},
		{Name: "email", TypeName: "text", NotNull: true},
		{Name: "ignored_src", TypeName: "text"},
	}
	dst := []ColumnMeta{
		{Name: "id", TypeName: "bigint", NotNull: true, Identity: "a", IsPK: true},
		{Name: "mail", TypeName: "character varying(255)", NotNull: true},
		{Name: "gen_col", TypeName: "text", Generated: true},
	}

	rt, err := resolveTable(tbl, tbl, src, dst, TablePair{
		Source:         tbl,
		Target:         tbl,
		ColumnMap:      map[string]string{"email": "mail"},
		IgnoredColumns: []string{"ignored_src"},
	})
	if err != nil {
		t.Fatalf("resolveTable: %v", err)
	}
	if !rt.HasAlwaysIdentity {
		t.Fatalf("expected HasAlwaysIdentity=true")
	}
	if len(rt.SourceKeyColumns) != 1 || rt.SourceKeyColumns[0] != "id" {
		t.Fatalf("SourceKeyColumns = %v, want [id]", rt.SourceKeyColumns)
	}
	if rt.SourceToTarget["email"] != "mail" {
		t.Fatalf("email mapping = %q, want mail", rt.SourceToTarget["email"])
	}

	// Unmapped source column refusal.
	_, err = resolveTable(tbl, tbl, src, dst, TablePair{
		Source:    tbl,
		Target:    tbl,
		ColumnMap: map[string]string{"email": "mail"},
	})
	if pf, ok := AsPreflightFailure(err); !ok || pf.Kind != ErrKindUnmappedColumns {
		t.Fatalf("expected ErrKindUnmappedColumns, got %v", err)
	}

	// Target-only NOT NULL without default refusal.
	dstNotNull := append(slices.Clone(dst), ColumnMeta{Name: "required_col", TypeName: "text", NotNull: true})
	_, err = resolveTable(tbl, tbl, src, dstNotNull, TablePair{
		Source:         tbl,
		Target:         tbl,
		ColumnMap:      map[string]string{"email": "mail"},
		IgnoredColumns: []string{"ignored_src"},
	})
	if pf, ok := AsPreflightFailure(err); !ok || pf.Kind != ErrKindUnmappedColumns {
		t.Fatalf("expected ErrKindUnmappedColumns for target NOT NULL, got %v", err)
	}

	// Incompatible types refusal.
	dstBadType := []ColumnMeta{
		{Name: "id", TypeName: "integer", NotNull: true, IsPK: true},
		{Name: "mail", TypeName: "boolean", NotNull: true},
	}
	_, err = resolveTable(tbl, tbl, src, dstBadType, TablePair{
		Source:         tbl,
		Target:         tbl,
		ColumnMap:      map[string]string{"email": "mail"},
		IgnoredColumns: []string{"ignored_src"},
	})
	if pf, ok := AsPreflightFailure(err); !ok || pf.Kind != ErrKindTypesNotComparable {
		t.Fatalf("expected ErrKindTypesNotComparable, got %v", err)
	}

	// Missing key refusal.
	srcNoPK := []ColumnMeta{
		{Name: "id", TypeName: "integer", NotNull: true},
		{Name: "email", TypeName: "text", NotNull: true},
	}
	_, err = resolveTable(tbl, tbl, srcNoPK, dst, TablePair{
		Source:         tbl,
		Target:         tbl,
		ColumnMap:      map[string]string{"email": "mail"},
		IgnoredColumns: []string{"ignored_src"},
	})
	if pf, ok := AsPreflightFailure(err); !ok || pf.Kind != ErrKindKeyMissing {
		t.Fatalf("expected ErrKindKeyMissing, got %v", err)
	}
}

func TestValidateKeyReplicaIdentity(t *testing.T) {
	tbl := changesource.Table{Schema: "public", Name: "users"}
	if err := validateKeyReplicaIdentity(tbl, []string{"email"}, "d", map[string]bool{"id": true}); err == nil {
		t.Fatalf("expected ErrKindKeyMissing when custom key is not in replica identity")
	}
	if err := validateKeyReplicaIdentity(tbl, []string{"email"}, "f", map[string]bool{"id": true, "email": true}); err != nil {
		t.Fatalf("unexpected error when replica identity is FULL: %v", err)
	}
	if err := validateKeyReplicaIdentity(tbl, []string{"email"}, "i", map[string]bool{"email": true}); err != nil {
		t.Fatalf("unexpected error when replica identity index covers key: %v", err)
	}
}
