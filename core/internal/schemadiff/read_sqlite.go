package schemadiff

import (
	"strings"

	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

const sqliteUserTables = `m.type = 'table' AND m.name NOT LIKE 'sqlite\_%' ESCAPE '\'`

var sqliteQueries = queries{
	columns: `SELECT m.name, p.name, p.cid, p.type, NOT p."notnull", p.dflt_value, 0, NULL, p.pk
FROM sqlite_master m JOIN pragma_table_xinfo(m.name) p
WHERE ` + sqliteUserTables + ` AND p.hidden = 0
ORDER BY m.name, p.cid`,
	indexes: `SELECT m.name, il.name, il."unique", 'btree', NULL, ii.seqno + 1, COALESCE(ii.name, '(expression)')
FROM sqlite_master m JOIN pragma_index_list(m.name) il JOIN pragma_index_xinfo(il.name) ii
WHERE ` + sqliteUserTables + ` AND il.origin = 'c' AND ii."key" = 1
ORDER BY m.name, il.name, ii.seqno`,
	uniques: `SELECT m.name, il.name, ii.seqno + 1, ii.name
FROM sqlite_master m JOIN pragma_index_list(m.name) il JOIN pragma_index_xinfo(il.name) ii
WHERE ` + sqliteUserTables + ` AND il.origin = 'u' AND ii."key" = 1
ORDER BY m.name, il.name, ii.seqno`,
	foreignKeys: `SELECT m.name, 'fk_' || m.name || '_' || f.id, f.seq + 1, f."from", '', f."table", f."to", f.on_delete, f.on_update
FROM sqlite_master m JOIN pragma_foreign_key_list(m.name) f
WHERE ` + sqliteUserTables + `
ORDER BY m.name, f.id, f.seq`,
	views: `SELECT name, sql FROM sqlite_master WHERE type = 'view'`,
	unsupported: `SELECT 'trigger', COUNT(*) FROM sqlite_master WHERE type = 'trigger'
UNION ALL SELECT 'generated_column', COUNT(*) FROM sqlite_master m JOIN pragma_table_xinfo(m.name) p
  WHERE ` + sqliteUserTables + ` AND p.hidden IN (2, 3)
UNION ALL SELECT 'check_constraint', COUNT(*) FROM sqlite_master m
  WHERE ` + sqliteUserTables + ` AND (lower(m.sql) LIKE '%check(%' OR lower(m.sql) LIKE '%check (%')`,
}

// finishSQLite adds what pragmas cannot give: foreign keys that name no
// columns point at the primary key, and view dependencies are guessed from
// the words in the view text.
func finishSQLite(b *builder) {
	byName := make(map[string]*Table, len(b.snap.Tables))
	for i := range b.snap.Tables {
		byName[strings.ToLower(b.snap.Tables[i].Name)] = &b.snap.Tables[i]
	}
	for i := range b.snap.Tables {
		for j := range b.snap.Tables[i].ForeignKeys {
			fk := &b.snap.Tables[i].ForeignKeys[j]
			if fk.ReferencedColumns[0] != "" {
				continue
			}
			if ref := byName[strings.ToLower(fk.ReferencedTable)]; ref != nil {
				fk.ReferencedColumns = ref.primaryKey()
			}
		}
	}
	for view, text := range b.viewSource {
		b.snap.ViewDeps = append(b.snap.ViewDeps, sqliteViewDependencies(view, text, b.snap.Tables)...)
	}
}

func sqliteViewDependencies(view, text string, tables []Table) []ViewDependency {
	words := map[string]bool{}
	star := false
	for _, tok := range sqlsplit.Tokenize(sqlsplit.SQLite, text) {
		switch tok.Kind {
		case sqlsplit.TokenWord, sqlsplit.TokenQuotedIdent:
			words[strings.ToLower(sqlsplit.UnquoteIdent(sqlsplit.SQLite, tok.Text(text)))] = true
		case sqlsplit.TokenPunct:
			star = star || tok.Text(text) == "*"
		}
	}
	var out []ViewDependency
	for _, t := range tables {
		if !words[strings.ToLower(t.Name)] {
			continue
		}
		out = append(out, ViewDependency{View: view, Table: t.Name, BestEffort: true})
		for _, c := range t.Columns {
			if star || words[strings.ToLower(c.Name)] {
				out = append(out, ViewDependency{View: view, Table: t.Name, Column: c.Name, BestEffort: true})
			}
		}
	}
	return out
}
