package assistant

import (
	"context"
	"errors"
	"math"
	"strings"
	"time"

	"github.com/anthropics/anthropic-sdk-go"
	"github.com/anthropics/anthropic-sdk-go/option"
)

// DefaultAnthropicModel is used when an Anthropic provider has no model set.
const DefaultAnthropicModel = anthropic.ModelClaudeOpus5_5

// DefaultAnthropicEffort is used when an Anthropic provider has no effort set.
const DefaultAnthropicEffort = "medium"

var anthropicEfforts = map[string]anthropic.BetaOutputConfigEffort{
	"low":    anthropic.BetaOutputConfigEffortLow,
	"medium": anthropic.BetaOutputConfigEffortMedium,
	"high":   anthropic.BetaOutputConfigEffortHigh,
	"xhigh":  anthropic.BetaOutputConfigEffortXhigh,
	"max":    anthropic.BetaOutputConfigEffortMax,
}

type anthropicProvider struct {
	client anthropic.Client
	model  string
	effort anthropic.BetaOutputConfigEffort
	key    string
}

func newAnthropic(cfg Config, key string) *anthropicProvider {
	opts := []option.RequestOption{option.WithAPIKey(key)}
	if cfg.BaseURL != "" {
		opts = append(opts, option.WithBaseURL(cfg.BaseURL))
	}
	model := cfg.Model
	if model == "" {
		model = DefaultAnthropicModel
	}
	effort := cfg.Effort
	if effort == "" {
		effort = DefaultAnthropicEffort
	}
	return &anthropicProvider{client: anthropic.NewClient(opts...), model: model, effort: anthropicEfforts[effort], key: key}
}

func (p *anthropicProvider) Models(ctx context.Context) ([]Model, error) {
	pager := p.client.Models.ListAutoPaging(ctx, anthropic.ModelListParams{})
	var out []Model
	for pager.Next() {
		m := pager.Current()
		out = append(out, Model{ID: m.ID, DisplayName: m.DisplayName})
	}
	if err := pager.Err(); err != nil {
		return nil, p.classify(ctx, err)
	}
	return out, nil
}

func (p *anthropicProvider) Test(ctx context.Context) error {
	if _, err := p.client.Models.Get(ctx, p.model, anthropic.ModelGetParams{}); err != nil {
		return p.classify(ctx, err)
	}
	return nil
}

func (p *anthropicProvider) Generate(ctx context.Context, pr Prompt, onDelta func(string)) (Result, error) {
	params := anthropic.BetaMessageNewParams{
		Model:     p.model,
		MaxTokens: defaultMaxTokens,
		System:    []anthropic.BetaTextBlockParam{{Text: pr.System}},
		Messages:  []anthropic.BetaMessageParam{anthropic.NewBetaUserMessage(anthropic.NewBetaTextBlock(pr.User))},
		OutputConfig: anthropic.BetaOutputConfigParam{
			Effort: p.effort,
			Format: anthropic.BetaJSONOutputFormatParam{Schema: replySchema},
		},
		Fallbacks: anthropic.BetaFallbacksParamOfDefault(),
		Betas:     []anthropic.AnthropicBeta{anthropic.AnthropicBetaServerSideFallback2026_07_01},
	}
	if pr.Schema != "" {
		params.System = append(params.System, anthropic.BetaTextBlockParam{Text: pr.Schema, CacheControl: anthropic.NewBetaCacheControlEphemeralParam()})
	}

	began := time.Now()
	stream := p.client.Beta.Messages.NewStreaming(ctx, params)
	defer func() { _ = stream.Close() }()
	var msg anthropic.BetaMessage
	var firstToken time.Duration
	for stream.Next() {
		ev := stream.Current()
		if err := msg.Accumulate(ev); err != nil {
			return Result{}, newError(ErrInvalidReply, "the provider stream was malformed", "")
		}
		if d, ok := ev.AsAny().(anthropic.BetaRawContentBlockDeltaEvent); ok && d.Delta.Text != "" {
			if firstToken == 0 {
				firstToken = time.Since(began)
			}
			onDelta(d.Delta.Text)
		}
	}
	if err := stream.Err(); err != nil {
		return Result{}, p.classify(ctx, err)
	}
	if msg.StopReason == anthropic.BetaStopReasonRefusal {
		return Result{}, newError(ErrRefused, "the model declined to answer", "Rephrase the request.")
	}
	if msg.StopReason == anthropic.BetaStopReasonMaxTokens {
		return Result{}, newError(ErrInvalidReply, "the reply was cut off", "Ask for something smaller.")
	}
	var text strings.Builder
	for _, block := range msg.Content {
		text.WriteString(block.Text)
	}
	reply, err := parseReply(text.String())
	if err != nil {
		return Result{}, err
	}
	return Result{Reply: reply, Usage: Usage{
		InputTokens:       Uint32(msg.Usage.InputTokens + msg.Usage.CacheReadInputTokens),
		OutputTokens:      Uint32(msg.Usage.OutputTokens),
		CachedInputTokens: Uint32(msg.Usage.CacheReadInputTokens),
		FirstTokenMillis:  Uint32(firstToken.Milliseconds()),
	}}, nil
}

func (p *anthropicProvider) classify(ctx context.Context, err error) error {
	if ctx.Err() != nil || errors.Is(err, context.Canceled) || errors.Is(err, context.DeadlineExceeded) {
		return err
	}
	msg := redact(err.Error(), p.key)
	var apiErr *anthropic.Error
	if !errors.As(err, &apiErr) {
		return newError(ErrUnreachable, msg, "Check the URL and your network.")
	}
	switch kind := string(apiErr.Type()); {
	case kind == "authentication_error" || kind == "permission_error" || apiErr.StatusCode == 401 || apiErr.StatusCode == 403:
		return newError(ErrAuth, msg, "Check the API key.")
	case kind == "rate_limit_error" || kind == "overloaded_error" || kind == "billing_error" || apiErr.StatusCode == 429:
		return newError(ErrRateLimited, msg, "Wait and try again, or check the account's limits.")
	case kind == "request_too_large" || apiErr.StatusCode == 413 || strings.Contains(msg, "prompt is too long"):
		return newError(ErrContextTooLarge, msg, "Ask about fewer tables.")
	case kind == "not_found_error" || apiErr.StatusCode == 404:
		return newError(ErrInvalid, msg, "Check the model id.")
	}
	return newError(ErrUnreachable, msg, "")
}

// Uint32 clamps n into the uint32 range.
func Uint32(n int64) uint32 {
	return uint32(min(max(n, 0), math.MaxUint32))
}
