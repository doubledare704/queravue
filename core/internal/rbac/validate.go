package rbac

import (
	"github.com/doubledare704/queravue/core/internal/engine"
)

// NormalizePage defaults non-positive sizes to DefaultPageSize and caps them at MaxPageSize.
func NormalizePage(p engine.PageQuery) engine.PageQuery {
	if p.Size <= 0 {
		p.Size = engine.DefaultPageSize
	} else if p.Size > engine.MaxPageSize {
		p.Size = engine.MaxPageSize
	}
	return p
}

// ValidateRef requires a non-empty principal name.
func ValidateRef(ref engine.PrincipalRef) *Error {
	if ref.Name == "" {
		return invalidError("principal name is required", engine.Secret{})
	}
	return nil
}

// ValidateGrantScope requires exactly one of principal or object scope.
func ValidateGrantScope(scope engine.GrantScope) *Error {
	hasPrincipal := scope.Principal != nil
	hasObject := scope.Object != nil
	if hasPrincipal == hasObject {
		return invalidError("list grants requires exactly one scope: principal or object", engine.Secret{})
	}
	if hasPrincipal {
		return ValidateRef(*scope.Principal)
	}
	if !validGrantObjectKind(scope.Object.Kind) {
		return invalidError("grant object kind is required", engine.Secret{})
	}
	return nil
}

// ValidateChange checks that a change carries exactly one valid operation.
func ValidateChange(c engine.PrincipalChange) *Error {
	secret := changeSecret(c)
	switch countOperations(c) {
	case 0:
		return invalidError("change requires an operation", secret)
	case 1:
	default:
		return invalidError("change must specify exactly one operation", secret)
	}
	switch {
	case c.Create != nil:
		if c.Create.Ref.Name == "" {
			return invalidError("principal name is required", secret)
		}
		if c.Create.Kind != engine.PrincipalUser && c.Create.Kind != engine.PrincipalRole {
			return invalidError("principal kind must be user or role", secret)
		}
	case c.Alter != nil:
		if c.Alter.Ref.Name == "" {
			return invalidError("principal name is required", secret)
		}
	case c.Drop != nil:
		if c.Drop.Name == "" {
			return invalidError("principal name is required", secret)
		}
	case c.Grant != nil:
		return validateGrantOp(c.Grant.Grantee, c.Grant.Object, c.Grant.Privileges, secret)
	case c.Revoke != nil:
		return validateGrantOp(c.Revoke.Grantee, c.Revoke.Object, c.Revoke.Privileges, secret)
	case c.SetMembership != nil:
		if c.SetMembership.Member.Name == "" {
			return invalidError("member principal name is required", secret)
		}
		if c.SetMembership.Role.Name == "" {
			return invalidError("role principal name is required", secret)
		}
	case c.SetPassword != nil:
		if c.SetPassword.Ref.Name == "" {
			return invalidError("principal name is required", secret)
		}
		if c.SetPassword.Password.IsZero() {
			return invalidError("password is required", secret)
		}
	}
	return nil
}

func validateGrantOp(grantee engine.PrincipalRef, obj engine.GrantObject, privs []string, secret engine.Secret) *Error {
	if grantee.Name == "" {
		return invalidError("grantee principal name is required", secret)
	}
	if !validGrantObjectKind(obj.Kind) {
		return invalidError("grant object kind is required", secret)
	}
	if len(privs) == 0 {
		return invalidError("at least one privilege is required", secret)
	}
	for _, p := range privs {
		if p == "" {
			return invalidError("privilege name must not be empty", secret)
		}
	}
	return nil
}

func validGrantObjectKind(k engine.GrantObjectKind) bool {
	return k >= engine.GrantGlobal && k <= engine.GrantCollection
}

func countOperations(c engine.PrincipalChange) int {
	n := 0
	for _, present := range []bool{
		c.Create != nil,
		c.Alter != nil,
		c.Drop != nil,
		c.Grant != nil,
		c.Revoke != nil,
		c.SetMembership != nil,
		c.SetPassword != nil,
	} {
		if present {
			n++
		}
	}
	return n
}

func changeSecret(c engine.PrincipalChange) engine.Secret {
	switch {
	case c.Create != nil:
		return c.Create.Password
	case c.SetPassword != nil:
		return c.SetPassword.Password
	default:
		return engine.Secret{}
	}
}
