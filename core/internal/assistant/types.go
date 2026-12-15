// Package assistant holds the model providers behind AssistantService (ADR 0040).
package assistant

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
)

// Kind selects the provider API.
type Kind string

// Provider kinds.
const (
	KindAnthropic        Kind = "anthropic"
	KindOpenAICompatible Kind = "openai_compatible"
	KindOllama           Kind = "ollama"
)

// Config is one stored provider. The API key lives in the keychain.
type Config struct {
	ID          string   `json:"id"`
	Name        string   `json:"name"`
	Kind        Kind     `json:"kind"`
	BaseURL     string   `json:"base_url,omitempty"`
	Model       string   `json:"model,omitempty"`
	Effort      string   `json:"effort,omitempty"`
	Temperature *float64 `json:"temperature,omitempty"`

	HasKey bool `json:"-"`
	Local  bool `json:"-"`
}

// Model is one model a provider offers.
type Model struct {
	ID          string
	DisplayName string
}

// Prompt is the text sent for one request. Schema is the stable block marked
// for prompt caching where the API supports it.
type Prompt struct {
	System string
	Schema string
	User   string
}

// Reply is the structured final answer.
type Reply struct {
	SQL         string `json:"sql"`
	Explanation string `json:"explanation"`
	Notes       string `json:"notes"`
}

// Usage reports token counts for one request.
type Usage struct {
	InputTokens       uint32
	OutputTokens      uint32
	CachedInputTokens uint32
	FirstTokenMillis  uint32
}

// Result is a finished generation.
type Result struct {
	Reply Reply
	Usage Usage
}

// Provider talks to one model API.
type Provider interface {
	Models(ctx context.Context) ([]Model, error)
	// Generate streams text deltas to onDelta and returns the parsed reply.
	Generate(ctx context.Context, p Prompt, onDelta func(string)) (Result, error)
	// Test sends a minimal request that checks the URL, key and model.
	Test(ctx context.Context) error
}

// ErrorKind classifies a failure the user can act on.
type ErrorKind int

// Error kinds, mirroring AssistantErrorKind.
const (
	ErrAuth ErrorKind = iota + 1
	ErrRateLimited
	ErrRefused
	ErrContextTooLarge
	ErrUnreachable
	ErrInvalidReply
	ErrProviderNotFound
	ErrInvalid
)

// Error is a typed assistant failure. Message never holds the API key.
type Error struct {
	Kind    ErrorKind
	Message string
	Hint    string
}

func (e *Error) Error() string { return e.Message }

func newError(kind ErrorKind, message, hint string) *Error {
	return &Error{Kind: kind, Message: message, Hint: hint}
}

// AsError returns the typed error in err, if any.
func AsError(err error) (*Error, bool) {
	var e *Error
	return e, errors.As(err, &e)
}

func redact(s, key string) string {
	if key == "" {
		return s
	}
	return strings.ReplaceAll(s, key, "***")
}

const (
	defaultMaxTokens = 4096
	replySchemaName  = "assistant_reply"
)

var replySchema = map[string]any{
	"type": "object",
	"properties": map[string]any{
		"sql":         map[string]any{"type": "string"},
		"explanation": map[string]any{"type": "string"},
		"notes":       map[string]any{"type": "string"},
	},
	"required":             []string{"sql", "explanation", "notes"},
	"additionalProperties": false,
}

func parseReply(text string) (Reply, error) {
	var r Reply
	if err := json.Unmarshal([]byte(text), &r); err != nil {
		return Reply{}, newError(ErrInvalidReply, "the reply is not the expected JSON", "Try again or pick another model.")
	}
	if r.SQL == "" && r.Explanation == "" {
		return Reply{}, newError(ErrInvalidReply, "the reply has neither sql nor explanation", "Try again or pick another model.")
	}
	return r, nil
}
