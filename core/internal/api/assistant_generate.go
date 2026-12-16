package api

import (
	"context"
	"fmt"
	"time"

	"github.com/doubledare704/queravue/core/internal/assistant"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
)

const generateTimeout = 3 * time.Minute

// SetContextSource connects the service to the sessions and catalogs that supply schema context.
func (s *AssistantService) SetContextSource(sessions *session.Manager, src assistant.Source) {
	s.sessions = sessions
	s.source = src
}

func (s *AssistantService) buildContext(ctx context.Context, req *queravuev1.AssistantRequest) (assistant.Context, error) {
	if !assistant.Valid(req.GetTask()) {
		return assistant.Context{}, &assistant.Error{Kind: assistant.ErrInvalid, Message: "task: choose generate, explain, optimize or fix"}
	}
	if s.sessions == nil {
		return assistant.Context{}, &assistant.Error{Kind: assistant.ErrInvalid, Message: "the assistant has no schema source"}
	}
	sess, err := getSession(s.sessions, req.GetSessionId())
	if err != nil {
		return assistant.Context{}, err
	}
	if isProduction(ctx, s.source.Connections, sess.ConnectionID) {
		return assistant.Context{}, &assistant.Error{Kind: assistant.ErrRefused, Message: "the assistant is off on production connections", Hint: "Use a non-production connection."}
	}
	q := assistant.Question{Task: req.GetTask(), Prompt: req.GetPrompt(), Query: req.GetQueryText(), Error: req.GetErrorText(), Plan: req.GetPlan()}
	cat, scrub, err := s.source.Load(ctx, sess, q)
	if err != nil {
		return assistant.Context{}, err
	}
	return assistant.Build(cat, q, scrub), nil
}

// PreviewContext implements AssistantServiceServer.
func (s *AssistantService) PreviewContext(ctx context.Context, req *queravuev1.PreviewContextRequest) (*queravuev1.PreviewContextResponse, error) {
	r := req.GetRequest()
	cfg, err := s.registry.Get(r.GetProviderId())
	var built assistant.Context
	if err == nil {
		built, err = s.buildContext(ctx, r)
	}
	if err != nil {
		if _, typed := assistant.AsError(err); !typed && ctx.Err() == nil {
			return nil, err
		}
		perr, gerr := assistantFailure(ctx, err)
		return &queravuev1.PreviewContextResponse{Error: perr}, gerr
	}
	out := &queravuev1.PreviewContextResponse{
		Tables: built.Tables, EstimatedTokens: assistant.Uint32(int64(built.EstimatedTokens)), Local: cfg.Local,
	}
	for _, sec := range built.Sections {
		out.Sections = append(out.Sections, &queravuev1.ContextSection{Title: sec.Title, Text: sec.Text})
	}
	return out, nil
}

// Generate implements AssistantServiceServer.
func (s *AssistantService) Generate(req *queravuev1.GenerateRequest, stream queravuev1.AssistantService_GenerateServer) error {
	ctx, cancel := context.WithTimeout(stream.Context(), generateTimeout)
	defer cancel()
	send := func(m *queravuev1.GenerateResponse) error {
		if err := stream.Send(m); err != nil {
			return fmt.Errorf("assistant: send: %w", err)
		}
		return nil
	}
	result, err := s.generate(ctx, req.GetRequest(), func(text string) error {
		return send(&queravuev1.GenerateResponse{Event: &queravuev1.GenerateResponse_Delta{Delta: text}})
	})
	if err != nil {
		if ctx.Err() != nil && stream.Context().Err() == nil {
			err = assistantTimeout()
		}
		perr, gerr := assistantFailure(stream.Context(), err)
		if gerr != nil {
			return gerr
		}
		return send(&queravuev1.GenerateResponse{Event: &queravuev1.GenerateResponse_Error{Error: perr}})
	}
	r, u := result.Reply, result.Usage
	if err := send(&queravuev1.GenerateResponse{Event: &queravuev1.GenerateResponse_Final{
		Final: &queravuev1.AssistantReply{Sql: r.SQL, Explanation: r.Explanation, Notes: r.Notes},
	}}); err != nil {
		return err
	}
	return send(&queravuev1.GenerateResponse{Event: &queravuev1.GenerateResponse_Usage{Usage: &queravuev1.AssistantUsage{
		InputTokens: u.InputTokens, OutputTokens: u.OutputTokens, CachedInputTokens: u.CachedInputTokens, FirstTokenMs: u.FirstTokenMillis,
	}}})
}

func (s *AssistantService) generate(ctx context.Context, req *queravuev1.AssistantRequest, onDelta func(string) error) (assistant.Result, error) {
	provider, err := s.registry.Provider(req.GetProviderId())
	if err != nil {
		return assistant.Result{}, err
	}
	built, err := s.buildContext(ctx, req)
	if err != nil {
		return assistant.Result{}, err
	}
	var sendErr error
	result, err := provider.Generate(ctx, built.Prompt, func(text string) {
		if sendErr == nil {
			sendErr = onDelta(text)
		}
	})
	if err == nil {
		err = sendErr
	}
	return result, err
}
