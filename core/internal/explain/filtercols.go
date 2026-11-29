package explain

import (
	"slices"
	"strings"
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
	afterCast := false
	for i := 0; i < len(expr); {
		c := expr[i]
		switch {
		case c == '\'':
			i = skipQuoted(expr, i, '\'')
			afterCast = false
		case c == '"' || c == '`':
			end := skipQuoted(expr, i, c)
			name := strings.ReplaceAll(expr[i+1:max(end-1, i+1)], string([]byte{c, c}), string(c))
			i = end
			if !followedBy(expr, i, '(') && !followedBy(expr, i, '.') {
				add(name)
			}
			afterCast = false
		case c == ':' && i+1 < len(expr) && expr[i+1] == ':':
			afterCast = true
			i += 2
		case isIdentStart(c):
			j := i
			for j < len(expr) && isIdentPart(expr[j]) {
				j++
			}
			word := expr[i:j]
			i = j
			switch {
			case afterCast, followedBy(expr, i, '('), followedBy(expr, i, '.'), filterKeywords[strings.ToUpper(word)]:
			default:
				add(word)
			}
			afterCast = afterCast && followedBy(expr, i, '.')
		case c >= '0' && c <= '9' || c == '$':
			i++
			for i < len(expr) && (isIdentPart(expr[i]) || expr[i] == '.') {
				i++
			}
		default:
			if c != ' ' && c != '[' && c != ']' {
				afterCast = false
			}
			i++
		}
	}
	return out
}

func isIdentStart(c byte) bool {
	return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c == '_' || c >= 0x80
}

func isIdentPart(c byte) bool { return isIdentStart(c) || c >= '0' && c <= '9' || c == '$' }

func skipQuoted(s string, start int, q byte) int {
	for i := start + 1; i < len(s); i++ {
		if s[i] != q {
			continue
		}
		if i+1 < len(s) && s[i+1] == q {
			i++
			continue
		}
		return i + 1
	}
	return len(s)
}

func followedBy(s string, i int, c byte) bool {
	for i < len(s) && s[i] == ' ' {
		i++
	}
	return i < len(s) && s[i] == c
}
