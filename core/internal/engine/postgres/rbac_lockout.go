package postgres

import (
	"slices"
	"strconv"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// sessionRoles is the session login and every role it reaches by membership.
type sessionRoles struct {
	login string
	roles map[string]bool
}

func (s sessionRoles) reaches(name string) bool { return s.roles[name] }

func attributeValue(attrs []engine.Attribute, key string) (string, bool) {
	i := slices.IndexFunc(attrs, func(a engine.Attribute) bool { return a.Key == key })
	if i < 0 {
		return "", false
	}
	return attrs[i].Value, true
}

// selfLockoutReason says why a change may lock the session's login out, or "".
func selfLockoutReason(c engine.PrincipalChange, s sessionRoles, now time.Time) string {
	switch {
	case c.Drop != nil && s.reaches(c.Drop.Name):
		return "drops " + c.Drop.Name + ", which the session login depends on"
	case c.Alter != nil && c.Alter.Ref.Name == s.login:
		return alterLockoutReason(c.Alter.Attributes, now)
	case c.SetMembership != nil && !c.SetMembership.Granted && s.reaches(c.SetMembership.Member.Name) && s.reaches(c.SetMembership.Role.Name):
		return "removes " + c.SetMembership.Member.Name + " from " + c.SetMembership.Role.Name + ", which the session login depends on"
	case c.Revoke != nil && s.reaches(c.Revoke.Grantee.Name) && c.Revoke.Object.Kind == engine.GrantDatabase && revokesConnect(c.Revoke.Privileges):
		return "revokes CONNECT from " + c.Revoke.Grantee.Name + ", which the session login depends on"
	}
	return ""
}

func revokesConnect(privileges []string) bool {
	return slices.ContainsFunc(privileges, func(p string) bool { return p == "CONNECT" || p == "connect" || p == "ALL" || p == "all" })
}

func alterLockoutReason(attrs []engine.Attribute, now time.Time) string {
	if v, ok := attributeValue(attrs, "login"); ok && v == "false" {
		return "removes the right to log in from the session login"
	}
	if v, ok := attributeValue(attrs, "connection_limit"); ok {
		if n, err := strconv.Atoi(v); err == nil && n == 0 {
			return "sets the session login's connection limit to 0"
		}
	}
	if v, ok := attributeValue(attrs, "valid_until"); ok {
		if t, err := parseValidUntil(v); err == nil && !t.IsZero() && t.Before(now) {
			return "expires the session login's password"
		}
	}
	if v, ok := attributeValue(attrs, "superuser"); ok && v == "false" {
		return "removes superuser from the session login"
	}
	if v, ok := attributeValue(attrs, "inherit"); ok && v == "false" {
		return "stops the session login from inheriting its roles"
	}
	return ""
}
