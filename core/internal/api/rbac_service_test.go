package api

import (
	"context"
	"testing"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestRbacServiceIsUnsupported(t *testing.T) {
	svc := NewRbacService()
	ctx := context.Background()
	list, _ := svc.ListPrincipals(ctx, &queravuev1.ListPrincipalsRequest{})
	apply, _ := svc.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{})
	for name, kind := range map[string]queravuev1.RbacErrorKind{"list": list.GetError().GetKind(), "apply": apply.GetError().GetKind()} {
		if kind != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED {
			t.Errorf("%s kind = %v, want UNSUPPORTED", name, kind)
		}
	}
}
