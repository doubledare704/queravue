package mysql

import (
	"context"
	"database/sql"
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// sessionState is the session account and every role it reaches: granted,
// active (CURRENT_ROLE) and default.
type sessionState struct {
	variant Variant
	account engine.PrincipalRef
	roles   map[engine.PrincipalRef]bool
}

func (s sessionState) reaches(ref engine.PrincipalRef) bool { return ref == s.account || s.roles[ref] }

func (c *Conn) sessionState(ctx context.Context, conn *sql.Conn) (sessionState, error) {
	var account string
	var current sql.NullString
	if err := conn.QueryRowContext(ctx, "SELECT CURRENT_USER(), CURRENT_ROLE()").Scan(&account, &current); err != nil {
		return sessionState{}, classify(c.id, "session roles", err, engine.Secret{})
	}
	s := sessionState{variant: c.variant, account: splitAccount(account), roles: map[engine.PrincipalRef]bool{}}
	granted, err := c.roleClosure(ctx, conn, s.account)
	if err != nil {
		return sessionState{}, err
	}
	defaults, err := c.defaultRoles(ctx, conn, s.account)
	if err != nil {
		return sessionState{}, err
	}
	for _, r := range slices.Concat(granted, defaults, activeRoles(c.variant, current)) {
		s.roles[roleRef(c.variant, r)] = true
	}
	return s, nil
}

func attributeValue(attrs []engine.Attribute, key string) (string, bool) {
	i := slices.IndexFunc(attrs, func(a engine.Attribute) bool { return a.Key == key })
	if i < 0 {
		return "", false
	}
	return attrs[i].Value, true
}

// selfLockoutReason says why a change may lock the session account out, or "".
func selfLockoutReason(c engine.PrincipalChange, s sessionState) string {
	switch {
	case c.Drop != nil && s.reaches(*c.Drop):
		return "drops " + joinAccount(*c.Drop) + ", which the session account depends on"
	case c.Alter != nil && c.Alter.Ref == s.account:
		return alterLockoutReason(c.Alter.Attributes)
	case c.SetMembership != nil && !c.SetMembership.Granted && s.reaches(c.SetMembership.Member) && s.roles[roleRef(s.variant, c.SetMembership.Role)]:
		return "removes " + joinAccount(c.SetMembership.Member) + " from " + c.SetMembership.Role.Name + ", which the session account depends on"
	case c.Revoke != nil && s.reaches(c.Revoke.Grantee) && revokesAccess(*c.Revoke):
		return "revokes privileges from " + joinAccount(c.Revoke.Grantee) + " that the session account depends on"
	}
	return ""
}

func revokesAccess(r engine.RevokePrivileges) bool {
	return r.Object.Kind == engine.GrantGlobal || slices.ContainsFunc(r.Privileges, func(p string) bool {
		switch normalizePrivilege(p) {
		case "GRANT OPTION", "CREATE USER", "ALL PRIVILEGES":
			return true
		}
		return false
	})
}

func alterLockoutReason(attrs []engine.Attribute) string {
	if v, ok := attributeValue(attrs, "account_locked"); ok && truthy(v) {
		return "locks the session account"
	}
	if v, ok := attributeValue(attrs, "password_expired"); ok && truthy(v) {
		return "expires the session account's password"
	}
	if v, ok := attributeValue(attrs, "password_lifetime"); ok && v != "default" && v != "never" && v != "0" {
		return "puts a lifetime on the session account's password"
	}
	return ""
}
