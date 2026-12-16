// Package readonly holds the checks and execution policy that keep a query
// from changing data (ADR 0038).
package readonly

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

	// T-SQL needs no terminator between statements, so any of these at the top
	// level starts a second statement in the same batch.
	tsqlStatementWords = wordSet("INSERT UPDATE DELETE MERGE EXEC EXECUTE CREATE ALTER DROP TRUNCATE DECLARE SET " +
		"GRANT REVOKE DENY BACKUP RESTORE DBCC WAITFOR KILL SHUTDOWN USE BEGIN COMMIT ROLLBACK SAVE PRINT RAISERROR " +
		"THROW IF WHILE GOTO RETURN BULK OPEN CLOSE DEALLOCATE RECONFIGURE CHECKPOINT READTEXT WRITETEXT UPDATETEXT " +
		"SETUSER REVERT ENABLE DISABLE SEND RECEIVE")
	setOperators = wordSet("UNION ALL EXCEPT INTERSECT")
)

func wordSet(words string) map[string]bool {
	set := map[string]bool{}
	for _, w := range strings.Fields(words) {
		set[w] = true
	}
	return set
}

// Guard returns the single read statement in text, without its terminator,
// or why it is refused.
func Guard(d sqlsplit.Dialect, text string) (stmt, refusal string) {
	stmt, err := explain.SingleStatement(d, text)
	if err != nil {
		return "", "exactly one statement is allowed"
	}
	if explain.ClassifySQL(d, stmt) != explain.ClassRead {
		return "", "only a read statement (SELECT, WITH, VALUES or TABLE) is allowed; " + describe(explain.FirstWord(d, stmt)) + " can change data"
	}
	if refusal := refusedConstruct(d, text); refusal != "" {
		return "", refusal
	}
	if d == sqlsplit.MSSQL && startsSecondTSQLStatement(stmt) {
		return "", "exactly one statement is allowed"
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
				return "MySQL executable comments (/*! ... */) are not allowed"
			}
			continue
		case sqlsplit.TokenPunct:
			if tok == "(" && callee != "" && deniedFunction(callee) {
				return callee + "() has effects outside the data and is not allowed"
			}
		case sqlsplit.TokenWord:
			word := strings.ToUpper(tok)
			if (prevWord == "FOR" && rowLockWords[word]) || (prevWord == "LOCK" && word == "IN") {
				return "row locks (FOR UPDATE, FOR SHARE, LOCK IN SHARE MODE) are not allowed"
			}
			// No read uses INTO at any depth; ClassifySQL only sees it outside parentheses.
			if word == "INTO" {
				return "SELECT ... INTO writes a table or file and is not allowed"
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

// startsSecondTSQLStatement reports a statement word, or a SELECT not joined
// by a set operator, outside parentheses after the first SELECT.
func startsSecondTSQLStatement(stmt string) bool {
	depth, selects := 0, 0
	prev := ""
	for _, t := range sqlsplit.Tokenize(sqlsplit.MSSQL, stmt) {
		tok := t.Text(stmt)
		switch t.Kind {
		case sqlsplit.TokenSpace, sqlsplit.TokenComment:
			continue
		case sqlsplit.TokenPunct:
			switch tok {
			case "(":
				depth++
			case ")":
				depth--
			}
		case sqlsplit.TokenWord:
			word := strings.ToUpper(tok)
			if depth == 0 {
				switch {
				case word == "SELECT":
					if selects++; selects > 1 && !setOperators[prev] {
						return true
					}
				case tsqlStatementWords[word]:
					return true
				}
			}
			prev = word
			continue
		}
		prev = ""
	}
	return false
}

// HasSecondTSQLStatement reports whether a single T-SQL batch holds a second
// statement without a semicolon terminator.
func HasSecondTSQLStatement(stmt string) bool {
	var toks []string
	depth := 0
	for _, t := range sqlsplit.Tokenize(sqlsplit.MSSQL, stmt) {
		switch t.Kind {
		case sqlsplit.TokenSpace, sqlsplit.TokenComment:
			continue
		case sqlsplit.TokenPunct:
			switch t.Text(stmt) {
			case "(":
				depth++
				continue
			case ")":
				depth--
				if depth == 0 {
					toks = append(toks, "")
				}
				continue
			}
		case sqlsplit.TokenWord:
			if depth == 0 {
				toks = append(toks, strings.ToUpper(t.Text(stmt)))
			}
			continue
		}
		if depth == 0 {
			toks = append(toks, "")
		}
	}

	var first, effective, cteMain string
	selects := 0
	seenOnOrTarget, seenUpdateSet := false, false
	for i, word := range toks {
		if word == "" {
			continue
		}
		if first == "" {
			first, effective = word, word
			if word == "SELECT" {
				selects = 1
			}
			continue
		}
		prev := toks[i-1]
		next := ""
		if i+1 < len(toks) {
			next = toks[i+1]
		}
		if first == "WITH" && cteMain == "" && isCTEMainWord(word) {
			cteMain, effective = word, word
			if word == "SELECT" {
				selects = 1
			}
			continue
		}
		if (effective == "GRANT" || effective == "REVOKE" || effective == "DENY") && !seenOnOrTarget {
			if word == "ON" || word == "TO" || word == "FROM" {
				seenOnOrTarget = true
			}
			continue
		}
		switch {
		case word == "SELECT":
			allowed := (selects > 0 && setOperators[prev]) ||
				(selects == 0 && (effective == "INSERT" || ((effective == "CREATE" || effective == "ALTER") && prev == "AS")))
			if !allowed {
				return true
			}
			selects++
		case tsqlStatementWords[word]:
			if !allowedTSQLClauseWord(effective, word, prev, next, &seenUpdateSet) {
				return true
			}
		}
	}
	return false
}

func isCTEMainWord(word string) bool {
	return word == "SELECT" || word == "INSERT" || word == "UPDATE" || word == "DELETE" || word == "MERGE"
}

func allowedTSQLClauseWord(effective, word, prev, next string, seenUpdateSet *bool) bool {
	switch word {
	case "SET":
		if effective == "UPDATE" && !*seenUpdateSet {
			*seenUpdateSet = true
			return true
		}
		if effective == "MERGE" && prev == "UPDATE" {
			return true
		}
		return prev == "DELETE" || prev == "UPDATE"
	case "UPDATE", "INSERT", "DELETE":
		if effective == "MERGE" && prev == "THEN" {
			return true
		}
		return (word == "DELETE" || word == "UPDATE") && prev == "ON"
	case "DROP":
		return effective == "ALTER" && (next == "COLUMN" || next == "CONSTRAINT")
	case "ALTER":
		return effective == "ALTER" && next == "COLUMN"
	case "ENABLE", "DISABLE":
		return effective == "ALTER" && (next == "TRIGGER" || next == "CONSTRAINT" || next == "CHANGE_TRACKING")
	}
	return false
}
