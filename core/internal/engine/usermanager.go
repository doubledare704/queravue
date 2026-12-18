package engine

import (
	"context"
	"errors"
)

// ErrBuiltIn is returned when a change targets a built-in principal.
var ErrBuiltIn = errors.New("built-in principal cannot be changed")

// PrincipalKind says whether a principal is a user or a role.
type PrincipalKind int

// Principal kinds.
const (
	PrincipalUser PrincipalKind = iota + 1
	PrincipalRole
)

// PrincipalRef names one principal. Host is the MySQL host pattern and
// Database the Mongo authentication database; both are empty elsewhere.
type PrincipalRef struct {
	Name     string
	Host     string
	Database string
}

// Attribute is one engine-specific principal attribute, for example
// "login", "superuser", "connection_limit" or "valid_until".
type Attribute struct {
	Key   string
	Value string
}

// Principal is a user or role.
type Principal struct {
	Ref            PrincipalRef
	Kind           PrincipalKind
	BuiltIn        bool
	IsSessionLogin bool
	Attributes     []Attribute
}

// Membership says a principal belongs to Role. Inherit and Set are nil where
// the server has no such option (PostgreSQL before 16).
type Membership struct {
	Role    PrincipalRef
	Admin   bool
	Inherit *bool
	Set     *bool
}

// PrincipalDetails is a principal with its direct memberships.
type PrincipalDetails struct {
	Principal   Principal
	Memberships []Membership
}

// GrantObjectKind says what a grant applies to.
type GrantObjectKind int

// Grant object kinds.
const (
	GrantGlobal GrantObjectKind = iota + 1
	GrantDatabase
	GrantSchema
	GrantTable
	GrantColumn
	GrantRoutine
	GrantSequence
	GrantCollection
)

// GrantObject names what a grant applies to; Path is outermost first.
type GrantObject struct {
	Kind GrantObjectKind
	Path []string
}

// Grant gives Grantee privileges on Object. InheritedFrom is set when the
// privileges reach Grantee through that role.
type Grant struct {
	Grantee       PrincipalRef
	Object        GrantObject
	Privileges    []string
	GrantOption   bool
	InheritedFrom *PrincipalRef
}

// DefaultPrivilege is a privilege applied to objects ForRole creates later.
type DefaultPrivilege struct {
	Grantee     PrincipalRef
	ForRole     PrincipalRef
	Schema      string
	ObjectKind  GrantObjectKind
	Privileges  []string
	GrantOption bool
}

// PageQuery pages a listing. Size 0 means DefaultPageSize.
type PageQuery struct {
	Size  int
	Token string
}

// Paging limits for principal and grant listings.
const (
	DefaultPageSize = 500
	MaxPageSize     = 500
)

// ListPrincipalsQuery filters and pages principals.
type ListPrincipalsQuery struct {
	Search string
	Page   PageQuery
}

// PrincipalPage is one page of principals; NextToken is empty on the last.
type PrincipalPage struct {
	Principals []Principal
	NextToken  string
}

// GrantScope selects grants of one principal or on one object; set exactly one.
type GrantScope struct {
	Principal *PrincipalRef
	Object    *GrantObject
}

// GrantPage is one page of grants; NextToken is empty on the last.
type GrantPage struct {
	Grants    []Grant
	NextToken string
}

// CreatePrincipal creates a user or role.
type CreatePrincipal struct {
	Ref        PrincipalRef
	Kind       PrincipalKind
	Attributes []Attribute
	Password   Secret
}

// AlterPrincipal sets the listed attributes and leaves the others.
type AlterPrincipal struct {
	Ref        PrincipalRef
	Attributes []Attribute
}

// GrantPrivileges grants privileges on an object.
type GrantPrivileges struct {
	Grantee     PrincipalRef
	Object      GrantObject
	Privileges  []string
	GrantOption bool
}

// RevokePrivileges revokes privileges on an object.
type RevokePrivileges struct {
	Grantee    PrincipalRef
	Object     GrantObject
	Privileges []string
}

// SetMembership grants or revokes membership of Role. Inherit and Set are
// only valid where the server has those options.
type SetMembership struct {
	Member  PrincipalRef
	Role    PrincipalRef
	Granted bool
	Admin   bool
	Inherit *bool
	Set     *bool
}

// SetPassword changes a password.
type SetPassword struct {
	Ref      PrincipalRef
	Password Secret
}

// PrincipalChange is one structured change; exactly one field is set.
type PrincipalChange struct {
	Create        *CreatePrincipal
	Alter         *AlterPrincipal
	Drop          *PrincipalRef
	Grant         *GrantPrivileges
	Revoke        *RevokePrivileges
	SetMembership *SetMembership
	SetPassword   *SetPassword
}

// ChangeWarningKind classifies a warning on a change.
type ChangeWarningKind int

// Change warning kinds.
const (
	WarnSelfLockout ChangeWarningKind = iota + 1
	WarnBuiltIn
)

// ChangeWarning is something to show before a change is applied.
type ChangeWarning struct {
	Kind    ChangeWarningKind
	Message string
}

// ChangePlan is what a change would run. Script shows passwords as ********.
// Fingerprint changes when the server state the change depends on changes.
type ChangePlan struct {
	Script      string
	Warnings    []ChangeWarning
	Fingerprint string
}

// UserManager is implemented by Conns with CapUserManager.
type UserManager interface {
	ListPrincipals(ctx context.Context, q ListPrincipalsQuery) (PrincipalPage, error)
	DescribePrincipal(ctx context.Context, ref PrincipalRef) (PrincipalDetails, error)
	// ListGrants returns direct and inherited grants of a principal, or the
	// grants on an object.
	ListGrants(ctx context.Context, scope GrantScope, page PageQuery) (GrantPage, error)
	DefaultPrivileges(ctx context.Context, ref PrincipalRef) ([]DefaultPrivilege, error)
	// BuildChange validates a change and returns its plan without changing
	// anything.
	BuildChange(ctx context.Context, change PrincipalChange) (ChangePlan, error)
	// ApplyChange runs a change in one transaction and returns the redacted
	// script it ran. It does not check confirmations; the caller does.
	ApplyChange(ctx context.Context, change PrincipalChange) (ChangePlan, error)
}
