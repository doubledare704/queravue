package api

import queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"

// CapabilityDashboards is reported by Hello once DashboardService is implemented.
const CapabilityDashboards = "dashboards"

// DashboardService implements queravuev1.DashboardServiceServer. Every RPC
// answers Unimplemented until iteration 17 PR 1 and PR 2 land.
type DashboardService struct {
	queravuev1.UnimplementedDashboardServiceServer
}

// NewDashboardService constructs a DashboardService.
func NewDashboardService() *DashboardService {
	return &DashboardService{}
}
