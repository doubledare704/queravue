package mcp

import (
	"strings"

	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

const rbacRefusalMsg = "account-management statements (users, roles, grants, passwords) are never allowed over MCP"

func rbacSQLRefusal(d sqlsplit.Dialect, stmt string) string {
	var words [4]string
	n := 0
	for _, t := range sqlsplit.Tokenize(d, stmt) {
		tok := t.Text(stmt)
		switch t.Kind {
		case sqlsplit.TokenSpace:
			continue
		case sqlsplit.TokenComment:
			if d == sqlsplit.MySQL && (strings.HasPrefix(tok, "/*!") || strings.HasPrefix(tok, "/*M!")) {
				return "MySQL executable comments (/*! ... */) are not allowed over MCP"
			}
			continue
		case sqlsplit.TokenWord:
			if n < len(words) {
				words[n] = strings.ToUpper(tok)
				n++
			}
		case sqlsplit.TokenPunct:
			if n == 0 && tok == "(" {
				continue
			}
			n = len(words)
		default:
			n = len(words)
		}
		if n == len(words) && d != sqlsplit.MySQL {
			break
		}
	}
	if n == 0 {
		return ""
	}
	switch words[0] {
	case "GRANT", "REVOKE":
		return rbacRefusalMsg
	case "RENAME":
		if words[1] == "USER" {
			return rbacRefusalMsg
		}
	case "SET":
		if words[1] == "PASSWORD" || (words[1] == "DEFAULT" && words[2] == "ROLE") {
			return rbacRefusalMsg
		}
	case "CREATE", "ALTER", "DROP":
		target := words[1]
		if words[0] == "CREATE" && words[1] == "OR" && words[2] == "REPLACE" {
			target = words[3]
		}
		if target == "USER" || target == "ROLE" {
			return rbacRefusalMsg
		}
	}
	return ""
}
