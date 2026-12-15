package api

import queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"

// CapabilityAssistant is reported by Hello once AssistantService is implemented.
const CapabilityAssistant = "assistant"

// AssistantService answers Unimplemented until iteration 18 PR 5 and PR 6 land.
type AssistantService struct {
	queravuev1.UnimplementedAssistantServiceServer
}

// NewAssistantService returns the iteration 18 PR 0 stub.
func NewAssistantService() *AssistantService {
	return &AssistantService{}
}
