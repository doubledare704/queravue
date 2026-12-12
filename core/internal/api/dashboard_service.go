package api

import (
	"log/slog"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/dashboard"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

// CapabilityDashboards is reported by Hello once DashboardService is implemented.
const CapabilityDashboards = "dashboards"

// DashboardService implements queravuev1.DashboardServiceServer. RunTile is in
// dashboard_tile.go; the file and starter RPCs are in dashboard_file.go.
type DashboardService struct {
	queravuev1.UnimplementedDashboardServiceServer
	sessions    *session.Manager
	connections *connections.Service
	workspace   *workspace.Service
	store       *dashboard.Store
	log         *slog.Logger
}

// NewDashboardService constructs a DashboardService. sessions may be nil, in
// which case RunTile answers Unavailable; connections may be nil, in which
// case no connection counts as production.
func NewDashboardService(s *session.Manager, c *connections.Service, ws *workspace.Service, log *slog.Logger) *DashboardService {
	if log == nil {
		log = slog.Default()
	}
	svc := &DashboardService{sessions: s, connections: c, workspace: ws, log: log}
	if ws != nil {
		svc.store = dashboard.NewStore(ws)
	}
	return svc
}
