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

func TestChannelAndOutputRootRPCsStayUnimplemented(t *testing.T) {
	svc := NewTaskService(nil, false)
	ctx := context.Background()
	_, channels := svc.ListChannels(ctx, &queravuev1.ListChannelsRequest{})
	_, roots := svc.GetOutputRoots(ctx, &queravuev1.GetOutputRootsRequest{})
	for name, err := range map[string]error{"ListChannels": channels, "GetOutputRoots": roots} {
		if status.Code(err) != codes.Unimplemented {
			t.Errorf("%s: code = %v, want Unimplemented", name, status.Code(err))
		}
	}
}
