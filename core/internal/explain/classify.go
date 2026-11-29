package explain

import (
	"errors"
	"strings"

	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

// StatementClass says what running a statement can change.
type StatementClass int

// Statement classes. Anything not recognised as a read or DDL counts as a
// write, so it is confirmed rather than run unasked.
const (
	ClassRead StatementClass = iota + 1
	ClassWrite
	ClassDDL
)

var (
	readStarts = wordSet("SELECT", "VALUES", "TABLE", "WITH")
	ddlStarts  = wordSet("CREATE", "ALTER", "DROP", "TRUNCATE", "RENAME", "GRANT", "REVOKE", "COMMENT",
		"VACUUM", "REINDEX", "CLUSTER", "ANALYZE", "REFRESH", "ATTACH", "DETACH")
	writeWords = wordSet("INSERT", "UPDATE", "DELETE", "MERGE", "REPLACE", "UPSERT")
)

func wordSet(words ...string) map[string]bool {
	m := make(map[string]bool, len(words))
	for _, w := range words {
		m[w] = true
	}
	return m
}

// ErrNotOneStatement means the text is empty or holds more than one statement.
var ErrNotOneStatement = errors.New("explain takes exactly one statement")

// SingleStatement returns the one statement in text without its terminator.
func SingleStatement(d sqlsplit.Dialect, text string) (string, error) {
	ranges := sqlsplit.Split(d, text)
	if len(ranges) != 1 {
		return "", ErrNotOneStatement
	}
	return ranges[0].Text(text), nil
}

// ClassifySQL classifies one statement by its first word. A WITH statement is
// a write when any data-modifying word appears in it, and a SELECT ... INTO is
// a write because it creates a table or file.
func ClassifySQL(d sqlsplit.Dialect, stmt string) StatementClass {
	var words []string
	depthZeroInto := false
	depth := 0
	for _, t := range sqlsplit.Tokenize(d, stmt) {
		switch t.Kind {
		case sqlsplit.TokenPunct:
			switch t.Text(stmt) {
			case "(":
				depth++
			case ")":
				depth--
			}
		case sqlsplit.TokenWord:
			w := strings.ToUpper(t.Text(stmt))
			words = append(words, w)
			if w == "INTO" && depth == 0 {
				depthZeroInto = true
			}
		}
	}
	if len(words) == 0 {
		return ClassWrite
	}
	first := words[0]
	switch {
	case ddlStarts[first]:
		return ClassDDL
	case readStarts[first]:
		if depthZeroInto {
			return ClassWrite
		}
		for _, w := range words {
			if writeWords[w] {
				return ClassWrite
			}
		}
		return ClassRead
	default:
		return ClassWrite
	}
}

// FirstWord returns the upper-cased first word of stmt, for messages.
func FirstWord(d sqlsplit.Dialect, stmt string) string {
	for _, t := range sqlsplit.Tokenize(d, stmt) {
		if t.Kind == sqlsplit.TokenWord {
			return strings.ToUpper(t.Text(stmt))
		}
	}
	return ""
}

var mongoCommands = wordSet("find", "aggregate", "count", "distinct", "update", "delete")

// IsMongoExplainCommand reports whether command can be explained.
func IsMongoExplainCommand(command string) bool { return mongoCommands[command] }
