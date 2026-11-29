package api

import (
	"log/slog"

	"github.com/doubledare704/queravue/core/internal/connections"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
)

// ExplainService implements queravuev1.ExplainServiceServer.
type ExplainService struct {
	queravuev1.UnimplementedExplainServiceServer

	sessions    *session.Manager
	connections *connections.Service
	log         *slog.Logger
}

// NewExplainService returns a ExplainService backed by s and c. connections may be
// nil, in which case no connection counts as production.
func NewExplainService(s *session.Manager, c *connections.Service, log *slog.Logger) *ExplainService {
	if log == nil {
		log = slog.Default()
	}
	return &ExplainService{sessions: s, connections: c, log: log}
}
