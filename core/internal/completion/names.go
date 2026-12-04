package completion

import (
	"strings"

	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func isQuotedIdent(text string) bool {
	return text != "" && (text[0] == '"' || text[0] == '`' || text[0] == '[')
}

func isSimpleIdent(name string) bool {
	if name == "" {
		return false
	}
	for i := 0; i < len(name); i++ {
		c := name[i]
		switch {
		case c == '_', c >= 'a' && c <= 'z', c >= 'A' && c <= 'Z':
		case c >= '0' && c <= '9' && i > 0:
		default:
			return false
		}
	}
	return true
}

func needsQuoting(d sqlsplit.Dialect, name string) bool {
	if !isSimpleIdent(name) {
		return true
	}
	if d == sqlsplit.Oracle && name != strings.ToUpper(name) {
		return true
	}
	if d == sqlsplit.Postgres && name != strings.ToLower(name) {
		return true
	}
	return reservedWords(d)[strings.ToUpper(name)]
}

func identForInsert(d sqlsplit.Dialect, name string) string {
	if needsQuoting(d, name) {
		return sqldialect.For(d).QuoteIdent(name)
	}
	return name
}
