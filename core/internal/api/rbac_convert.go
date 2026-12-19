package api

import (
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/rbac"
)

func pageQueryFromProto(size uint32, token string) engine.PageQuery {
	s := int(min(size, uint32(engine.MaxPageSize)))
	return engine.PageQuery{Size: s, Token: token}
}

func principalRefFromProto(r *queravuev1.PrincipalRef) engine.PrincipalRef {
	if r == nil {
		return engine.PrincipalRef{}
	}
	return engine.PrincipalRef{Name: r.GetName(), Host: r.GetHost(), Database: r.GetDatabase()}
}

func principalRefToProto(r engine.PrincipalRef) *queravuev1.PrincipalRef {
	return &queravuev1.PrincipalRef{Name: r.Name, Host: r.Host, Database: r.Database}
}

func principalKindFromProto(k queravuev1.PrincipalKind) engine.PrincipalKind {
	switch k {
	case queravuev1.PrincipalKind_PRINCIPAL_KIND_USER:
		return engine.PrincipalUser
	case queravuev1.PrincipalKind_PRINCIPAL_KIND_ROLE:
		return engine.PrincipalRole
	default:
		return 0
	}
}

func principalKindToProto(k engine.PrincipalKind) queravuev1.PrincipalKind {
	switch k {
	case engine.PrincipalUser:
		return queravuev1.PrincipalKind_PRINCIPAL_KIND_USER
	case engine.PrincipalRole:
		return queravuev1.PrincipalKind_PRINCIPAL_KIND_ROLE
	default:
		return queravuev1.PrincipalKind_PRINCIPAL_KIND_UNSPECIFIED
	}
}

func attributesFromProto(attrs []*queravuev1.PrincipalAttribute) []engine.Attribute {
	if len(attrs) == 0 {
		return nil
	}
	out := make([]engine.Attribute, len(attrs))
	for i, a := range attrs {
		out[i] = engine.Attribute{Key: a.GetKey(), Value: a.GetValue()}
	}
	return out
}

func attributesToProto(attrs []engine.Attribute) []*queravuev1.PrincipalAttribute {
	if len(attrs) == 0 {
		return nil
	}
	out := make([]*queravuev1.PrincipalAttribute, len(attrs))
	for i, a := range attrs {
		out[i] = &queravuev1.PrincipalAttribute{Key: a.Key, Value: a.Value}
	}
	return out
}

func principalToProto(p engine.Principal) *queravuev1.Principal {
	return &queravuev1.Principal{
		Ref:            principalRefToProto(p.Ref),
		Kind:           principalKindToProto(p.Kind),
		BuiltIn:        p.BuiltIn,
		IsSessionLogin: p.IsSessionLogin,
		Attributes:     attributesToProto(p.Attributes),
	}
}

func membershipToProto(m engine.Membership) *queravuev1.Membership {
	return &queravuev1.Membership{
		Role:        principalRefToProto(m.Role),
		AdminOption: m.Admin,
		Inherit:     m.Inherit != nil && *m.Inherit,
	}
}

func grantObjectKindFromProto(k queravuev1.GrantObjectKind) engine.GrantObjectKind {
	switch k {
	case queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_GLOBAL:
		return engine.GrantGlobal
	case queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_DATABASE:
		return engine.GrantDatabase
	case queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_SCHEMA:
		return engine.GrantSchema
	case queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_TABLE:
		return engine.GrantTable
	case queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_COLUMN:
		return engine.GrantColumn
	case queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_ROUTINE:
		return engine.GrantRoutine
	case queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_SEQUENCE:
		return engine.GrantSequence
	case queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_COLLECTION:
		return engine.GrantCollection
	default:
		return 0
	}
}

func grantObjectKindToProto(k engine.GrantObjectKind) queravuev1.GrantObjectKind {
	switch k {
	case engine.GrantGlobal:
		return queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_GLOBAL
	case engine.GrantDatabase:
		return queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_DATABASE
	case engine.GrantSchema:
		return queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_SCHEMA
	case engine.GrantTable:
		return queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_TABLE
	case engine.GrantColumn:
		return queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_COLUMN
	case engine.GrantRoutine:
		return queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_ROUTINE
	case engine.GrantSequence:
		return queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_SEQUENCE
	case engine.GrantCollection:
		return queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_COLLECTION
	default:
		return queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_UNSPECIFIED
	}
}

func grantObjectFromProto(o *queravuev1.GrantObject) engine.GrantObject {
	if o == nil {
		return engine.GrantObject{}
	}
	return engine.GrantObject{
		Kind: grantObjectKindFromProto(o.GetKind()),
		Path: slices.Clone(o.GetPath()),
	}
}

func grantObjectToProto(o engine.GrantObject) *queravuev1.GrantObject {
	return &queravuev1.GrantObject{
		Kind: grantObjectKindToProto(o.Kind),
		Path: slices.Clone(o.Path),
	}
}

func grantScopeFromProto(req *queravuev1.ListGrantsRequest) engine.GrantScope {
	switch s := req.GetScope().(type) {
	case *queravuev1.ListGrantsRequest_Principal:
		ref := principalRefFromProto(s.Principal)
		return engine.GrantScope{Principal: &ref}
	case *queravuev1.ListGrantsRequest_Object:
		obj := grantObjectFromProto(s.Object)
		return engine.GrantScope{Object: &obj}
	default:
		return engine.GrantScope{}
	}
}

func grantToProto(g engine.Grant) *queravuev1.Grant {
	out := &queravuev1.Grant{
		Grantee:     principalRefToProto(g.Grantee),
		Object:      grantObjectToProto(g.Object),
		Privileges:  slices.Clone(g.Privileges),
		GrantOption: g.GrantOption,
	}
	if g.InheritedFrom != nil {
		out.InheritedFrom = principalRefToProto(*g.InheritedFrom)
	}
	return out
}

func rbacChangeFromProto(c *queravuev1.RbacChange) engine.PrincipalChange {
	switch op := c.GetOperation().(type) {
	case *queravuev1.RbacChange_CreatePrincipal:
		return engine.PrincipalChange{Create: &engine.CreatePrincipal{
			Ref:        principalRefFromProto(op.CreatePrincipal.GetRef()),
			Kind:       principalKindFromProto(op.CreatePrincipal.GetKind()),
			Attributes: attributesFromProto(op.CreatePrincipal.GetAttributes()),
			Password:   engine.NewSecret(op.CreatePrincipal.GetPassword()),
		}}
	case *queravuev1.RbacChange_AlterPrincipal:
		return engine.PrincipalChange{Alter: &engine.AlterPrincipal{
			Ref:        principalRefFromProto(op.AlterPrincipal.GetRef()),
			Attributes: attributesFromProto(op.AlterPrincipal.GetAttributes()),
		}}
	case *queravuev1.RbacChange_DropPrincipal:
		ref := principalRefFromProto(op.DropPrincipal.GetRef())
		return engine.PrincipalChange{Drop: &ref}
	case *queravuev1.RbacChange_Grant:
		return engine.PrincipalChange{Grant: &engine.GrantPrivileges{
			Grantee:     principalRefFromProto(op.Grant.GetGrantee()),
			Object:      grantObjectFromProto(op.Grant.GetObject()),
			Privileges:  slices.Clone(op.Grant.GetPrivileges()),
			GrantOption: op.Grant.GetGrantOption(),
		}}
	case *queravuev1.RbacChange_Revoke:
		return engine.PrincipalChange{Revoke: &engine.RevokePrivileges{
			Grantee:    principalRefFromProto(op.Revoke.GetGrantee()),
			Object:     grantObjectFromProto(op.Revoke.GetObject()),
			Privileges: slices.Clone(op.Revoke.GetPrivileges()),
		}}
	case *queravuev1.RbacChange_SetMembership:
		return engine.PrincipalChange{SetMembership: &engine.SetMembership{
			Member:  principalRefFromProto(op.SetMembership.GetMember()),
			Role:    principalRefFromProto(op.SetMembership.GetRole()),
			Granted: op.SetMembership.GetGranted(),
			Admin:   op.SetMembership.GetAdminOption(),
		}}
	case *queravuev1.RbacChange_SetPassword:
		return engine.PrincipalChange{SetPassword: &engine.SetPassword{
			Ref:      principalRefFromProto(op.SetPassword.GetRef()),
			Password: engine.NewSecret(op.SetPassword.GetPassword()),
		}}
	default:
		return engine.PrincipalChange{}
	}
}

func warningsToProto(warnings []rbac.Warning) []*queravuev1.RbacWarning {
	if len(warnings) == 0 {
		return nil
	}
	out := make([]*queravuev1.RbacWarning, len(warnings))
	for i, w := range warnings {
		out[i] = &queravuev1.RbacWarning{Kind: rbacWarningKindToProto(w.Kind), Message: w.Message}
	}
	return out
}

func rbacWarningKindToProto(k rbac.WarningKind) queravuev1.RbacWarningKind {
	switch k {
	case rbac.WarnProduction:
		return queravuev1.RbacWarningKind_RBAC_WARNING_KIND_PRODUCTION
	case rbac.WarnSelfLockout:
		return queravuev1.RbacWarningKind_RBAC_WARNING_KIND_SELF_LOCKOUT
	case rbac.WarnBuiltIn:
		return queravuev1.RbacWarningKind_RBAC_WARNING_KIND_BUILT_IN
	default:
		return queravuev1.RbacWarningKind_RBAC_WARNING_KIND_UNSPECIFIED
	}
}

func rbacErrorToProto(e *rbac.Error) *queravuev1.RbacError {
	if e == nil {
		return nil
	}
	return &queravuev1.RbacError{Kind: rbacErrorKindToProto(e.Kind), Message: e.Message, Hint: e.Hint}
}

func rbacErrorKindToProto(k rbac.ErrorKind) queravuev1.RbacErrorKind {
	switch k {
	case rbac.ErrUnsupported:
		return queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED
	case rbac.ErrPermissionDenied:
		return queravuev1.RbacErrorKind_RBAC_ERROR_KIND_PERMISSION_DENIED
	case rbac.ErrPreviewStale:
		return queravuev1.RbacErrorKind_RBAC_ERROR_KIND_PREVIEW_STALE
	case rbac.ErrConfirmationRequired:
		return queravuev1.RbacErrorKind_RBAC_ERROR_KIND_CONFIRMATION_REQUIRED
	case rbac.ErrSelfLockoutConfirmationRequired:
		return queravuev1.RbacErrorKind_RBAC_ERROR_KIND_SELF_LOCKOUT_CONFIRMATION_REQUIRED
	case rbac.ErrBuiltIn:
		return queravuev1.RbacErrorKind_RBAC_ERROR_KIND_BUILT_IN
	default:
		return queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSPECIFIED
	}
}
