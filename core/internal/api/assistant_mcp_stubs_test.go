package api

import (
	"context"
	"os"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestAssistantAndMcpStubsAnswerUnimplemented(t *testing.T) {
	mcp := NewMcpService(nil, "")
	ctx := context.Background()
	calls := map[string]func() error{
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
	}
	for name, call := range calls {
		if code := status.Code(call()); code != codes.Unimplemented {
			t.Errorf("%s: code = %v, want Unimplemented", name, code)
		}
	}
}

func TestListAuditMapsTokenAndIOErrors(t *testing.T) {
	svc := NewMcpService(nil, t.TempDir()+"/none")
	ctx := context.Background()
	_, err := svc.ListAudit(ctx, &queravuev1.ListAuditRequest{PageToken: "bad"})
	if status.Code(err) != codes.InvalidArgument {
		t.Errorf("malformed token: %v", err)
	}
	dirAsLog := t.TempDir()
	if err := os.Mkdir(dirAsLog+"/audit", 0o700); err != nil {
		t.Fatal(err)
	}
	_, err = NewMcpService(nil, dirAsLog+"/audit").ListAudit(ctx, &queravuev1.ListAuditRequest{})
	if status.Code(err) != codes.Internal {
		t.Errorf("unreadable log: %v", err)
	}
}
