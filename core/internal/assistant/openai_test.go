package assistant

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func chatStream(w http.ResponseWriter, finish string, parts ...string) {
	w.Header().Set("Content-Type", "text/event-stream")
	for _, p := range parts {
		b, _ := json.Marshal(p)
		_, _ = fmt.Fprintf(w, "data: {\"choices\":[{\"delta\":{\"reasoning\":\"hmm\",\"content\":%s}}]}\n\n", b)
	}
	_, _ = fmt.Fprintf(w, "data: {\"choices\":[{\"delta\":{},\"finish_reason\":%q}]}\n\n", finish)
	_, _ = fmt.Fprint(w, "data: {\"choices\":[],\"usage\":{\"prompt_tokens\":50,\"completion_tokens\":9,\"prompt_tokens_details\":{\"cached_tokens\":20}}}\n\ndata: [DONE]\n\n")
}

func TestOpenAIGenerateStreams(t *testing.T) {
	var body map[string]any
	var auth string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		auth = r.Header.Get("Authorization")
		_ = json.NewDecoder(r.Body).Decode(&body)
		chatStream(w, "stop", `{"sql":"SELECT 2","explanation":"two",`, `"notes":"n"}`)
	}))
	defer srv.Close()

	p := newOpenAI(Config{Kind: KindOpenAICompatible, BaseURL: srv.URL, Model: "m"}, "k", srv.Client())
	var deltas int
	res, err := p.Generate(context.Background(), Prompt{System: "sys", Schema: "schema", User: "q"}, func(string) { deltas++ })
	if err != nil {
		t.Fatal(err)
	}
	if res.Reply.SQL != "SELECT 2" || res.Reply.Notes != "n" || deltas != 2 {
		t.Fatalf("reply %+v deltas %d", res.Reply, deltas)
	}
	if res.Usage.InputTokens != 50 || res.Usage.OutputTokens != 9 || res.Usage.CachedInputTokens != 20 || res.Usage.FirstTokenMillis == 0 {
		t.Fatalf("usage %+v", res.Usage)
	}
	if auth != "Bearer k" || body["stream"] != true {
		t.Fatalf("auth %q body %v", auth, body)
	}
	if _, set := body["reasoning_effort"]; set {
		t.Fatal("openai_compatible must not send reasoning_effort unless configured")
	}
	if rf := body["response_format"].(map[string]any); rf["type"] != "json_schema" {
		t.Fatalf("response_format %v", rf)
	}
}

func TestOllamaPresetSendsReasoningNoneAndListsTags(t *testing.T) {
	var body map[string]any
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/api/tags":
			_, _ = fmt.Fprint(w, `{"models":[{"name":"gemma4:12b"},{"name":"llama3:8b"}]}`)
		case "/v1/chat/completions":
			if r.Header.Get("Authorization") != "" {
				t.Error("ollama sent an Authorization header without a key")
			}
			_ = json.NewDecoder(r.Body).Decode(&body)
			chatStream(w, "stop", `{"sql":"SELECT 3","explanation":"three","notes":""}`)
		default:
			w.WriteHeader(404)
		}
	}))
	defer srv.Close()

	p := newOpenAI(Config{Kind: KindOllama, BaseURL: srv.URL + "/v1", Model: "gemma4:12b"}, "", srv.Client())
	models, err := p.Models(context.Background())
	if err != nil || len(models) != 2 || models[0].ID != "gemma4:12b" {
		t.Fatalf("models %v err %v", models, err)
	}
	if _, err := p.Generate(context.Background(), Prompt{User: "q"}, func(string) {}); err != nil {
		t.Fatal(err)
	}
	if body["reasoning_effort"] != "none" {
		t.Fatalf("reasoning_effort = %v", body["reasoning_effort"])
	}
}

func TestOpenAIFinishReasonsAndInvalidReply(t *testing.T) {
	cases := []struct {
		finish string
		text   string
		want   ErrorKind
	}{
		{"content_filter", `{"sql":"`, ErrRefused},
		{"length", `{"sql":"`, ErrInvalidReply},
		{"stop", `plain prose`, ErrInvalidReply},
	}
	for _, tc := range cases {
		t.Run(tc.finish+"/"+tc.text, func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { chatStream(w, tc.finish, tc.text) }))
			defer srv.Close()
			p := newOpenAI(Config{Kind: KindOpenAICompatible, BaseURL: srv.URL, Model: "m"}, "", srv.Client())
			_, err := p.Generate(context.Background(), Prompt{User: "q"}, func(string) {})
			if e, ok := AsError(err); !ok || e.Kind != tc.want {
				t.Fatalf("err = %v, want kind %d", err, tc.want)
			}
		})
	}
}

func TestOpenAIStatusErrorsAndKeyNeverLeaks(t *testing.T) {
	cases := []struct {
		status int
		body   string
		want   ErrorKind
	}{
		{401, "bad key", ErrAuth},
		{429, "slow", ErrRateLimited},
		{400, "This model's maximum context length is 8192 tokens", ErrContextTooLarge},
		{404, "no such model", ErrInvalid},
		{500, "boom", ErrUnreachable},
	}
	for _, tc := range cases {
		t.Run(fmt.Sprint(tc.status), func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.WriteHeader(tc.status)
				_, _ = fmt.Fprint(w, tc.body, " ", r.Header.Get("Authorization"))
			}))
			defer srv.Close()
			p := newOpenAI(Config{Kind: KindOpenAICompatible, BaseURL: srv.URL, Model: "m"}, canaryKey, srv.Client())
			for name, call := range map[string]func() error{
				"generate": func() error {
					_, err := p.Generate(context.Background(), Prompt{User: "q"}, func(string) {})
					return err
				},
				"models": func() error { _, err := p.Models(context.Background()); return err },
				"test":   func() error { return p.Test(context.Background()) },
			} {
				e, ok := AsError(call())
				if !ok || e.Kind != tc.want {
					t.Fatalf("%s: err = %v, want kind %d", name, e, tc.want)
				}
				if strings.Contains(e.Message+e.Hint, canaryKey) {
					t.Fatalf("%s: key leaked: %q", name, e.Message)
				}
			}
		})
	}
}

func TestOpenAIUnreachable(t *testing.T) {
	srv := httptest.NewServer(http.NotFoundHandler())
	url := srv.URL
	srv.Close()
	p := newOpenAI(Config{Kind: KindOpenAICompatible, BaseURL: url, Model: "m"}, "", http.DefaultClient)
	if e, ok := AsError(p.Test(context.Background())); !ok || e.Kind != ErrUnreachable {
		t.Fatalf("err = %v", e)
	}
}

func TestOpenAICancelReturnsContextError(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/event-stream")
		_, _ = fmt.Fprint(w, "data: {\"choices\":[{\"delta\":{\"content\":\"{\"}}]}\n\n")
		w.(http.Flusher).Flush()
		<-r.Context().Done()
	}))
	defer srv.Close()
	ctx, cancel := context.WithCancel(context.Background())
	p := newOpenAI(Config{Kind: KindOpenAICompatible, BaseURL: srv.URL, Model: "m"}, "", srv.Client())
	_, err := p.Generate(ctx, Prompt{User: "q"}, func(string) { cancel() })
	if _, typed := AsError(err); typed || ctx.Err() == nil || err == nil {
		t.Fatalf("err = %v", err)
	}
}
