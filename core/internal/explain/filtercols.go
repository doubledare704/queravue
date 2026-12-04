package explain

import (
	"slices"
	"strings"

	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var filterKeywords = wordSet("AND", "OR", "NOT", "IS", "NULL", "TRUE", "FALSE", "UNKNOWN", "IN", "LIKE", "ILIKE",
	"SIMILAR", "TO", "BETWEEN", "SYMMETRIC", "ANY", "ALL", "SOME", "ARRAY", "CASE", "WHEN", "THEN", "ELSE", "END",
	"DISTINCT", "FROM", "EXISTS", "ESCAPE", "AS", "INTERVAL", "TIMESTAMP", "DATE", "TIME", "ZONE", "WITH", "WITHOUT",
	"VARYING", "PRECISION", "ASC", "DESC", "ISNULL", "NOTNULL", "CURRENT_DATE", "CURRENT_TIME", "CURRENT_TIMESTAMP",
	"COLLATE", "AT", "ROW", "REGEXP", "RLIKE", "DIV", "MOD")

// FilterColumns lists the column names a filter expression mentions, in order
// of first use and without qualifiers. It skips literals, casts, function
// names and keywords. It is a lexical guess for hints, not a SQL parser.
func FilterColumns(expr string) []string {
	var out []string
	add := func(name string) {
		if name != "" && !slices.Contains(out, name) {
			out = append(out, name)
		}
	}
	// MongoSQL lexes both "..." and `...` as quoted identifiers while keeping [...] as punctuation for array casts.
	toks := sqlsplit.Tokenize(sqlsplit.MongoSQL, expr)
	afterCast := false
	for i := 0; i < len(toks); i++ {
		t := toks[i]
		switch t.Kind {
		case sqlsplit.TokenSpace, sqlsplit.TokenComment:
		case sqlsplit.TokenString:
			afterCast = false
		case sqlsplit.TokenNumber:
		case sqlsplit.TokenQuotedIdent:
			next := nextPunct(toks, i, expr)
			if next != "(" && next != "." {
				add(sqlsplit.UnquoteIdent(sqlsplit.MongoSQL, t.Text(expr)))
			}
			afterCast = false
		case sqlsplit.TokenWord:
			word := t.Text(expr)
			next := nextPunct(toks, i, expr)
			if !afterCast && next != "(" && next != "." && !filterKeywords[strings.ToUpper(word)] {
				add(word)
			}
			afterCast = afterCast && next == "."
		case sqlsplit.TokenPunct:
			txt := t.Text(expr)
			switch {
			case txt == ":" && i+1 < len(toks) && toks[i+1].Kind == sqlsplit.TokenPunct && toks[i+1].Start == t.End && toks[i+1].Text(expr) == ":":
				afterCast = true
				i++
			case txt == "$":
				if i+1 < len(toks) && toks[i+1].Start == t.End && (toks[i+1].Kind == sqlsplit.TokenNumber || toks[i+1].Kind == sqlsplit.TokenWord) {
					i++
				}
			case txt != "[" && txt != "]":
				afterCast = false
			}
		}
	}
	return out
}

func nextPunct(toks []sqlsplit.Token, i int, expr string) string {
	for j := i + 1; j < len(toks); j++ {
		if toks[j].Kind == sqlsplit.TokenSpace {
			continue
		}
		if toks[j].Kind == sqlsplit.TokenPunct {
			return toks[j].Text(expr)
		}
		return ""
	}
	return ""
}
