package api

import (
	"context"
	"slices"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/dashboard"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

var errDashboardsUnavailable = status.Error(codes.Unavailable, "the workspace is not available")

// LoadDashboard reads a dashboard file and never writes.
func (s *DashboardService) LoadDashboard(_ context.Context, req *queravuev1.LoadDashboardRequest) (*queravuev1.LoadDashboardResponse, error) {
	if s.store == nil {
		return nil, errDashboardsUnavailable
	}
	loaded, err := s.store.Load(req.GetRootId(), req.GetPath())
	if err != nil {
		return &queravuev1.LoadDashboardResponse{Error: err.Proto()}, nil
	}
	return &queravuev1.LoadDashboardResponse{
		Dashboard: loaded.Dashboard, Hash: loaded.Hash, Mtime: timestamppb.New(loaded.ModTime), ReadOnly: loaded.ReadOnly,
	}, nil
}

// SaveDashboard writes a dashboard atomically.
func (s *DashboardService) SaveDashboard(_ context.Context, req *queravuev1.SaveDashboardRequest) (*queravuev1.SaveDashboardResponse, error) {
	if s.store == nil {
		return nil, errDashboardsUnavailable
	}
	saved, err := s.store.Save(req.GetRootId(), req.GetPath(), req.GetDashboard(), req.GetExpectedHash(), req.GetForce())
	if err != nil {
		return &queravuev1.SaveDashboardResponse{Error: err.Proto()}, nil
	}
	return &queravuev1.SaveDashboardResponse{Hash: saved.Hash, Mtime: timestamppb.New(saved.ModTime)}, nil
}

// ListStarters lists the ready-made dashboards.
func (s *DashboardService) ListStarters(context.Context, *queravuev1.ListStartersRequest) (*queravuev1.ListStartersResponse, error) {
	return &queravuev1.ListStartersResponse{Starters: dashboard.Starters()}, nil
}

// CreateFromStarter writes a starter dashboard and its saved queries.
func (s *DashboardService) CreateFromStarter(ctx context.Context, req *queravuev1.CreateFromStarterRequest) (*queravuev1.CreateFromStarterResponse, error) {
	if s.store == nil || s.connections == nil {
		return nil, errDashboardsUnavailable
	}
	starter, ok := dashboard.StarterByID(req.GetStarterId())
	if !ok {
		return starterFailure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND, "unknown starter", ""), nil
	}
	profile, err := s.connections.Get(ctx, req.GetConnectionId())
	if err != nil {
		return starterFailure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND, "the connection does not exist", ""), nil
	}
	if !slices.Contains(starter.GetEngines(), profile.EngineID) {
		return starterFailure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE,
			"this starter does not work on the connection's engine", "Pick a starter made for "+profile.EngineID+"."), nil
	}
	created, derr := s.store.CreateFromStarter(req.GetRootId(), req.GetFolder(), starter.GetId(), profile.ID)
	if derr != nil {
		return &queravuev1.CreateFromStarterResponse{Error: derr.Proto()}, nil
	}
	return &queravuev1.CreateFromStarterResponse{DashboardPath: created.DashboardPath, QueryPaths: created.QueryPaths}, nil
}

func starterFailure(kind queravuev1.DashboardErrorKind, message, hint string) *queravuev1.CreateFromStarterResponse {
	return &queravuev1.CreateFromStarterResponse{Error: &queravuev1.DashboardError{Kind: kind, Message: message, Hint: hint}}
}
