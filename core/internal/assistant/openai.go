package assistant

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

// OllamaBaseURL is the Ollama preset's API base.
const OllamaBaseURL = "http://localhost:11434/v1"

// ollamaDefaultEffort stops thinking models from reasoning for tens of seconds before the first token (S1).
const ollamaDefaultEffort = "none"

const (
	openAIDefaultBaseURL = "https://api.openai.com/v1"
	maxErrorBody         = 4 << 10
	maxScanLine          = 1 << 20
)

type openAIProvider struct {
	http        *http.Client
	baseURL     string
	model       string
	effort      string
	temperature *float64
	key         string
	ollama      bool
}

func newOpenAI(cfg Config, key string, client *http.Client) *openAIProvider {
	base := strings.TrimRight(cfg.BaseURL, "/")
	effort := cfg.Effort
	if cfg.Kind == KindOllama {
		if base == "" {
			base = OllamaBaseURL
		}
		if effort == "" {
			effort = ollamaDefaultEffort
		}
	}
	if base == "" {
		base = openAIDefaultBaseURL
	}
	return &openAIProvider{http: client, baseURL: base, model: cfg.Model, effort: effort, temperature: cfg.Temperature, key: key, ollama: cfg.Kind == KindOllama}
}

func (p *openAIProvider) do(ctx context.Context, method, url string, body []byte) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, method, url, bytes.NewReader(body))
	if err != nil {
		return nil, newError(ErrInvalid, "invalid provider URL", "Check the base URL.")
	}
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	if p.key != "" {
		req.Header.Set("Authorization", "Bearer "+p.key)
	}
	resp, err := p.http.Do(req)
	if err != nil {
		if ctx.Err() != nil {
			return nil, fmt.Errorf("assistant: %w", ctx.Err())
		}
		return nil, newError(ErrUnreachable, redact(err.Error(), p.key), "Check the URL and that the server is running.")
	}
	if resp.StatusCode/100 != 2 {
		defer func() { _ = resp.Body.Close() }()
		b, _ := io.ReadAll(io.LimitReader(resp.Body, maxErrorBody))
		return nil, p.statusError(resp.StatusCode, string(b))
	}
	return resp, nil
}

func (p *openAIProvider) statusError(status int, body string) error {
	msg := redact(fmt.Sprintf("provider answered %d: %s", status, strings.TrimSpace(body)), p.key)
	lower := strings.ToLower(body)
	switch {
	case status == http.StatusUnauthorized || status == http.StatusForbidden:
		return newError(ErrAuth, msg, "Check the API key.")
	case status == http.StatusTooManyRequests:
		return newError(ErrRateLimited, msg, "Wait and try again, or check the account's limits.")
	case status == http.StatusRequestEntityTooLarge || strings.Contains(lower, "context length") || strings.Contains(lower, "context_length") || strings.Contains(lower, "maximum context"):
		return newError(ErrContextTooLarge, msg, "Ask about fewer tables.")
	case status == http.StatusNotFound || status == http.StatusBadRequest:
		return newError(ErrInvalid, msg, "Check the base URL and model id.")
	}
	return newError(ErrUnreachable, msg, "")
}

func (p *openAIProvider) Models(ctx context.Context) ([]Model, error) {
	if p.ollama {
		return p.ollamaModels(ctx)
	}
	resp, err := p.do(ctx, http.MethodGet, p.baseURL+"/models", nil)
	if err != nil {
		return nil, err
	}
	defer func() { _ = resp.Body.Close() }()
	var list struct {
		Data []struct {
			ID string `json:"id"`
		} `json:"data"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&list); err != nil {
		return nil, newError(ErrInvalidReply, "the models list is not valid JSON", "")
	}
	out := make([]Model, len(list.Data))
	for i, m := range list.Data {
		out[i] = Model{ID: m.ID}
	}
	return out, nil
}

func (p *openAIProvider) ollamaModels(ctx context.Context) ([]Model, error) {
	resp, err := p.do(ctx, http.MethodGet, strings.TrimSuffix(p.baseURL, "/v1")+"/api/tags", nil)
	if err != nil {
		return nil, err
	}
	defer func() { _ = resp.Body.Close() }()
	var tags struct {
		Models []struct {
			Name string `json:"name"`
		} `json:"models"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&tags); err != nil {
		return nil, newError(ErrInvalidReply, "the models list is not valid JSON", "")
	}
	out := make([]Model, len(tags.Models))
	for i, m := range tags.Models {
		out[i] = Model{ID: m.Name, DisplayName: m.Name}
	}
	return out, nil
}

func (p *openAIProvider) chatBody(messages []map[string]string, stream bool, maxTokens int) ([]byte, error) {
	if p.model == "" {
		return nil, newError(ErrInvalid, "model is not set", "Pick a model.")
	}
	body := map[string]any{"model": p.model, "messages": messages, "stream": stream}
	if stream {
		body["stream_options"] = map[string]any{"include_usage": true}
		body["response_format"] = map[string]any{
			"type":        "json_schema",
			"json_schema": map[string]any{"name": replySchemaName, "strict": true, "schema": replySchema},
		}
	}
	if maxTokens > 0 {
		body["max_tokens"] = maxTokens
	}
	if p.effort != "" {
		body["reasoning_effort"] = p.effort
	}
	if p.temperature != nil {
		body["temperature"] = *p.temperature
	}
	b, err := json.Marshal(body)
	if err != nil {
		return nil, newError(ErrInvalid, "request could not be encoded", "")
	}
	return b, nil
}

func (p *openAIProvider) Test(ctx context.Context) error {
	body, err := p.chatBody([]map[string]string{{"role": "user", "content": "ping"}}, false, 1)
	if err != nil {
		return err
	}
	resp, err := p.do(ctx, http.MethodPost, p.baseURL+"/chat/completions", body)
	if err != nil {
		return err
	}
	_ = resp.Body.Close()
	return nil
}

type chatChunk struct {
	Choices []struct {
		Delta struct {
			Content string `json:"content"`
		} `json:"delta"`
		FinishReason string `json:"finish_reason"`
	} `json:"choices"`
	Usage *struct {
		PromptTokens        uint32 `json:"prompt_tokens"`
		CompletionTokens    uint32 `json:"completion_tokens"`
		PromptTokensDetails struct {
			CachedTokens uint32 `json:"cached_tokens"`
		} `json:"prompt_tokens_details"`
	} `json:"usage"`
}

func (p *openAIProvider) Generate(ctx context.Context, pr Prompt, onDelta func(string)) (Result, error) {
	system := strings.TrimSpace(pr.System + "\n\n" + pr.Schema)
	body, err := p.chatBody([]map[string]string{
		{"role": "system", "content": system},
		{"role": "user", "content": pr.User},
	}, true, defaultMaxTokens)
	if err != nil {
		return Result{}, err
	}
	began := time.Now()
	resp, err := p.do(ctx, http.MethodPost, p.baseURL+"/chat/completions", body)
	if err != nil {
		return Result{}, err
	}
	defer func() { _ = resp.Body.Close() }()

	var text strings.Builder
	var usage Usage
	var finish string
	sc := bufio.NewScanner(resp.Body)
	sc.Buffer(nil, maxScanLine)
	for sc.Scan() {
		data, ok := strings.CutPrefix(sc.Text(), "data:")
		data = strings.TrimSpace(data)
		if !ok || data == "" || data == "[DONE]" {
			continue
		}
		var chunk chatChunk
		if err := json.Unmarshal([]byte(data), &chunk); err != nil {
			return Result{}, newError(ErrInvalidReply, "the provider stream was malformed", "")
		}
		if chunk.Usage != nil {
			usage.InputTokens, usage.OutputTokens = chunk.Usage.PromptTokens, chunk.Usage.CompletionTokens
			usage.CachedInputTokens = chunk.Usage.PromptTokensDetails.CachedTokens
		}
		for _, c := range chunk.Choices {
			if c.Delta.Content != "" {
				if usage.FirstTokenMillis == 0 {
					usage.FirstTokenMillis = Uint32(max(time.Since(began).Milliseconds(), 1))
				}
				text.WriteString(c.Delta.Content)
				onDelta(c.Delta.Content)
			}
			if c.FinishReason != "" {
				finish = c.FinishReason
			}
		}
	}
	if err := sc.Err(); err != nil {
		if ctx.Err() != nil {
			return Result{}, fmt.Errorf("assistant: %w", ctx.Err())
		}
		if errors.Is(err, bufio.ErrTooLong) {
			return Result{}, newError(ErrInvalidReply, "the provider stream was malformed", "")
		}
		return Result{}, newError(ErrUnreachable, redact(err.Error(), p.key), "The connection dropped mid-reply.")
	}
	switch finish {
	case "content_filter":
		return Result{}, newError(ErrRefused, "the model declined to answer", "Rephrase the request.")
	case "length":
		return Result{}, newError(ErrInvalidReply, "the reply was cut off", "Ask for something smaller.")
	}
	reply, err := parseReply(text.String())
	if err != nil {
		return Result{}, err
	}
	return Result{Reply: reply, Usage: usage}, nil
}
