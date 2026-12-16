package api

import (
	"context"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/assistant"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
)

// CapabilityAssistant means AssistantService can generate.
const CapabilityAssistant = "assistant"

const providerCallTimeout = 30 * time.Second

// AssistantService configures providers and answers questions from cached schema metadata.
type AssistantService struct {
	queravuev1.UnimplementedAssistantServiceServer
	registry *assistant.Registry
	sessions *session.Manager
	source   assistant.Source
}

// NewAssistantService returns the service over registry.
func NewAssistantService(registry *assistant.Registry) *AssistantService {
	return &AssistantService{registry: registry}
}

var kindToProto = map[assistant.Kind]queravuev1.AssistantProviderKind{
	assistant.KindAnthropic:        queravuev1.AssistantProviderKind_ASSISTANT_PROVIDER_KIND_ANTHROPIC,
	assistant.KindOpenAICompatible: queravuev1.AssistantProviderKind_ASSISTANT_PROVIDER_KIND_OPENAI_COMPATIBLE,
	assistant.KindOllama:           queravuev1.AssistantProviderKind_ASSISTANT_PROVIDER_KIND_OLLAMA,
}

var errorKindToProto = map[assistant.ErrorKind]queravuev1.AssistantErrorKind{
	assistant.ErrAuth:             queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_AUTH,
	assistant.ErrRateLimited:      queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_RATE_LIMITED,
	assistant.ErrRefused:          queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_REFUSED,
	assistant.ErrContextTooLarge:  queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_CONTEXT_TOO_LARGE,
	assistant.ErrUnreachable:      queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_UNREACHABLE,
	assistant.ErrInvalidReply:     queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_INVALID_REPLY,
	assistant.ErrProviderNotFound: queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_PROVIDER_NOT_FOUND,
	assistant.ErrInvalid:          queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_INVALID,
}

func protoKindToKind(k queravuev1.AssistantProviderKind) assistant.Kind {
	for kind, p := range kindToProto {
		if p == k {
			return kind
		}
	}
	return ""
}

func providerToProto(c assistant.Config) *queravuev1.AssistantProvider {
	return &queravuev1.AssistantProvider{
		Id: c.ID, Name: c.Name, Kind: kindToProto[c.Kind], BaseUrl: c.BaseURL, Model: c.Model,
		Effort: c.Effort, Temperature: c.Temperature, HasApiKey: c.HasKey, Local: c.Local,
	}
}

// assistantFailure returns a gRPC error for a cancelled call or an unexpected failure,
// and the in-band error for a typed one.
func assistantFailure(ctx context.Context, err error) (*queravuev1.AssistantError, error) {
	if e, ok := assistant.AsError(err); ok {
		return &queravuev1.AssistantError{Kind: errorKindToProto[e.Kind], Message: e.Message, Hint: e.Hint}, nil
	}
	if ctx.Err() != nil {
		return nil, status.FromContextError(ctx.Err()).Err()
	}
	return nil, status.Errorf(codes.Internal, "assistant: %v", err)
}

// ListProviders implements AssistantServiceServer.
func (s *AssistantService) ListProviders(context.Context, *queravuev1.ListProvidersRequest) (*queravuev1.ListProvidersResponse, error) {
	configs, err := s.registry.List()
	if err != nil {
		return nil, status.Errorf(codes.Internal, "assistant: %v", err)
	}
	out := &queravuev1.ListProvidersResponse{}
	for _, c := range configs {
		out.Providers = append(out.Providers, providerToProto(c))
	}
	return out, nil
}

// SaveProvider implements AssistantServiceServer.
func (s *AssistantService) SaveProvider(ctx context.Context, req *queravuev1.SaveProviderRequest) (*queravuev1.SaveProviderResponse, error) {
	p := req.GetProvider()
	cfg := assistant.Config{
		ID: p.GetId(), Name: p.GetName(), Kind: protoKindToKind(p.GetKind()), BaseURL: p.GetBaseUrl(),
		Model: p.GetModel(), Effort: p.GetEffort(), Temperature: p.Temperature,
	}
	saved, err := s.registry.Save(cfg, req.ApiKey, req.GetClearApiKey())
	if err != nil {
		perr, gerr := assistantFailure(ctx, err)
		return &queravuev1.SaveProviderResponse{Error: perr}, gerr
	}
	return &queravuev1.SaveProviderResponse{Provider: providerToProto(saved)}, nil
}

// DeleteProvider implements AssistantServiceServer.
func (s *AssistantService) DeleteProvider(ctx context.Context, req *queravuev1.DeleteProviderRequest) (*queravuev1.DeleteProviderResponse, error) {
	if err := s.registry.Delete(req.GetId()); err != nil {
		perr, gerr := assistantFailure(ctx, err)
		return &queravuev1.DeleteProviderResponse{Error: perr}, gerr
	}
	return &queravuev1.DeleteProviderResponse{}, nil
}

// TestProvider implements AssistantServiceServer.
func (s *AssistantService) TestProvider(ctx context.Context, req *queravuev1.TestProviderRequest) (*queravuev1.TestProviderResponse, error) {
	p, err := s.registry.Provider(req.GetId())
	if err == nil {
		callCtx, cancel := context.WithTimeout(ctx, providerCallTimeout)
		defer cancel()
		began := time.Now()
		if err = p.Test(callCtx); err == nil {
			return &queravuev1.TestProviderResponse{Ok: true, LatencyMs: assistant.Uint32(time.Since(began).Milliseconds())}, nil
		}
		if callCtx.Err() != nil && ctx.Err() == nil {
			err = assistantTimeout()
		}
	}
	perr, gerr := assistantFailure(ctx, err)
	return &queravuev1.TestProviderResponse{Error: perr}, gerr
}

// ListModels implements AssistantServiceServer.
func (s *AssistantService) ListModels(ctx context.Context, req *queravuev1.ListModelsRequest) (*queravuev1.ListModelsResponse, error) {
	p, err := s.registry.Provider(req.GetProviderId())
	if err == nil {
		callCtx, cancel := context.WithTimeout(ctx, providerCallTimeout)
		defer cancel()
		var models []assistant.Model
		if models, err = p.Models(callCtx); err == nil {
			out := &queravuev1.ListModelsResponse{}
			for _, m := range models {
				out.Models = append(out.Models, &queravuev1.AssistantModel{Id: m.ID, DisplayName: m.DisplayName})
			}
			return out, nil
		}
		if callCtx.Err() != nil && ctx.Err() == nil {
			err = assistantTimeout()
		}
	}
	perr, gerr := assistantFailure(ctx, err)
	return &queravuev1.ListModelsResponse{Error: perr}, gerr
}

func assistantTimeout() error {
	return &assistant.Error{Kind: assistant.ErrUnreachable, Message: "the provider did not answer in time", Hint: "Check the URL and that the server is running."}
}
