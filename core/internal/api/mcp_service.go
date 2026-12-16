package api

import (
	"context"
	"errors"
	"fmt"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/mcp"
)

// CapabilityMcp means McpService.Session serves MCP clients.
const CapabilityMcp = "mcp"

// McpService serves MCP sessions and the audit log. Approvals are Unimplemented without a queue.
type McpService struct {
	queravuev1.UnimplementedMcpServiceServer
	server    *mcpsdk.Server
	auditPath string
	approvals *mcp.Approvals
}

// NewMcpService returns the service; a nil server leaves Session Unimplemented and a nil queue the approval RPCs.
func NewMcpService(server *mcpsdk.Server, auditPath string, approvals *mcp.Approvals) *McpService {
	return &McpService{server: server, auditPath: auditPath, approvals: approvals}
}

// Session implements McpServiceServer.
func (s *McpService) Session(stream queravuev1.McpService_SessionServer) error {
	if s.server == nil {
		return status.Error(codes.Unimplemented, "mcp is not available")
	}
	return mcp.ServeSession(stream.Context(), s.server, mcp.FrameFuncs{
		Recv: func() ([]byte, error) {
			req, err := stream.Recv()
			if err != nil {
				return nil, fmt.Errorf("mcp: receive frame: %w", err)
			}
			return req.GetJsonRpc(), nil
		},
		Send: func(b []byte) error { return stream.Send(&queravuev1.SessionResponse{JsonRpc: b}) },
	})
}

// ListAudit implements McpServiceServer.
func (s *McpService) ListAudit(_ context.Context, req *queravuev1.ListAuditRequest) (*queravuev1.ListAuditResponse, error) {
	resp, err := mcp.ReadAudit(s.auditPath, req.GetConnectionId(), req.GetLimit(), req.GetPageToken())
	if err != nil {
		switch {
		case errors.Is(err, mcp.ErrInvalidAuditToken):
			return nil, status.Error(codes.InvalidArgument, err.Error())
		case errors.Is(err, mcp.ErrStaleAuditToken):
			return nil, status.Error(codes.FailedPrecondition, err.Error())
		}
		return nil, status.Error(codes.Internal, err.Error())
	}
	return resp, nil
}

// WatchApprovals implements McpServiceServer.
func (s *McpService) WatchApprovals(_ *queravuev1.WatchApprovalsRequest, stream queravuev1.McpService_WatchApprovalsServer) error {
	if s.approvals == nil {
		return status.Error(codes.Unimplemented, "approvals are not available")
	}
	events, stop := s.approvals.Watch()
	defer stop()
	for {
		select {
		case <-stream.Context().Done():
			return nil
		case ev, ok := <-events:
			if !ok {
				return status.Error(codes.Aborted, "approval watcher fell behind or core is stopping; attach again")
			}
			if err := stream.Send(ev); err != nil {
				return fmt.Errorf("mcp: send approval event: %w", err)
			}
		}
	}
}

// DecideApproval implements McpServiceServer.
func (s *McpService) DecideApproval(_ context.Context, req *queravuev1.DecideApprovalRequest) (*queravuev1.DecideApprovalResponse, error) {
	if s.approvals == nil {
		return nil, status.Error(codes.Unimplemented, "approvals are not available")
	}
	if req.GetDecision() == queravuev1.ApprovalDecision_APPROVAL_DECISION_UNSPECIFIED {
		return nil, status.Error(codes.InvalidArgument, "decision is required")
	}
	return &queravuev1.DecideApprovalResponse{Applied: s.approvals.Decide(req.GetId(), req.GetDecision())}, nil
}
