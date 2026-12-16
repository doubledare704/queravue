package api

import (
	"context"
	"os"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/mcp"
)

func TestAssistantAndMcpStubsAnswerUnimplemented(t *testing.T) {
	svc0 := NewMcpService(nil, "", nil)
	ctx := context.Background()
	calls := map[string]func() error{
		"Session": func() error {
			return svc0.Session(nil)
		},
		"WatchApprovals": func() error {
			return svc0.WatchApprovals(&queravuev1.WatchApprovalsRequest{}, nil)
		},
		"DecideApproval": func() error {
			_, err := svc0.DecideApproval(ctx, &queravuev1.DecideApprovalRequest{})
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
	svc := NewMcpService(nil, t.TempDir()+"/none", nil)
	ctx := context.Background()
	_, err := svc.ListAudit(ctx, &queravuev1.ListAuditRequest{PageToken: "bad"})
	if status.Code(err) != codes.InvalidArgument {
		t.Errorf("malformed token: %v", err)
	}
	dirAsLog := t.TempDir()
	if err := os.Mkdir(dirAsLog+"/audit", 0o700); err != nil {
		t.Fatal(err)
	}
	_, err = NewMcpService(nil, dirAsLog+"/audit", nil).ListAudit(ctx, &queravuev1.ListAuditRequest{})
	if status.Code(err) != codes.Internal {
		t.Errorf("unreadable log: %v", err)
	}
}

func TestDecideApprovalValidatesAndReportsUnknownIDs(t *testing.T) {
	svc := NewMcpService(nil, "", mcp.NewApprovals(mcp.ApprovalsConfig{}))
	ctx := context.Background()
	_, err := svc.DecideApproval(ctx, &queravuev1.DecideApprovalRequest{Id: "x"})
	if status.Code(err) != codes.InvalidArgument {
		t.Errorf("unspecified decision: %v", err)
	}
	resp, err := svc.DecideApproval(ctx, &queravuev1.DecideApprovalRequest{Id: "gone", Decision: queravuev1.ApprovalDecision_APPROVAL_DECISION_APPROVE})
	if err != nil || resp.GetApplied() {
		t.Errorf("unknown id: %v %v", resp, err)
	}
}
