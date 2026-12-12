// Package tilerun runs one dashboard tile query: read-only, bounded and
// cancellable (ADR 0038).
package tilerun

import (
	"strings"

	"github.com/doubledare704/queravue/core/internal/explain"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

// Built-ins with effects outside the data, which a read-only transaction does
// not stop (ADR 0038 §3). Checked on every dialect: they are only refused when
// called.
var (
	deniedFunctions = map[string]bool{
		"pg_terminate_backend": true, "pg_cancel_backend": true, "pg_reload_conf": true,
		"pg_rotate_logfile": true, "pg_switch_wal": true, "lo_import": true, "lo_export": true,
		"pg_logical_emit_message": true, "set_config": true,
		"get_lock": true, "release_lock": true, "release_all_locks": true, "sleep": true, "benchmark": true,
	}
	deniedFunctionPrefixes = []string{"pg_advisory_", "pg_try_advisory_", "dblink"}
	rowLockWords           = map[string]bool{"UPDATE": true, "SHARE": true, "NO": true, "KEY": true}
)

// Guard returns the single read statement in text, without its terminator,
// or why text cannot back a tile.
func Guard(d sqlsplit.Dialect, text string) (stmt, refusal string) {
	stmt, err := explain.SingleStatement(d, text)
	if err != nil {
		return "", "a tile runs exactly one statement"
	}
	if explain.ClassifySQL(d, stmt) != explain.ClassRead {
		return "", "a tile runs only a read statement (SELECT, WITH, VALUES or TABLE); " + describe(explain.FirstWord(d, stmt)) + " can change data"
	}
	if refusal := refusedConstruct(d, text); refusal != "" {
		return "", refusal
	}
	return stmt, ""
}

func describe(word string) string {
	if word == "" {
		return "this statement"
	}
	return word
}

func refusedConstruct(d sqlsplit.Dialect, text string) string {
	var prevWord, callee string
	for _, t := range sqlsplit.Tokenize(d, text) {
		tok := t.Text(text)
		switch t.Kind {
		case sqlsplit.TokenSpace:
			continue
		case sqlsplit.TokenComment:
			if d == sqlsplit.MySQL && (strings.HasPrefix(tok, "/*!") || strings.HasPrefix(tok, "/*M!")) {
				return "MySQL executable comments (/*! ... */) are not allowed in a tile"
			}
			continue
		case sqlsplit.TokenPunct:
			if tok == "(" && callee != "" && deniedFunction(callee) {
				return callee + "() has effects outside the data and is not allowed in a tile"
			}
		case sqlsplit.TokenWord:
			word := strings.ToUpper(tok)
			if (prevWord == "FOR" && rowLockWords[word]) || (prevWord == "LOCK" && word == "IN") {
				return "row locks (FOR UPDATE, FOR SHARE, LOCK IN SHARE MODE) are not allowed in a tile"
			}
			prevWord, callee = word, strings.ToLower(tok)
			continue
		case sqlsplit.TokenQuotedIdent:
			prevWord, callee = "", strings.ToLower(sqlsplit.UnquoteIdent(d, tok))
			continue
		}
		prevWord, callee = "", ""
	}
	return ""
}

func deniedFunction(name string) bool {
	if deniedFunctions[name] {
		return true
	}
	for _, p := range deniedFunctionPrefixes {
		if strings.HasPrefix(name, p) {
			return true
		}
	}
	return false
}
