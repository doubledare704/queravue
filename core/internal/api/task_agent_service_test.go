package api

import (
	"context"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestTaskAndAgentStubsAreUnimplemented(t *testing.T) {
	ctx := context.Background()
	_, taskErr := NewTaskService().ListJobs(ctx, &queravuev1.ListJobsRequest{})
	_, agentErr := NewAgentService().GetAgentStatus(ctx, &queravuev1.GetAgentStatusRequest{})
	for name, err := range map[string]error{"TaskService": taskErr, "AgentService": agentErr} {
		if status.Code(err) != codes.Unimplemented {
			t.Errorf("%s: code = %v, want Unimplemented", name, status.Code(err))
		}
	}
}
