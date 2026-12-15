package api

import (
	"context"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestAssistantAndMcpStubsAnswerUnimplemented(t *testing.T) {
	assistant := NewAssistantService(nil)
	mcp := NewMcpService()
	ctx := context.Background()
	calls := map[string]func() error{
		"PreviewContext": func() error {
			_, err := assistant.PreviewContext(ctx, &queravuev1.PreviewContextRequest{})
			return err
		},
		"Generate": func() error {
			return assistant.Generate(&queravuev1.GenerateRequest{}, nil)
		},
		"Session": func() error {
			return mcp.Session(nil)
		},
		"WatchApprovals": func() error {
			return mcp.WatchApprovals(&queravuev1.WatchApprovalsRequest{}, nil)
		},
		"DecideApproval": func() error {
			_, err := mcp.DecideApproval(ctx, &queravuev1.DecideApprovalRequest{})
			return err
		},
		"ListAudit": func() error {
			_, err := mcp.ListAudit(ctx, &queravuev1.ListAuditRequest{})
			return err
		},
	}
	for name, call := range calls {
		if code := status.Code(call()); code != codes.Unimplemented {
			t.Errorf("%s: code = %v, want Unimplemented", name, code)
		}
	}
}
