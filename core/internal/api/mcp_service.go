package api

import queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"

// CapabilityMcp is reported by Hello once McpService is implemented.
const CapabilityMcp = "mcp"

// McpService answers Unimplemented until iteration 18 PR 3 and PR 4 land.
type McpService struct {
	queravuev1.UnimplementedMcpServiceServer
}

// NewMcpService returns the iteration 18 PR 0 stub.
func NewMcpService() *McpService {
	return &McpService{}
}
