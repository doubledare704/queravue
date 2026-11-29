package api

import (
	"log/slog"

	"github.com/doubledare704/queravue/core/internal/connections"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
)

// MonitorService implements queravuev1.MonitorServiceServer.
type MonitorService struct {
	queravuev1.UnimplementedMonitorServiceServer

	sessions    *session.Manager
	connections *connections.Service
	log         *slog.Logger
}

// NewMonitorService returns a MonitorService backed by s and c. connections may be
// nil, in which case no connection counts as production.
func NewMonitorService(s *session.Manager, c *connections.Service, log *slog.Logger) *MonitorService {
	if log == nil {
		log = slog.Default()
	}
	return &MonitorService{sessions: s, connections: c, log: log}
}
