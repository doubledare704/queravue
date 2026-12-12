package api

import (
	"log/slog"

	"github.com/doubledare704/queravue/core/internal/connections"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

// CapabilityDashboards is reported by Hello once DashboardService is implemented.
const CapabilityDashboards = "dashboards"

// DashboardService implements queravuev1.DashboardServiceServer. RunTile is in
// dashboard_tile.go; LoadDashboard, SaveDashboard and the starters answer
// Unimplemented until iteration 17 PR 2.
type DashboardService struct {
	queravuev1.UnimplementedDashboardServiceServer
	sessions    *session.Manager
	connections *connections.Service
	workspace   *workspace.Service
	log         *slog.Logger
}

// NewDashboardService constructs a DashboardService. sessions may be nil, in
// which case RunTile answers Unavailable; connections may be nil, in which
// case no connection counts as production.
func NewDashboardService(s *session.Manager, c *connections.Service, ws *workspace.Service, log *slog.Logger) *DashboardService {
	if log == nil {
		log = slog.Default()
	}
	return &DashboardService{sessions: s, connections: c, workspace: ws, log: log}
}
