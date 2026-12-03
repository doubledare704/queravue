package api

import (
	"context"
	"errors"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func protoOutputRoots(roots []tasks.OutputRoot) []*queravuev1.OutputRoot {
	out := make([]*queravuev1.OutputRoot, len(roots))
	for i, r := range roots {
		out[i] = &queravuev1.OutputRoot{Id: r.ID, Name: r.Name, Path: r.Path}
	}
	return out
}

// GetOutputRoots returns the directories jobs may read and write.
func (s *TaskService) GetOutputRoots(context.Context, *queravuev1.GetOutputRootsRequest) (*queravuev1.GetOutputRootsResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	roots, err := s.mgr.OutputRoots.Roots()
	if err != nil {
		return nil, status.Error(codes.Internal, "could not read the output folders")
	}
	return &queravuev1.GetOutputRootsResponse{Roots: protoOutputRoots(roots)}, nil
}

// SetOutputRoots replaces the approved directories.
func (s *TaskService) SetOutputRoots(_ context.Context, req *queravuev1.SetOutputRootsRequest) (*queravuev1.SetOutputRootsResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	in := make([]tasks.OutputRoot, len(req.GetRoots()))
	for i, r := range req.GetRoots() {
		in[i] = tasks.OutputRoot{ID: r.GetId(), Name: r.GetName(), Path: r.GetPath()}
	}
	roots, err := s.mgr.OutputRoots.SetRoots(in)
	var runErr *tasks.RunError
	if errors.As(err, &runErr) {
		return &queravuev1.SetOutputRootsResponse{Error: tasks.RunnerTaskError(runErr)}, nil
	}
	if err != nil {
		return nil, status.Error(codes.Internal, "could not store the output folders")
	}
	return &queravuev1.SetOutputRootsResponse{Roots: protoOutputRoots(roots)}, nil
}
