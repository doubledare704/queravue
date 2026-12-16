//go:build live

package assistant

import (
	"context"
	"net/http"
	"os"
	"testing"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Run with: go test -tags live ./internal/assistant -run Live
// ANTHROPIC_API_KEY enables the Anthropic test; OLLAMA_MODEL (and a running Ollama) the Ollama one.

func liveGenerate(t *testing.T, p Provider) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	if err := p.Test(ctx); err != nil {
		t.Fatalf("test: %v", err)
	}
	res, err := p.Generate(ctx, Prompt{
		System: "Write one SQL statement for the schema given.",
		Schema: "customers(id int, name text); orders(id int, customer_id int, total numeric)",
		User:   "top 10 customers by revenue",
	}, func(string) {})
	if err != nil {
		t.Fatalf("generate: %v", err)
	}
	t.Logf("reply %+v usage %+v", res.Reply, res.Usage)
}

func TestLiveAnthropic(t *testing.T) {
	key := os.Getenv("ANTHROPIC_API_KEY")
	if key == "" {
		t.Skip("ANTHROPIC_API_KEY not set")
	}
	liveGenerate(t, newAnthropic(Config{Kind: KindAnthropic}, key))
}

func TestLiveOllama(t *testing.T) {
	model := os.Getenv("OLLAMA_MODEL")
	if model == "" {
		t.Skip("OLLAMA_MODEL not set")
	}
	liveGenerate(t, newOpenAI(Config{Kind: KindOllama, Model: model}, "", http.DefaultClient))
}

func TestLiveFirstTokenWith500Tables(t *testing.T) {
	model := os.Getenv("OLLAMA_MODEL")
	if model == "" {
		t.Skip("OLLAMA_MODEL not set")
	}
	built := Build(fixture500(), Question{Task: queravuev1.AssistantTask_ASSISTANT_TASK_GENERATE_QUERY, Prompt: "total of orders per customer"}, Scrubber{})
	p := newOpenAI(Config{Kind: KindOllama, Model: model}, "", http.DefaultClient)
	for i := range 4 {
		ctx, cancel := context.WithTimeout(context.Background(), 180*time.Second)
		res, err := p.Generate(ctx, built.Prompt, func(string) {})
		cancel()
		if err != nil {
			t.Fatalf("generate: %v", err)
		}
		t.Logf("run %d: about %d prompt tokens (%d tables), first token %d ms, %d input tokens, %d output tokens", i+1, built.EstimatedTokens, len(built.Tables), res.Usage.FirstTokenMillis, res.Usage.InputTokens, res.Usage.OutputTokens)
	}
}
