package schemadiff

import (
	"strings"
	"testing"
	"unicode/utf8"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func FuzzMatchKey(f *testing.F) {
	for _, s := range []string{"users", "Users", "ÄÖÜ", "İstanbul", "ǅ", "", "a\x00b", "ß", "ΣΑΣ", "\xff"} {
		f.Add(s)
	}
	f.Fuzz(func(t *testing.T, name string) {
		if !utf8.ValidString(name) {
			t.Skip()
		}
		for _, fam := range []Family{Postgres, MySQL, MSSQL, SQLite} {
			key := fam.matchKey(name)
			if again := fam.matchKey(key); again != key {
				t.Fatalf("%s: key of key differs: %q -> %q -> %q", fam, name, key, again)
			}
			if fam == Postgres && key != name {
				t.Fatalf("postgres matches exactly: %q -> %q", name, key)
			}
			if fam.matchKey(strings.ToUpper(name)) != fam.matchKey(strings.ToUpper(key)) && fam.foldsCase() {
				t.Fatalf("%s: case variants of %q differ", fam, name)
			}
		}
	})
}

func FuzzDiffIgnoresCaseOfFoldedNames(f *testing.F) {
	f.Add("users", "email")
	f.Add("Ünï", "Ça")
	f.Fuzz(func(t *testing.T, table, column string) {
		if !utf8.ValidString(table) || !utf8.ValidString(column) || table == "" || column == "" {
			t.Skip()
		}
		mk := func(tbl, col string) *Snapshot {
			return snapshot(MySQL, Table{Name: tbl, Columns: []engine.ColumnDef{{Name: col, TypeName: "int"}}})
		}
		a, b := mk(table, column), mk(strings.ToLower(table), strings.ToLower(column))
		if got := Diff(a, b).Changes; len(got) != 0 {
			t.Fatalf("%q.%q vs lower-cased: %v", table, column, got)
		}
	})
}
