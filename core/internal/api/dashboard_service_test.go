package api

import (
	"context"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestDashboardServiceStubsAnswerUnimplemented(t *testing.T) {
	svc := NewDashboardService()
	ctx := context.Background()
	calls := map[string]func() error{
		"LoadDashboard": func() error {
			_, err := svc.LoadDashboard(ctx, &queravuev1.LoadDashboardRequest{})
			return err
		},
		"SaveDashboard": func() error {
			_, err := svc.SaveDashboard(ctx, &queravuev1.SaveDashboardRequest{})
			return err
		},
		"RunTile": func() error {
			_, err := svc.RunTile(ctx, &queravuev1.RunTileRequest{})
			return err
		},
		"ListStarters": func() error {
			_, err := svc.ListStarters(ctx, &queravuev1.ListStartersRequest{})
			return err
		},
		"CreateFromStarter": func() error {
			_, err := svc.CreateFromStarter(ctx, &queravuev1.CreateFromStarterRequest{})
			return err
		},
	}
	for name, call := range calls {
		if code := status.Code(call()); code != codes.Unimplemented {
			t.Errorf("%s: code = %v, want Unimplemented", name, code)
		}
	}
}
