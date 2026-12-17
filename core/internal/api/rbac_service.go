package api

import (
	"context"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type rbacService struct {
	queravuev1.UnimplementedRbacServiceServer
}

// NewRbacService returns the RbacService that reports UNSUPPORTED until an engine implements user management (ADR 0043).
func NewRbacService() queravuev1.RbacServiceServer { return rbacService{} }

func rbacUnsupported() *queravuev1.RbacError {
	return &queravuev1.RbacError{Kind: queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED, Message: "this engine does not support user management"}
}

func (rbacService) ListPrincipals(context.Context, *queravuev1.ListPrincipalsRequest) (*queravuev1.ListPrincipalsResponse, error) {
	return &queravuev1.ListPrincipalsResponse{Error: rbacUnsupported()}, nil
}

func (rbacService) DescribePrincipal(context.Context, *queravuev1.DescribePrincipalRequest) (*queravuev1.DescribePrincipalResponse, error) {
	return &queravuev1.DescribePrincipalResponse{Error: rbacUnsupported()}, nil
}

func (rbacService) ListGrants(context.Context, *queravuev1.ListGrantsRequest) (*queravuev1.ListGrantsResponse, error) {
	return &queravuev1.ListGrantsResponse{Error: rbacUnsupported()}, nil
}

func (rbacService) PreviewChange(context.Context, *queravuev1.PreviewChangeRequest) (*queravuev1.PreviewChangeResponse, error) {
	return &queravuev1.PreviewChangeResponse{Error: rbacUnsupported()}, nil
}

func (rbacService) ApplyChange(context.Context, *queravuev1.ApplyChangeRequest) (*queravuev1.ApplyChangeResponse, error) {
	return &queravuev1.ApplyChangeResponse{Error: rbacUnsupported()}, nil
}
