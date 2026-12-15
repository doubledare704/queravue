// Package anthropic is the anthropic-sdk-go part of spike S1, run against a replaying httptest server.
package anthropic

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/anthropics/anthropic-sdk-go"
	"github.com/anthropics/anthropic-sdk-go/option"
)

type generated struct {
	SQL         string `json:"sql"`
	Explanation string `json:"explanation"`
}

var generatedSchema = map[string]any{
	"type": "object",
	"properties": map[string]any{
		"sql":         map[string]any{"type": "string"},
		"explanation": map[string]any{"type": "string"},
	},
	"required":             []string{"sql", "explanation"},
	"additionalProperties": false,
}

func sse(w io.Writer, event string, data string) {
	fmt.Fprintf(w, "event: %s\ndata: %s\n\n", event, data)
	if f, ok := w.(http.Flusher); ok {
		f.Flush()
	}
}

func messageStart(w io.Writer) {
	sse(w, "message_start", `{"type":"message_start","message":{"id":"msg_1","type":"message","role":"assistant","model":"claude-sonnet-5-5","content":[],"stop_reason":null,"stop_sequence":null,"usage":{"input_tokens":812,"output_tokens":1}}}`)
	sse(w, "content_block_start", `{"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}`)
}

func textDelta(w io.Writer, s string) {
	b, _ := json.Marshal(s)
	sse(w, "content_block_delta", fmt.Sprintf(`{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":%s}}`, b))
}

func messageEnd(w io.Writer, stopReason string) {
	sse(w, "content_block_stop", `{"type":"content_block_stop","index":0}`)
	sse(w, "message_delta", fmt.Sprintf(`{"type":"message_delta","delta":{"stop_reason":%q,"stop_sequence":null},"usage":{"output_tokens":42}}`, stopReason))
	sse(w, "message_stop", `{"type":"message_stop"}`)
}

func newClient(url string, opts ...option.RequestOption) anthropic.Client {
	return anthropic.NewClient(append([]option.RequestOption{option.WithBaseURL(url), option.WithAPIKey("sk-ant-spike-canary")}, opts...)...)
}

func params() anthropic.MessageNewParams {
	return anthropic.MessageNewParams{
		Model:     anthropic.ModelClaudeSonnet5_5,
		MaxTokens: 1024,
		System:    []anthropic.TextBlockParam{{Text: "Write one SQL statement for the schema given."}},
		Messages:  []anthropic.MessageParam{anthropic.NewUserMessage(anthropic.NewTextBlock("top 10 customers by revenue"))},
		OutputConfig: anthropic.OutputConfigParam{
			Format: anthropic.JSONOutputFormatParam{Schema: generatedSchema},
		},
	}
}

func TestStreamingStructuredOutput(t *testing.T) {
	var body []byte
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, _ = io.ReadAll(r.Body)
		w.Header().Set("Content-Type", "text/event-stream")
		messageStart(w)
		for _, part := range []string{`{"sql":"SELECT c.name, SUM(o.total) AS revenue `, `FROM customers c JOIN orders o ON o.customer_id = c.id `, `GROUP BY c.name ORDER BY revenue DESC LIMIT 10",`, `"explanation":"Sums order totals per customer."}`} {
			textDelta(w, part)
			time.Sleep(5 * time.Millisecond)
		}
		messageEnd(w, "end_turn")
	}))
	defer srv.Close()

	client := newClient(srv.URL)
	began := time.Now()
	stream := client.Messages.NewStreaming(context.Background(), params())
	var msg anthropic.Message
	var firstDelta time.Duration
	var deltas int
	for stream.Next() {
		ev := stream.Current()
		if err := msg.Accumulate(ev); err != nil {
			t.Fatal(err)
		}
		if d, ok := ev.AsAny().(anthropic.ContentBlockDeltaEvent); ok {
			if deltas == 0 {
				firstDelta = time.Since(began)
			}
			deltas++
			_ = d.Delta.Text
		}
	}
	if err := stream.Err(); err != nil {
		t.Fatal(err)
	}
	var out generated
	if err := json.Unmarshal([]byte(msg.Content[0].Text), &out); err != nil {
		t.Fatalf("reply is not the schema's JSON: %v", err)
	}
	if !strings.HasPrefix(out.SQL, "SELECT") || out.Explanation == "" || msg.StopReason != anthropic.StopReasonEndTurn {
		t.Fatalf("out %+v stop %q", out, msg.StopReason)
	}
	if !strings.Contains(string(body), `"output_config":{"format":{"schema":`) || !strings.Contains(string(body), `"type":"json_schema"`) {
		t.Fatalf("request lacks output_config.format: %s", body)
	}
	if !strings.Contains(string(body), `"stream":true`) {
		t.Fatalf("request is not streamed: %s", body)
	}
	t.Logf("first delta after %v, %d deltas, usage in=%d out=%d", firstDelta, deltas, msg.Usage.InputTokens, msg.Usage.OutputTokens)
}

func TestCancelMidStream(t *testing.T) {
	serverSawCancel := make(chan time.Time, 1)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/event-stream")
		messageStart(w)
		textDelta(w, `{"sql":"SELECT `)
		select {
		case <-r.Context().Done():
			serverSawCancel <- time.Now()
		case <-time.After(10 * time.Second):
		}
	}))
	defer srv.Close()

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	client := newClient(srv.URL)
	stream := client.Messages.NewStreaming(ctx, params())
	var cancelledAt time.Time
	for stream.Next() {
		if _, ok := stream.Current().AsAny().(anthropic.ContentBlockDeltaEvent); ok && cancelledAt.IsZero() {
			cancelledAt = time.Now()
			cancel()
		}
	}
	nextReturned := time.Since(cancelledAt)
	if !errors.Is(stream.Err(), context.Canceled) {
		t.Fatalf("err = %v, want context.Canceled", stream.Err())
	}
	_ = stream.Close()
	select {
	case at := <-serverSawCancel:
		t.Logf("Next returned %v after cancel; server saw the request end %v after cancel", nextReturned, at.Sub(cancelledAt))
	case <-time.After(2 * time.Second):
		t.Fatal("server never saw the request end")
	}
}

func TestRefusal(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/event-stream")
		messageStart(w)
		textDelta(w, `{"sql":"`)
		messageEnd(w, "refusal")
	}))
	defer srv.Close()

	client := newClient(srv.URL)
	stream := client.Messages.NewStreaming(context.Background(), params())
	var msg anthropic.Message
	for stream.Next() {
		_ = msg.Accumulate(stream.Current())
	}
	if err := stream.Err(); err != nil {
		t.Fatalf("refusal surfaced as error: %v", err)
	}
	if msg.StopReason != anthropic.StopReasonRefusal {
		t.Fatalf("stop reason %q", msg.StopReason)
	}
	if json.Valid([]byte(msg.Content[0].Text)) {
		t.Fatal("partial refusal text parsed as JSON")
	}
}

func TestTypedErrors(t *testing.T) {
	cases := []struct {
		name      string
		status    int
		errType   string
		retries   int
		wantCalls int32
	}{
		{"bad key", 401, "authentication_error", 2, 1},
		{"rate limited", 429, "rate_limit_error", 0, 1},
		{"rate limited, default retries", 429, "rate_limit_error", 2, 3},
		{"overloaded", 529, "overloaded_error", 0, 1},
		{"billing", 400, "billing_error", 2, 1},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			var calls atomic.Int32
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
				calls.Add(1)
				w.Header().Set("Content-Type", "application/json")
				w.Header().Set("Request-Id", "req_spike")
				w.Header().Set("Retry-After", "0")
				w.WriteHeader(tc.status)
				fmt.Fprintf(w, `{"type":"error","error":{"type":%q,"message":"spike"}}`, tc.errType)
			}))
			defer srv.Close()

			client := newClient(srv.URL, option.WithMaxRetries(tc.retries))
			stream := client.Messages.NewStreaming(context.Background(), params())
			for stream.Next() {
			}
			var apiErr *anthropic.Error
			if !errors.As(stream.Err(), &apiErr) {
				t.Fatalf("err %T %v is not *anthropic.Error", stream.Err(), stream.Err())
			}
			if apiErr.StatusCode != tc.status || string(apiErr.Type()) != tc.errType || apiErr.RequestID != "req_spike" {
				t.Fatalf("status %d type %q request %q", apiErr.StatusCode, apiErr.Type(), apiErr.RequestID)
			}
			if strings.Contains(apiErr.Error(), "sk-ant-spike-canary") || strings.Contains(string(apiErr.DumpRequest(true)), "sk-ant-spike-canary") {
				t.Fatal("API key leaks into the error text")
			}
			if calls.Load() != tc.wantCalls {
				t.Fatalf("calls %d, want %d", calls.Load(), tc.wantCalls)
			}
		})
	}
}

func TestErrorEventMidStream(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/event-stream")
		messageStart(w)
		textDelta(w, `{"sql":"SEL`)
		sse(w, "error", `{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}`)
	}))
	defer srv.Close()

	client := newClient(srv.URL)
	stream := client.Messages.NewStreaming(context.Background(), params())
	for stream.Next() {
	}
	var apiErr *anthropic.Error
	if !errors.As(stream.Err(), &apiErr) {
		t.Fatalf("mid-stream error %T %v is not *anthropic.Error", stream.Err(), stream.Err())
	}
	t.Logf("mid-stream error: status %d type %q: %v", apiErr.StatusCode, apiErr.Type(), apiErr)
	if apiErr.Type() != "overloaded_error" {
		t.Fatalf("type %q", apiErr.Type())
	}
}
