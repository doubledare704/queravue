package api

import (
	"context"
	"slices"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Preflight checks readiness and includes slots recorded while the source was unreachable.
func (s *SyncService) Preflight(ctx context.Context, req *queravuev1.PreflightRequest) (*queravuev1.PreflightResponse, error) {
	if s.tasks == nil || req.GetSourceConnectionId() == "" {
		return s.preflight(ctx, req)
	}
	sourceID := req.GetSourceConnectionId()
	recorded, err := s.tasks.Runs.ListOrphans(ctx, sourceID)
	if err != nil {
		return nil, status.Error(codes.Internal, "could not read recorded replication slots")
	}
	response, err := s.preflight(ctx, req)
	if err != nil {
		return nil, err
	}
	// A saved connection ID can now point at a different PostgreSQL database or host.
	for _, name := range recorded {
		if slices.ContainsFunc(response.GetOrphans(), func(slot *queravuev1.OrphanSlot) bool { return slot.GetName() == name }) {
			continue
		}
		response.Orphans = append(response.Orphans, &queravuev1.OrphanSlot{Name: name})
	}
	return response, nil
}
