package sqldialect

import (
	"errors"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

// rebuildParts are the changes a SQLite table rebuild carries out at once.
type rebuildParts struct {
	alters      []AlterColumn
	added       []ColumnSpec
	foreignKeys []ForeignKeySpec
}

// rebuildSQLite alters columns and adds foreign keys the only way SQLite
// allows: the table's own CREATE TABLE text is rewritten, the rows are copied
// into it, and it replaces the old table. See ADR 0014.
func (b *ddlBuilder) rebuildSQLite(parts rebuildParts) error {
	if b.current == nil || b.current.Rebuild == nil {
		return unsupported("SQLite cannot change this table in place, and the table's definition is not available to rebuild it")
	}
	rebuild := b.current.Rebuild
	if len(rebuild.Blockers) > 0 {
		return unsupported("SQLite cannot change this table in place and the table cannot be rebuilt safely: %s", strings.Join(rebuild.Blockers, "; "))
	}
	_, items, tail, err := splitCreateTable(rebuild.CreateSQL)
	if err != nil {
		return unsupported("the table's definition cannot be rewritten: %v", err)
	}

	typeChanged := false
	var altered []string
	for _, a := range parts.alters {
		if a.Before.Identity != a.After.Identity {
			return unsupported("changing whether a column is auto-generated is not supported")
		}
		changed := !sameType(a.Before.TypeName, a.After.TypeName) || a.Before.Nullable != a.After.Nullable ||
			!sameOptional(a.Before.Default, a.After.Default) || !sameOptional(a.Before.Collation, a.After.Collation)
		if !changed {
			return errors.New("alter column " + a.After.Name + ": nothing differs")
		}
		typeChanged = typeChanged || !sameType(a.Before.TypeName, a.After.TypeName)
		at := columnItem(items, a.After.Name)
		if at < 0 {
			return fmt.Errorf("column %q not found in the table definition", a.After.Name)
		}
		if items[at], err = rewriteColumnItem(items[at], a); err != nil {
			return err
		}
		altered = append(altered, a.After.Name)
	}
	columnCount := firstTableConstraint(items)
	for _, col := range parts.added {
		def, err := b.columnDefinition(col)
		if err != nil {
			return err
		}
		items = append(items[:columnCount], append([]string{def}, items[columnCount:]...)...)
		columnCount++
	}
	var keys []string
	for _, fk := range parts.foreignKeys {
		def, err := b.foreignKey(fk)
		if err != nil {
			return err
		}
		items = append(items, def)
		keys = append(keys, foreignKeyLabel(fk))
	}

	temp := "qv_rebuild_" + b.target.Table
	columns := make([]string, len(b.current.Columns))
	for i, c := range b.current.Columns {
		columns[i] = b.q(c.Name)
	}
	list := strings.Join(columns, ", ")
	old := b.table()
	created := b.d.QualifyTable(b.target.Schema, temp)
	definition := "CREATE TABLE " + created + " (\n  " + strings.Join(items, ",\n  ") + "\n)" + tail
	b.emit(definition, "Create the rebuilt table", typeChanged)
	b.emit("INSERT INTO "+created+" ("+list+") SELECT "+list+" FROM "+old, "Copy the rows", typeChanged)
	b.emit("DROP TABLE "+old, "Drop the old table", typeChanged)
	b.emit("ALTER TABLE "+created+" RENAME TO "+b.q(b.target.Table), "Swap in the rebuilt table ("+rebuildSummary(altered, parts.added, keys)+")", typeChanged)
	for _, dependent := range rebuild.DependentSQL {
		b.emit(dependent, "Recreate an index or trigger", false)
	}
	b.warn("SQLite rebuilds the table: every row is copied into a new table, which is slow and holds a write lock on a large table.")
	if len(keys) > 0 {
		b.warn("Existing rows are not checked against the new foreign key: the rebuild runs with foreign keys not enforced, and SQLite checks them only when they are.")
	}
	return nil
}

// firstTableConstraint is where the column items of a CREATE TABLE end.
func firstTableConstraint(items []string) int {
	for i, item := range items {
		word, _, _ := strings.Cut(strings.TrimSpace(item), " ")
		switch strings.ToUpper(strings.TrimRight(word, "(")) {
		case "CONSTRAINT", "PRIMARY", "UNIQUE", "CHECK", "FOREIGN":
			return i
		}
	}
	return len(items)
}

func foreignKeyLabel(fk ForeignKeySpec) string {
	if fk.Name != "" {
		return "foreign key " + fk.Name
	}
	return "a foreign key to " + fk.RefTable
}

func rebuildSummary(altered []string, added []ColumnSpec, keys []string) string {
	var parts []string
	if len(altered) > 0 {
		parts = append(parts, "altering "+strings.Join(altered, ", "))
	}
	for _, c := range added {
		parts = append(parts, "adding column "+c.Name)
	}
	for _, k := range keys {
		parts = append(parts, "adding "+k)
	}
	return strings.Join(parts, "; ")
}

func splitCreateTable(sql string) (head string, items []string, tail string, err error) {
	open := -1
	depth := 0
	start := 0
	for _, tok := range sqlsplit.Tokenize(sqlsplit.SQLite, sql) {
		switch tok.Kind {
		case sqlsplit.TokenComment:
			return "", nil, "", errors.New("it contains a comment")
		case sqlsplit.TokenString, sqlsplit.TokenQuotedIdent:
			if !isClosedSQLiteLiteral(tok.Text(sql)) {
				return "", nil, "", errors.New("a quoted name or string is not closed")
			}
		case sqlsplit.TokenPunct:
			switch tok.Text(sql) {
			case "(":
				if depth == 0 {
					open = tok.Start
					start = tok.End
				}
				depth++
			case ")":
				depth--
				if depth == 0 {
					items = append(items, strings.TrimSpace(sql[start:tok.Start]))
					fields := strings.Fields(strings.ToUpper(sql[:open]))
					if len(fields) < 3 || fields[0] != "CREATE" || fields[1] != "TABLE" {
						return "", nil, "", errors.New("it is not a plain CREATE TABLE")
					}
					return sql[:open], items, sql[tok.End:], nil
				}
			case ",":
				if depth == 1 {
					items = append(items, strings.TrimSpace(sql[start:tok.Start]))
					start = tok.End
				}
			}
		}
	}
	return "", nil, "", errors.New("the column list is not closed")
}

func isClosedSQLiteLiteral(text string) bool {
	if len(text) < 2 {
		return false
	}
	open := text[0]
	if open == '[' {
		return text[len(text)-1] == ']'
	}
	if text[len(text)-1] != open {
		return false
	}
	n := 0
	for i := len(text) - 1; i >= 1 && text[i] == open; i-- {
		n++
	}
	return n%2 == 1
}

func tokenize(s string) ([]string, error) {
	raw := sqlsplit.Tokenize(sqlsplit.SQLite, s)
	var tokens []string
	for i := 0; i < len(raw); i++ {
		t := raw[i]
		switch t.Kind {
		case sqlsplit.TokenSpace:
			continue
		case sqlsplit.TokenString, sqlsplit.TokenQuotedIdent:
			text := t.Text(s)
			if !isClosedSQLiteLiteral(text) {
				return nil, errors.New("a quoted name or string is not closed")
			}
			tokens = append(tokens, text)
		case sqlsplit.TokenPunct:
			if t.Text(s) == "(" {
				start := t.Start
				depth := 1
				for i++; i < len(raw) && depth > 0; i++ {
					cur := raw[i]
					if (cur.Kind == sqlsplit.TokenString || cur.Kind == sqlsplit.TokenQuotedIdent) && !isClosedSQLiteLiteral(cur.Text(s)) {
						return nil, errors.New("a quoted name or string is not closed")
					}
					if cur.Kind == sqlsplit.TokenPunct {
						switch cur.Text(s) {
						case "(":
							depth++
						case ")":
							depth--
						}
					}
				}
				if depth != 0 {
					return nil, errors.New("a parenthesis is not closed")
				}
				i--
				tokens = append(tokens, s[start:raw[i].End])
				continue
			}
			fallthrough
		default:
			start := t.Start
			end := t.End
			for i+1 < len(raw) {
				next := raw[i+1]
				if next.Kind == sqlsplit.TokenSpace || next.Kind == sqlsplit.TokenString || next.Kind == sqlsplit.TokenQuotedIdent {
					break
				}
				if next.Kind == sqlsplit.TokenPunct && next.Text(s) == "(" {
					break
				}
				end = next.End
				i++
			}
			tokens = append(tokens, s[start:end])
		}
	}
	return tokens, nil
}

var tableConstraintKeywords = map[string]bool{"CONSTRAINT": true, "PRIMARY": true, "UNIQUE": true, "CHECK": true, "FOREIGN": true}

func columnItem(items []string, name string) int {
	for i, item := range items {
		tokens, err := tokenize(item)
		if err != nil || len(tokens) == 0 || tableConstraintKeywords[strings.ToUpper(tokens[0])] {
			continue
		}
		if strings.EqualFold(sqlsplit.UnquoteIdent(sqlsplit.SQLite, tokens[0]), name) {
			return i
		}
	}
	return -1
}

var columnConstraintKeywords = map[string]bool{
	"CONSTRAINT": true, "PRIMARY": true, "NOT": true, "NULL": true, "UNIQUE": true, "CHECK": true,
	"DEFAULT": true, "COLLATE": true, "REFERENCES": true, "GENERATED": true, "AS": true,
}

// rewriteColumnItem gives the column its wanted type, nullability, default
// and collation while keeping every other constraint as written.
func rewriteColumnItem(item string, a AlterColumn) (string, error) {
	tokens, err := tokenize(item)
	if err != nil {
		return "", err
	}
	rest := tokens[1:]
	typeEnd := 0
	for typeEnd < len(rest) && !columnConstraintKeywords[strings.ToUpper(rest[typeEnd])] {
		typeEnd++
	}
	collationChanged := !sameOptional(a.Before.Collation, a.After.Collation)

	var kept []string
	for i := typeEnd; i < len(rest); i++ {
		switch word := strings.ToUpper(rest[i]); word {
		case "CONSTRAINT", "GENERATED", "AS":
			return "", unsupported("column %q has a named constraint or is generated; its definition cannot be rewritten safely", a.After.Name)
		case "NOT":
			if i+1 >= len(rest) || !strings.EqualFold(rest[i+1], "NULL") {
				kept = append(kept, rest[i])
				continue
			}
			i++
			if i+1 < len(rest) && strings.EqualFold(rest[i+1], "ON") {
				return "", unsupported("column %q has a conflict clause on NOT NULL", a.After.Name)
			}
		case "NULL":
		case "DEFAULT":
			if i+1 >= len(rest) {
				return "", errors.New("DEFAULT has no value")
			}
			i++
		case "COLLATE":
			if !collationChanged {
				kept = append(kept, rest[i])
				if i+1 < len(rest) {
					i++
					kept = append(kept, rest[i])
				}
				continue
			}
			i++
		default:
			kept = append(kept, rest[i])
		}
	}

	out := tokens[0] + " " + a.After.TypeName
	if collationChanged && a.After.Collation != nil && *a.After.Collation != "" {
		if !simpleName.MatchString(*a.After.Collation) {
			return "", fmt.Errorf("invalid collation name %q", *a.After.Collation)
		}
		out += " COLLATE " + *a.After.Collation
	}
	if len(kept) > 0 {
		out += " " + strings.Join(kept, " ")
	}
	if !a.After.Nullable {
		out += " NOT NULL"
	}
	if a.After.Default != nil {
		out += " DEFAULT " + *a.After.Default
	}
	return out, nil
}
