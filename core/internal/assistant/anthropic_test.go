package assistant

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

const canaryKey = "sk-ant-canary-0123456789"

func sse(w io.Writer, event, data string) {
	_, _ = fmt.Fprintf(w, "event: %s\ndata: %s\n\n", event, data)
	if f, ok := w.(http.Flusher); ok {
		f.Flush()
	}
}

func streamMessage(w http.ResponseWriter, stopReason string, parts ...string) {
	w.Header().Set("Content-Type", "text/event-stream")
	sse(w, "message_start", `{"type":"message_start","message":{"id":"msg_1","type":"message","role":"assistant","model":"claude-opus-5-5","content":[],"stop_reason":null,"stop_sequence":null,"usage":{"input_tokens":100,"output_tokens":1,"cache_read_input_tokens":700}}}`)
	sse(w, "content_block_start", `{"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}`)
	for _, p := range parts {
		b, _ := json.Marshal(p)
		sse(w, "content_block_delta", fmt.Sprintf(`{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":%s}}`, b))
	}
	sse(w, "content_block_stop", `{"type":"content_block_stop","index":0}`)
	sse(w, "message_delta", fmt.Sprintf(`{"type":"message_delta","delta":{"stop_reason":%q,"stop_sequence":null},"usage":{"output_tokens":42}}`, stopReason))
	sse(w, "message_stop", `{"type":"message_stop"}`)
}

func anthropicProviderFor(srv *httptest.Server, cfg Config) *anthropicProvider {
	cfg.BaseURL = srv.URL
	return newAnthropic(cfg, canaryKey)
}

func TestAnthropicGenerateStreamsStructuredReply(t *testing.T) {
	var body map[string]any
	var betaHeader string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		betaHeader = r.Header.Get("anthropic-beta")
		_ = json.NewDecoder(r.Body).Decode(&body)
		streamMessage(w, "end_turn", `{"sql":"SELECT 1",`, `"explanation":"one","notes":""}`)
	}))
	defer srv.Close()

	var deltas []string
	res, err := anthropicProviderFor(srv, Config{}).Generate(context.Background(),
		Prompt{System: "sys", Schema: "schema", User: "q"}, func(s string) { deltas = append(deltas, s) })
	if err != nil {
		t.Fatal(err)
	}
	if res.Reply.SQL != "SELECT 1" || res.Reply.Explanation != "one" || len(deltas) != 2 {
		t.Fatalf("reply %+v deltas %v", res.Reply, deltas)
	}
	if res.Usage.CachedInputTokens != 700 || res.Usage.OutputTokens != 42 || res.Usage.InputTokens != 800 {
		t.Fatalf("usage %+v", res.Usage)
	}
	if body["model"] != DefaultAnthropicModel || body["stream"] != true || body["fallbacks"] != "default" {
		t.Fatalf("request %v", body)
	}
	if !strings.Contains(betaHeader, "server-side-fallback") {
		t.Fatalf("beta header %q", betaHeader)
	}
	out := body["output_config"].(map[string]any)
	if out["effort"] != DefaultAnthropicEffort || out["format"].(map[string]any)["type"] != "json_schema" {
		t.Fatalf("output_config %v", out)
	}
	system := body["system"].([]any)
	if len(system) != 2 || system[1].(map[string]any)["cache_control"] == nil {
		t.Fatalf("schema block is not cache-marked: %v", system)
	}
}

func TestAnthropicRefusalIsTyped(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		streamMessage(w, "refusal", `{"sql":"`)
	}))
	defer srv.Close()
	_, err := anthropicProviderFor(srv, Config{}).Generate(context.Background(), Prompt{User: "q"}, func(string) {})
	if e, ok := AsError(err); !ok || e.Kind != ErrRefused {
		t.Fatalf("err = %v", err)
	}
}

func TestAnthropicInvalidReply(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		streamMessage(w, "end_turn", `not json`)
	}))
	defer srv.Close()
	_, err := anthropicProviderFor(srv, Config{}).Generate(context.Background(), Prompt{User: "q"}, func(string) {})
	if e, ok := AsError(err); !ok || e.Kind != ErrInvalidReply {
		t.Fatalf("err = %v", err)
	}
}

func TestAnthropicErrorKindsAndKeyNeverLeaks(t *testing.T) {
	cases := []struct {
		status  int
		errType string
		message string
		want    ErrorKind
	}{
		{401, "authentication_error", "bad key", ErrAuth},
		{429, "rate_limit_error", "slow down", ErrRateLimited},
		{400, "invalid_request_error", "prompt is too long: 300000 tokens", ErrContextTooLarge},
		{404, "not_found_error", "model: nope", ErrInvalid},
	}
	for _, tc := range cases {
		t.Run(tc.errType, func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.Header().Set("Content-Type", "application/json")
				w.Header().Set("Retry-After", "0")
				w.WriteHeader(tc.status)
				_, _ = fmt.Fprintf(w, `{"type":"error","error":{"type":%q,"message":%q}}`, tc.errType, tc.message+" "+r.Header.Get("X-Api-Key"))
			}))
			defer srv.Close()
			p := anthropicProviderFor(srv, Config{})
			_, err := p.Generate(context.Background(), Prompt{User: "q"}, func(string) {})
			e, ok := AsError(err)
			if !ok || e.Kind != tc.want {
				t.Fatalf("err = %v, want kind %d", err, tc.want)
			}
			if strings.Contains(e.Message+e.Hint, canaryKey) {
				t.Fatalf("key leaked: %q", e.Message)
			}
		})
	}
}

func TestAnthropicCancelStopsRequest(t *testing.T) {
	ended := make(chan struct{})
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		streamMessage(w, "end_turn", `{"sql":"`)
		w.Header().Set("Content-Type", "text/event-stream")
		<-r.Context().Done()
		close(ended)
	}))
	defer srv.Close()
	ctx, cancel := context.WithCancel(context.Background())
	_, err := anthropicProviderFor(srv, Config{}).Generate(ctx, Prompt{User: "q"}, func(string) { cancel() })
	if err == nil || ctx.Err() == nil {
		t.Fatalf("err = %v", err)
	}
	select {
	case <-ended:
	case <-time.After(2 * time.Second):
		t.Fatal("server never saw the request end")
	}
}

func TestAnthropicModelsAndTest(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch r.URL.Path {
		case "/v1/models":
			_, _ = fmt.Fprint(w, `{"data":[{"id":"claude-opus-5-5","display_name":"Claude Opus 5.5","type":"model","created_at":"2026-01-01T00:00:00Z"}],"has_more":false,"first_id":"a","last_id":"a"}`)
		case "/v1/models/claude-opus-5-5":
			_, _ = fmt.Fprint(w, `{"id":"claude-opus-5-5","display_name":"Claude Opus 5.5","type":"model","created_at":"2026-01-01T00:00:00Z"}`)
		default:
			w.WriteHeader(404)
			_, _ = fmt.Fprint(w, `{"type":"error","error":{"type":"not_found_error","message":"model"}}`)
		}
	}))
	defer srv.Close()
	models, err := anthropicProviderFor(srv, Config{}).Models(context.Background())
	if err != nil || len(models) != 1 || models[0].DisplayName != "Claude Opus 5.5" {
		t.Fatalf("models %v err %v", models, err)
	}
	if err := anthropicProviderFor(srv, Config{}).Test(context.Background()); err != nil {
		t.Fatal(err)
	}
	if e, _ := AsError(anthropicProviderFor(srv, Config{Model: "missing"}).Test(context.Background())); e == nil || e.Kind != ErrInvalid {
		t.Fatalf("unknown model: %v", e)
	}
}
