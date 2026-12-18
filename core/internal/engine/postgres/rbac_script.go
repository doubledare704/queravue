package postgres

import (
	"errors"
	"fmt"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const passwordMask = "********"

var errScope = errors.New("unsupported scope or object")

type scriptStep struct {
	sql   string
	shown string
}

func plainStep(sql string) scriptStep { return scriptStep{sql: sql, shown: sql} }

// stringLiteral uses the E” form so backslashes mean the same under every
// standard_conforming_strings setting.
func stringLiteral(s string) string {
	return "E'" + strings.ReplaceAll(strings.ReplaceAll(s, `\`, `\\`), `'`, `''`) + "'"
}

func passwordClause(password engine.Secret) (scriptStep, error) {
	if password.IsZero() {
		return scriptStep{}, errors.New("password must not be empty")
	}
	return scriptStep{sql: "PASSWORD " + stringLiteral(password.Reveal()), shown: "PASSWORD '" + passwordMask + "'"}, nil
}

var roleFlags = []struct{ key, on, off string }{
	{"login", "LOGIN", "NOLOGIN"}, {"superuser", "SUPERUSER", "NOSUPERUSER"},
	{"createdb", "CREATEDB", "NOCREATEDB"}, {"createrole", "CREATEROLE", "NOCREATEROLE"},
	{"inherit", "INHERIT", "NOINHERIT"}, {"replication", "REPLICATION", "NOREPLICATION"},
	{"bypass_rls", "BYPASSRLS", "NOBYPASSRLS"},
}

func roleOptions(attrs []engine.Attribute) ([]string, error) {
	values := make(map[string]string, len(attrs))
	for _, a := range attrs {
		values[a.Key] = a.Value
	}
	var out []string
	for _, f := range roleFlags {
		v, ok := values[f.key]
		if !ok {
			continue
		}
		delete(values, f.key)
		b, err := strconv.ParseBool(v)
		if err != nil {
			return nil, fmt.Errorf("attribute %s: %q is not true or false", f.key, v)
		}
		out = append(out, map[bool]string{true: f.on, false: f.off}[b])
	}
	if v, ok := values["connection_limit"]; ok {
		delete(values, "connection_limit")
		n, err := strconv.Atoi(v)
		if err != nil || n < -1 {
			return nil, fmt.Errorf("attribute connection_limit: %q is not -1 or a positive number", v)
		}
		out = append(out, "CONNECTION LIMIT "+strconv.Itoa(n))
	}
	if v, ok := values["valid_until"]; ok {
		delete(values, "valid_until")
		if _, err := parseValidUntil(v); err != nil {
			return nil, fmt.Errorf("attribute valid_until: %w", err)
		}
		out = append(out, "VALID UNTIL "+stringLiteral(v))
	}
	for k := range values {
		return nil, fmt.Errorf("unknown attribute %q", k)
	}
	return out, nil
}

// parseValidUntil returns the zero time for "infinity" or an empty value.
func parseValidUntil(v string) (time.Time, error) {
	if v == "" || v == "infinity" {
		return time.Time{}, nil
	}
	for _, layout := range []string{time.RFC3339, "2006-01-02 15:04:05Z07", "2006-01-02 15:04:05Z07:00", "2006-01-02 15:04:05", "2006-01-02"} {
		if t, err := time.Parse(layout, v); err == nil {
			return t, nil
		}
	}
	return time.Time{}, fmt.Errorf("%q is not a timestamp", v)
}

var privilegesByKind = map[engine.GrantObjectKind][]string{
	engine.GrantTable:    {"SELECT", "INSERT", "UPDATE", "DELETE", "TRUNCATE", "REFERENCES", "TRIGGER", "MAINTAIN"},
	engine.GrantColumn:   {"SELECT", "INSERT", "UPDATE", "REFERENCES"},
	engine.GrantSequence: {"USAGE", "SELECT", "UPDATE"},
	engine.GrantSchema:   {"USAGE", "CREATE"},
	engine.GrantDatabase: {"CONNECT", "CREATE", "TEMPORARY", "TEMP"},
	engine.GrantRoutine:  {"EXECUTE"},
}

var objectKeywords = map[engine.GrantObjectKind]string{
	engine.GrantTable: "TABLE", engine.GrantColumn: "TABLE", engine.GrantSequence: "SEQUENCE",
	engine.GrantSchema: "SCHEMA", engine.GrantDatabase: "DATABASE", engine.GrantRoutine: "ROUTINE",
}

var pathLengths = map[engine.GrantObjectKind]int{
	engine.GrantTable: 2, engine.GrantColumn: 3, engine.GrantSequence: 2,
	engine.GrantSchema: 1, engine.GrantDatabase: 1, engine.GrantRoutine: 2,
}

// privilegeList validates privileges against an allowlist, since they are not quoted.
func privilegeList(obj engine.GrantObject, privileges []string) (string, error) {
	allowed, ok := privilegesByKind[obj.Kind]
	if !ok {
		return "", fmt.Errorf("grants on this object kind are not supported")
	}
	if len(privileges) == 0 {
		return "", errors.New("no privileges given")
	}
	if want := pathLengths[obj.Kind]; len(obj.Path) != want {
		return "", fmt.Errorf("object path needs %d names, got %d", want, len(obj.Path))
	}
	var names []string
	for _, p := range privileges {
		p = strings.ToUpper(strings.TrimSpace(p))
		if p == "ALL" || p == "ALL PRIVILEGES" {
			p = "ALL PRIVILEGES"
		} else if !slices.Contains(allowed, p) {
			return "", fmt.Errorf("privilege %q does not apply to this object", p)
		}
		names = append(names, p)
	}
	if obj.Kind == engine.GrantColumn {
		col := " (" + quoteIdent(obj.Path[2]) + ")"
		for i, n := range names {
			if n == "ALL PRIVILEGES" {
				return "", errors.New("ALL cannot be used on a column")
			}
			names[i] = n + col
		}
	}
	return strings.Join(names, ", "), nil
}

func objectTarget(obj engine.GrantObject) string {
	q := sqldialect.Postgres
	var target string
	switch obj.Kind {
	case engine.GrantTable, engine.GrantColumn, engine.GrantSequence, engine.GrantRoutine:
		target = q.QualifyTable(obj.Path[0], obj.Path[1])
	default:
		target = quoteIdent(obj.Path[0])
	}
	return objectKeywords[obj.Kind] + " " + target
}

func membershipSQL(m engine.SetMembership, memberOptions bool) (string, error) {
	role, member := quoteIdent(m.Role.Name), quoteIdent(m.Member.Name)
	if !m.Granted {
		return "REVOKE " + role + " FROM " + member, nil
	}
	if !memberOptions {
		if m.Inherit != nil || m.Set != nil {
			return "", errors.New("inherit and set options need PostgreSQL 16 or newer")
		}
		sql := "GRANT " + role + " TO " + member
		if m.Admin {
			sql += " WITH ADMIN OPTION"
		}
		return sql, nil
	}
	options := []string{"ADMIN " + strings.ToUpper(strconv.FormatBool(m.Admin))}
	if m.Inherit != nil {
		options = append(options, "INHERIT "+strings.ToUpper(strconv.FormatBool(*m.Inherit)))
	}
	if m.Set != nil {
		options = append(options, "SET "+strings.ToUpper(strconv.FormatBool(*m.Set)))
	}
	return "GRANT " + role + " TO " + member + " WITH " + strings.Join(options, ", "), nil
}

func countOperations(c engine.PrincipalChange) int {
	n := 0
	for _, set := range []bool{c.Create != nil, c.Alter != nil, c.Drop != nil, c.Grant != nil, c.Revoke != nil, c.SetMembership != nil, c.SetPassword != nil} {
		if set {
			n++
		}
	}
	return n
}

// buildSteps renders one change. memberOptions says whether the server
// accepts the PostgreSQL 16 membership options.
func buildSteps(c engine.PrincipalChange, memberOptions bool) ([]scriptStep, error) {
	if countOperations(c) != 1 {
		return nil, errors.New("a change needs exactly one operation")
	}
	switch {
	case c.Create != nil:
		return createSteps(*c.Create)
	case c.Alter != nil:
		opts, err := roleOptions(c.Alter.Attributes)
		if err != nil {
			return nil, err
		}
		if len(opts) == 0 {
			return nil, errors.New("no attributes to change")
		}
		return []scriptStep{plainStep("ALTER ROLE " + quoteIdent(c.Alter.Ref.Name) + " WITH " + strings.Join(opts, " "))}, nil
	case c.Drop != nil:
		return []scriptStep{plainStep("DROP ROLE " + quoteIdent(c.Drop.Name))}, nil
	case c.Grant != nil:
		g := c.Grant
		privs, err := privilegeList(g.Object, g.Privileges)
		if err != nil {
			return nil, err
		}
		sql := "GRANT " + privs + " ON " + objectTarget(g.Object) + " TO " + quoteIdent(g.Grantee.Name)
		if g.GrantOption {
			sql += " WITH GRANT OPTION"
		}
		return []scriptStep{plainStep(sql)}, nil
	case c.Revoke != nil:
		r := c.Revoke
		privs, err := privilegeList(r.Object, r.Privileges)
		if err != nil {
			return nil, err
		}
		return []scriptStep{plainStep("REVOKE " + privs + " ON " + objectTarget(r.Object) + " FROM " + quoteIdent(r.Grantee.Name))}, nil
	case c.SetMembership != nil:
		sql, err := membershipSQL(*c.SetMembership, memberOptions)
		return []scriptStep{plainStep(sql)}, err
	default:
		pw, err := passwordClause(c.SetPassword.Password)
		if err != nil {
			return nil, err
		}
		prefix := "ALTER ROLE " + quoteIdent(c.SetPassword.Ref.Name) + " "
		return []scriptStep{{sql: prefix + pw.sql, shown: prefix + pw.shown}}, nil
	}
}

func createSteps(c engine.CreatePrincipal) ([]scriptStep, error) {
	attrs := slices.Clone(c.Attributes)
	if c.Kind == engine.PrincipalUser && !slices.ContainsFunc(attrs, func(a engine.Attribute) bool { return a.Key == "login" }) {
		attrs = append(attrs, engine.Attribute{Key: "login", Value: "true"})
	}
	opts, err := roleOptions(attrs)
	if err != nil {
		return nil, err
	}
	step := scriptStep{sql: "CREATE ROLE " + quoteIdent(c.Ref.Name), shown: "CREATE ROLE " + quoteIdent(c.Ref.Name)}
	if len(opts) > 0 {
		step.sql += " WITH " + strings.Join(opts, " ")
		step.shown = step.sql
	}
	if !c.Password.IsZero() {
		pw, _ := passwordClause(c.Password)
		step.sql += " " + pw.sql
		step.shown += " " + pw.shown
	}
	return []scriptStep{step}, nil
}

func scriptText(steps []scriptStep) string {
	shown := make([]string, len(steps))
	for i, s := range steps {
		shown[i] = s.shown + ";"
	}
	return strings.Join(shown, "\n")
}
