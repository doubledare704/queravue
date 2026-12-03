package api

import (
	"context"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestTaskServiceWithoutSchedulerIsFailedPrecondition(t *testing.T) {
	_, err := NewTaskService(nil, false).ListJobs(context.Background(), &queravuev1.ListJobsRequest{})
	if status.Code(err) != codes.FailedPrecondition {
		t.Errorf("code = %v, want FailedPrecondition", status.Code(err))
	}
}

func TestAgentStubIsUnimplemented(t *testing.T) {
	_, err := NewAgentService().GetAgentStatus(context.Background(), &queravuev1.GetAgentStatusRequest{})
	if status.Code(err) != codes.Unimplemented {
		t.Errorf("code = %v, want Unimplemented", status.Code(err))
	}
}

func TestChannelRPCsNeedNotificationsAndOutputRootsStayUnimplemented(t *testing.T) {
	svc := NewTaskService(nil, false)
	ctx := context.Background()
	_, channels := svc.ListChannels(ctx, &queravuev1.ListChannelsRequest{})
	_, roots := svc.GetOutputRoots(ctx, &queravuev1.GetOutputRootsRequest{})
	if status.Code(channels) != codes.FailedPrecondition {
		t.Errorf("ListChannels: code = %v, want FailedPrecondition", status.Code(channels))
	}
	if status.Code(roots) != codes.Unimplemented {
		t.Errorf("GetOutputRoots: code = %v, want Unimplemented", status.Code(roots))
	}
}
