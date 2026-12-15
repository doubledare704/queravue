// Package ollama is the Ollama part of spike S1: its OpenAI-compatible API through net/http only.
// Skipped unless Ollama answers on OLLAMA_HOST (default http://localhost:11434).
package ollama

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"os"
	"strings"
	"testing"
	"time"
)

func baseURL(t *testing.T) string {
	t.Helper()
	base := os.Getenv("OLLAMA_HOST")
	if base == "" {
		base = "http://localhost:11434"
	}
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	req, _ := http.NewRequestWithContext(ctx, http.MethodGet, base+"/api/tags", nil)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Skipf("ollama not running: %v", err)
	}
	resp.Body.Close()
	return base
}

type tags struct {
	Models []struct {
		Name    string `json:"name"`
		Size    int64  `json:"size"`
		Details struct {
			ParameterSize string `json:"parameter_size"`
		} `json:"details"`
	} `json:"models"`
}

func firstModel(t *testing.T, base string) string {
	t.Helper()
	resp, err := http.Get(base + "/api/tags")
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	var tg tags
	if err := json.NewDecoder(resp.Body).Decode(&tg); err != nil {
		t.Fatal(err)
	}
	if len(tg.Models) == 0 {
		t.Skip("ollama has no models pulled")
	}
	for _, m := range tg.Models {
		t.Logf("model %s %s %d MiB", m.Name, m.Details.ParameterSize, m.Size>>20)
	}
	if m := os.Getenv("OLLAMA_MODEL"); m != "" {
		return m
	}
	return tg.Models[0].Name
}

const schema = `{"type":"object","properties":{"sql":{"type":"string"},"explanation":{"type":"string"}},"required":["sql","explanation"],"additionalProperties":false}`

func chatBody(model, reasoningEffort string) []byte {
	body := map[string]any{
		"model":  model,
		"stream": true,
		"messages": []map[string]string{
			{"role": "system", "content": "You write one SQLite query for the schema given. Reply as JSON."},
			{"role": "user", "content": "Schema: customers(id INTEGER PRIMARY KEY, name TEXT); orders(id INTEGER PRIMARY KEY, customer_id INTEGER REFERENCES customers(id), total REAL, created_at TEXT).\nTask: top 10 customers by revenue in 2026."},
		},
		"response_format": map[string]any{
			"type":        "json_schema",
			"json_schema": map[string]any{"name": "generated_sql", "strict": true, "schema": json.RawMessage(schema)},
		},
		"temperature": 0,
	}
	if reasoningEffort != "" {
		body["reasoning_effort"] = reasoningEffort
	}
	b, _ := json.Marshal(body)
	return b
}

type chunk struct {
	Choices []struct {
		Delta struct {
			Content   string `json:"content"`
			Reasoning string `json:"reasoning"`
		} `json:"delta"`
		FinishReason *string `json:"finish_reason"`
	} `json:"choices"`
}

func TestChatCompletionsStreamsSchemaJSON(t *testing.T) {
	base := baseURL(t)
	model := firstModel(t, base)
	// Thinking models stream reasoning in delta.reasoning first; reasoning_effort "none" turns it off.
	for _, effort := range []string{"", "", "none", "none"} {
		began := time.Now()
		req, _ := http.NewRequest(http.MethodPost, base+"/v1/chat/completions", bytes.NewReader(chatBody(model, effort)))
		req.Header.Set("Content-Type", "application/json")
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		var text strings.Builder
		var firstToken, firstReasoning time.Duration
		var reasoningChars int
		var finish string
		sc := bufio.NewScanner(resp.Body)
		for sc.Scan() {
			data, ok := strings.CutPrefix(sc.Text(), "data: ")
			if !ok || data == "[DONE]" {
				continue
			}
			var c chunk
			if err := json.Unmarshal([]byte(data), &c); err != nil {
				t.Fatalf("chunk %q: %v", data, err)
			}
			if len(c.Choices) == 0 {
				continue
			}
			if c.Choices[0].Delta.Reasoning != "" && firstReasoning == 0 {
				firstReasoning = time.Since(began)
			}
			reasoningChars += len(c.Choices[0].Delta.Reasoning)
			if c.Choices[0].Delta.Content != "" && firstToken == 0 {
				firstToken = time.Since(began)
			}
			text.WriteString(c.Choices[0].Delta.Content)
			if c.Choices[0].FinishReason != nil {
				finish = *c.Choices[0].FinishReason
			}
		}
		resp.Body.Close()
		if err := sc.Err(); err != nil {
			t.Fatal(err)
		}
		var out struct {
			SQL         string `json:"sql"`
			Explanation string `json:"explanation"`
		}
		if err := json.Unmarshal([]byte(text.String()), &out); err != nil || out.SQL == "" {
			t.Fatalf("reply is not the schema's JSON (%v): %q", err, text.String())
		}
		t.Logf("reasoning_effort %q: first reasoning %v (%d chars), first content %v, total %v, finish %q, sql %q",
			effort, firstReasoning, reasoningChars, firstToken, time.Since(began), finish, out.SQL)
	}
}

func TestCancelStopsTheStream(t *testing.T) {
	base := baseURL(t)
	model := firstModel(t, base)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	req, _ := http.NewRequestWithContext(ctx, http.MethodPost, base+"/v1/chat/completions", bytes.NewReader(chatBody(model, "")))
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	sc := bufio.NewScanner(resp.Body)
	for sc.Scan() {
		if strings.HasPrefix(sc.Text(), "data: {") {
			break
		}
	}
	cancelledAt := time.Now()
	cancel()
	for sc.Scan() {
	}
	if !errors.Is(sc.Err(), context.Canceled) {
		t.Fatalf("scan err %v, want context.Canceled", sc.Err())
	}
	t.Logf("read loop ended %v after cancel", time.Since(cancelledAt))
}
