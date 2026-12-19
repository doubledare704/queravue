package mysql

import (
	"errors"
	"fmt"
	"maps"
	"slices"
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const passwordMask = "********"

type scriptStep struct {
	sql   string
	shown string
}

func plainStep(sql string) scriptStep { return scriptStep{sql: sql, shown: sql} }

// scriptEnv is what rendering needs from the server.
type scriptEnv struct {
	variant     Variant
	noBackslash bool
	routineType string
	dropsRole   bool
}

func quoteLiteral(s string, noBackslash bool) string {
	if !noBackslash {
		s = strings.ReplaceAll(s, `\`, `\\`)
	}
	return "'" + strings.ReplaceAll(s, "'", "''") + "'"
}

func (e scriptEnv) literal(s string) string { return quoteLiteral(s, e.noBackslash) }

func checkText(what, s string) error {
	if strings.ContainsRune(s, 0) {
		return fmt.Errorf("%s must not contain a NUL character", what)
	}
	return nil
}

func (e scriptEnv) account(ref engine.PrincipalRef) (string, error) {
	if ref.Name == "" {
		return "", errors.New("account name must not be empty")
	}
	if err := errors.Join(checkText("account name", ref.Name), checkText("host", ref.Host)); err != nil {
		return "", err
	}
	if ref.Host == "" {
		if e.variant == VariantMariaDB {
			return e.literal(ref.Name), nil
		}
		return "", fmt.Errorf("host is required for %s", ref.Name)
	}
	return e.literal(ref.Name) + "@" + e.literal(ref.Host), nil
}

func (e scriptEnv) roleAccount(ref engine.PrincipalRef) (string, error) {
	return e.account(roleRef(e.variant, ref))
}

func passwordClause(password engine.Secret, e scriptEnv) (scriptStep, error) {
	if password.IsZero() {
		return scriptStep{}, errors.New("password must not be empty")
	}
	if err := checkText("password", password.Reveal()); err != nil {
		return scriptStep{}, err
	}
	return scriptStep{sql: "IDENTIFIED BY " + e.literal(password.Reveal()), shown: "IDENTIFIED BY '" + passwordMask + "'"}, nil
}

func parseFlag(key, v string) (bool, error) {
	switch strings.ToLower(v) {
	case "true", "y", "yes", "1":
		return true, nil
	case "false", "n", "no", "0":
		return false, nil
	}
	return false, fmt.Errorf("attribute %s: %q is not true or false", key, v)
}

func takeAttribute(values map[string]string, key string) (string, bool) {
	v, ok := values[key]
	delete(values, key)
	return v, ok
}

// attributeClauses renders the options of CREATE USER and ALTER USER in the
// order both servers require.
func attributeClauses(attrs []engine.Attribute) ([]string, error) {
	values := make(map[string]string, len(attrs))
	for _, a := range attrs {
		if _, dup := values[a.Key]; dup {
			return nil, fmt.Errorf("attribute %q is given twice", a.Key)
		}
		values[a.Key] = a.Value
	}
	var clauses []string
	if v, ok := takeAttribute(values, "require_ssl"); ok {
		b, err := parseFlag("require_ssl", v)
		if err != nil {
			return nil, err
		}
		clauses = append(clauses, map[bool]string{true: "REQUIRE SSL", false: "REQUIRE NONE"}[b])
	}
	var limits []string
	for _, l := range resourceLimits {
		if v, ok := takeAttribute(values, l.key); ok {
			n, err := strconv.Atoi(v)
			if err != nil || n < 0 {
				return nil, fmt.Errorf("attribute %s: %q is not a non-negative number", l.key, v)
			}
			limits = append(limits, l.clause+" "+strconv.Itoa(n))
		}
	}
	if len(limits) > 0 {
		clauses = append(clauses, "WITH "+strings.Join(limits, " "))
	}
	expire, err := expireClause(values)
	if err != nil {
		return nil, err
	}
	clauses = append(clauses, expire...)
	if v, ok := takeAttribute(values, "account_locked"); ok {
		b, err := parseFlag("account_locked", v)
		if err != nil {
			return nil, err
		}
		clauses = append(clauses, map[bool]string{true: "ACCOUNT LOCK", false: "ACCOUNT UNLOCK"}[b])
	}
	for _, k := range slices.Sorted(maps.Keys(values)) {
		return nil, fmt.Errorf("attribute %q is unknown or cannot be changed here", k)
	}
	return clauses, nil
}

func expireClause(values map[string]string) ([]string, error) {
	expired, hasExpired := takeAttribute(values, "password_expired")
	lifetime, hasLifetime := takeAttribute(values, "password_lifetime")
	switch {
	case hasExpired && hasLifetime:
		return nil, errors.New("password_expired and password_lifetime cannot be changed together")
	case hasExpired:
		b, err := parseFlag("password_expired", expired)
		if err != nil {
			return nil, err
		}
		if !b {
			return nil, errors.New("attribute password_expired: an expired password is cleared by setting a new password")
		}
		return []string{"PASSWORD EXPIRE"}, nil
	case !hasLifetime:
		return nil, nil
	}
	switch lifetime {
	case "default":
		return []string{"PASSWORD EXPIRE DEFAULT"}, nil
	case "never", "0":
		return []string{"PASSWORD EXPIRE NEVER"}, nil
	}
	n, err := strconv.Atoi(lifetime)
	if err != nil || n < 0 {
		return nil, fmt.Errorf("attribute password_lifetime: %q is not default, never or a number of days", lifetime)
	}
	return []string{"PASSWORD EXPIRE INTERVAL " + strconv.Itoa(n) + " DAY"}, nil
}

// privilegeList validates privileges against an allowlist, since they are not quoted.
func privilegeList(v Variant, obj engine.GrantObject, privileges []string, revoke bool) (string, error) {
	allowed := allowedPrivileges(v, obj.Kind)
	if allowed == nil {
		return "", errors.New("grants on this object kind are not supported")
	}
	if len(privileges) == 0 {
		return "", errors.New("no privileges given")
	}
	var names []string
	for _, p := range privileges {
		p = normalizePrivilege(p)
		switch {
		case p == "ALL" || p == "ALL PRIVILEGES":
			if obj.Kind == engine.GrantColumn {
				return "", errors.New("ALL cannot be used on a column")
			}
			p = "ALL PRIVILEGES"
		case p == "GRANT OPTION" && revoke:
		case !slices.Contains(allowed, p):
			return "", fmt.Errorf("privilege %q does not apply to this object", p)
		}
		names = append(names, p)
	}
	if obj.Kind == engine.GrantColumn {
		col := " (" + sqldialect.MySQL.QuoteIdent(obj.Path[2]) + ")"
		for i, n := range names {
			if n == "GRANT OPTION" {
				return "", errors.New("GRANT OPTION cannot be revoked on a column")
			}
			names[i] = n + col
		}
	}
	return strings.Join(names, ", "), nil
}

func normalizePrivilege(p string) string {
	p = strings.Join(strings.Fields(strings.ToUpper(p)), " ")
	if p == "ALL" {
		return "ALL PRIVILEGES"
	}
	return p
}

func (e scriptEnv) objectTarget(obj engine.GrantObject) (string, error) {
	if want, ok := pathLengths[obj.Kind]; !ok || len(obj.Path) != want {
		return "", errors.New("object path does not fit the object kind")
	}
	for _, name := range obj.Path {
		if name == "" {
			return "", errors.New("object path must not hold an empty name")
		}
		if err := checkText("object name", name); err != nil {
			return "", err
		}
	}
	q := sqldialect.MySQL
	switch obj.Kind {
	case engine.GrantGlobal:
		return "*.*", nil
	case engine.GrantDatabase:
		return q.QuoteIdent(obj.Path[0]) + ".*", nil
	case engine.GrantRoutine:
		return e.routineType + " " + q.QualifyTable(obj.Path[0], obj.Path[1]), nil
	}
	return q.QualifyTable(obj.Path[0], obj.Path[1]), nil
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

// buildSteps renders one change. Account statements commit implicitly, so
// every change is one statement.
func buildSteps(c engine.PrincipalChange, e scriptEnv) ([]scriptStep, error) {
	if countOperations(c) != 1 {
		return nil, errors.New("a change needs exactly one operation")
	}
	switch {
	case c.Create != nil:
		return createSteps(*c.Create, e)
	case c.Alter != nil:
		return alterSteps(*c.Alter, e)
	case c.Drop != nil:
		account, err := e.account(*c.Drop)
		keyword := "USER"
		if e.dropsRole {
			keyword = "ROLE"
		}
		return []scriptStep{plainStep("DROP " + keyword + " " + account)}, err
	case c.Grant != nil:
		return grantSteps(*c.Grant, e)
	case c.Revoke != nil:
		return revokeSteps(*c.Revoke, e)
	case c.SetMembership != nil:
		return membershipSteps(*c.SetMembership, e)
	}
	return passwordSteps(*c.SetPassword, e)
}

func createSteps(c engine.CreatePrincipal, e scriptEnv) ([]scriptStep, error) {
	if c.Kind == engine.PrincipalRole {
		if len(c.Attributes) > 0 || !c.Password.IsZero() {
			return nil, errors.New("roles take no attributes or password")
		}
		if e.variant == VariantMariaDB && c.Ref.Host != "" {
			return nil, errors.New("a MariaDB role has no host")
		}
		account, err := e.roleAccount(c.Ref)
		return []scriptStep{plainStep("CREATE ROLE " + account)}, err
	}
	if c.Ref.Host == "" {
		return nil, fmt.Errorf("host is required for user %s", c.Ref.Name)
	}
	account, err := e.account(c.Ref)
	if err != nil {
		return nil, err
	}
	clauses, err := attributeClauses(c.Attributes)
	if err != nil {
		return nil, err
	}
	step := scriptStep{sql: "CREATE USER " + account}
	step.shown = step.sql
	if !c.Password.IsZero() {
		pw, err := passwordClause(c.Password, e)
		if err != nil {
			return nil, err
		}
		step.sql += " " + pw.sql
		step.shown += " " + pw.shown
	}
	rest := strings.Join(append([]string{""}, clauses...), " ")
	step.sql += rest
	step.shown += rest
	return []scriptStep{step}, nil
}

func alterSteps(c engine.AlterPrincipal, e scriptEnv) ([]scriptStep, error) {
	account, err := e.account(c.Ref)
	if err != nil {
		return nil, err
	}
	clauses, err := attributeClauses(c.Attributes)
	if err != nil {
		return nil, err
	}
	if len(clauses) == 0 {
		return nil, errors.New("no attributes to change")
	}
	return []scriptStep{plainStep("ALTER USER " + account + " " + strings.Join(clauses, " "))}, nil
}

func passwordSteps(c engine.SetPassword, e scriptEnv) ([]scriptStep, error) {
	account, err := e.account(c.Ref)
	if err != nil {
		return nil, err
	}
	pw, err := passwordClause(c.Password, e)
	if err != nil {
		return nil, err
	}
	prefix := "ALTER USER " + account + " "
	return []scriptStep{{sql: prefix + pw.sql, shown: prefix + pw.shown}}, nil
}

func grantSteps(g engine.GrantPrivileges, e scriptEnv) ([]scriptStep, error) {
	privs, target, grantee, err := e.grantParts(g.Object, g.Grantee, g.Privileges, false)
	if err != nil {
		return nil, err
	}
	sql := "GRANT " + privs + " ON " + target + " TO " + grantee
	if g.GrantOption {
		sql += " WITH GRANT OPTION"
	}
	return []scriptStep{plainStep(sql)}, nil
}

func revokeSteps(r engine.RevokePrivileges, e scriptEnv) ([]scriptStep, error) {
	privs, target, grantee, err := e.grantParts(r.Object, r.Grantee, r.Privileges, true)
	if err != nil {
		return nil, err
	}
	return []scriptStep{plainStep("REVOKE " + privs + " ON " + target + " FROM " + grantee)}, nil
}

func (e scriptEnv) grantParts(obj engine.GrantObject, grantee engine.PrincipalRef, privileges []string, revoke bool) (privs, target, account string, err error) {
	if obj.Kind == engine.GrantRoutine && e.routineType == "" {
		return "", "", "", errors.New("routine type is unknown")
	}
	if target, err = e.objectTarget(obj); err != nil {
		return "", "", "", err
	}
	if privs, err = privilegeList(e.variant, obj, privileges, revoke); err != nil {
		return "", "", "", err
	}
	account, err = e.account(grantee)
	return privs, target, account, err
}

func membershipSteps(m engine.SetMembership, e scriptEnv) ([]scriptStep, error) {
	if m.Inherit != nil || m.Set != nil {
		return nil, errors.New("inherit and set options do not exist in MySQL and MariaDB")
	}
	role, err := e.roleAccount(m.Role)
	if err != nil {
		return nil, err
	}
	member, err := e.account(m.Member)
	if err != nil {
		return nil, err
	}
	if !m.Granted {
		return []scriptStep{plainStep("REVOKE " + role + " FROM " + member)}, nil
	}
	sql := "GRANT " + role + " TO " + member
	if m.Admin {
		sql += " WITH ADMIN OPTION"
	}
	return []scriptStep{plainStep(sql)}, nil
}

func scriptText(steps []scriptStep) string {
	shown := make([]string, len(steps))
	for i, s := range steps {
		shown[i] = s.shown + ";"
	}
	return strings.Join(shown, "\n")
}
