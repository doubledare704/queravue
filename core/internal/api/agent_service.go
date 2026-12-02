package api

import queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"

// AgentService implements queravuev1.AgentServiceServer. Every RPC is
// UNIMPLEMENTED until the agent process lands.
type AgentService struct {
	queravuev1.UnimplementedAgentServiceServer
}

// NewAgentService returns the stub AgentService.
func NewAgentService() *AgentService { return &AgentService{} }
