package api_test

import (
	"context"
	"database/sql"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"

	"google.golang.org/grpc"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/assistant"
	"github.com/doubledare704/queravue/core/internal/completion"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine/engines"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/session"
)

type generateStream struct {
	grpc.ServerStream
	ctx    context.Context
	events []*queravuev1.GenerateResponse
}

func (s *generateStream) Context() context.Context { return s.ctx }

func (s *generateStream) Send(m *queravuev1.GenerateResponse) error {
	s.events = append(s.events, m)
	return nil
}

const secretRowValue = "jane.doe@example.com"

func assistantEnv(t *testing.T, providerURL string) (*api.AssistantService, string, string) {
	t.Helper()
	return assistantEnvWith(t, providerURL, nil)
}

func assistantEnvWith(t *testing.T, providerURL string, conns *connections.Service) (*api.AssistantService, string, string) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "a.db")
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	for _, stmt := range []string{
		"CREATE TABLE customers (id INTEGER PRIMARY KEY, name TEXT, email TEXT)",
		"CREATE TABLE orders (id INTEGER PRIMARY KEY, customer_id INTEGER REFERENCES customers(id), total REAL)",
		fmt.Sprintf("INSERT INTO customers VALUES (1, 'Jane', '%s')", secretRowValue),
	} {
		if _, err := db.Exec(stmt); err != nil {
			t.Fatal(err)
		}
	}
	_ = db.Close()
	mgr := session.NewManager(sqliteFileOpener{path})
	t.Cleanup(mgr.Shutdown)
	catalogs := completion.NewManager()
	t.Cleanup(catalogs.Shutdown)
	sess, err := mgr.Open(context.Background(), "c")
	if err != nil {
		t.Fatal(err)
	}
	waitReady(t, catalogs, sess)

	registry := assistant.NewRegistry(t.TempDir(), secrets.NewMemory(), nil)
	saved, err := registry.Save(assistant.Config{Name: "fake", Kind: assistant.KindOpenAICompatible, BaseURL: providerURL, Model: "m"}, nil, false)
	if err != nil {
		t.Fatal(err)
	}
	svc := api.NewAssistantService(registry)
	svc.SetContextSource(mgr, assistant.Source{Connections: conns, Catalogs: catalogs})
	return svc, sess.ID, saved.ID
}

func TestGenerateStreamsReplyAndNeverSendsRows(t *testing.T) {
	var body string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		body = string(b)
		w.Header().Set("Content-Type", "text/event-stream")
		_, _ = fmt.Fprint(w, `data: {"choices":[{"delta":{"content":"{\"sql\":\"SELECT 1\",\"explanation\":\"one\",\"notes\":\"\"}"}}]}`+"\n\n")
		_, _ = fmt.Fprint(w, `data: {"choices":[{"delta":{},"finish_reason":"stop"}]}`+"\n\ndata: [DONE]\n\n")
	}))
	defer srv.Close()
	svc, sessionID, providerID := assistantEnv(t, srv.URL)
	req := &queravuev1.AssistantRequest{
		ProviderId: providerID, SessionId: sessionID, Prompt: "orders per customer",
		Task: queravuev1.AssistantTask_ASSISTANT_TASK_GENERATE_QUERY,
	}

	stream := &generateStream{ctx: context.Background()}
	if err := svc.Generate(&queravuev1.GenerateRequest{Request: req}, stream); err != nil {
		t.Fatal(err)
	}
	last := stream.events[len(stream.events)-2]
	if last.GetFinal().GetSql() != "SELECT 1" || stream.events[len(stream.events)-1].GetUsage() == nil {
		t.Fatalf("events = %v", stream.events)
	}
	if !strings.Contains(body, "orders(") || strings.Contains(body, secretRowValue) {
		t.Fatalf("request body: %s", body)
	}

	preview, err := svc.PreviewContext(context.Background(), &queravuev1.PreviewContextRequest{Request: req})
	if err != nil || preview.GetError() != nil {
		t.Fatalf("preview: %v %v", preview, err)
	}
	if !preview.GetLocal() || len(preview.GetTables()) != 2 || preview.GetEstimatedTokens() == 0 {
		t.Fatalf("preview = %v", preview)
	}
	for _, s := range preview.GetSections() {
		if !strings.Contains(body, strings.TrimSpace(strings.SplitN(s.GetText(), "\n", 2)[0])) {
			t.Errorf("section %q is not in the request body", s.GetTitle())
		}
	}
}

func TestAssistantRefusesProductionConnections(t *testing.T) {
	reg, err := engines.Registry()
	if err != nil {
		t.Fatal(err)
	}
	store := connections.NewFileStore(t.TempDir())
	if err := store.Save([]connections.Connection{{ID: "c", Name: "P", EngineID: "sqlite", Production: true}}); err != nil {
		t.Fatal(err)
	}
	svc, sessionID, providerID := assistantEnvWith(t, "http://127.0.0.1:1", connections.NewService(reg, store, secrets.NewMemory()))
	req := &queravuev1.AssistantRequest{
		ProviderId: providerID, SessionId: sessionID, Prompt: "x", Task: queravuev1.AssistantTask_ASSISTANT_TASK_GENERATE_QUERY,
	}
	stream := &generateStream{ctx: context.Background()}
	if err := svc.Generate(&queravuev1.GenerateRequest{Request: req}, stream); err != nil {
		t.Fatal(err)
	}
	if len(stream.events) != 1 || stream.events[0].GetError().GetKind() != queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_REFUSED {
		t.Fatalf("events = %v", stream.events)
	}
	preview, err := svc.PreviewContext(context.Background(), &queravuev1.PreviewContextRequest{Request: req})
	if err != nil || preview.GetError().GetKind() != queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_REFUSED || len(preview.GetSections()) != 0 {
		t.Fatalf("preview = %v err=%v", preview, err)
	}
}

func TestGenerateReportsInvalidTaskInBand(t *testing.T) {
	svc, sessionID, providerID := assistantEnv(t, "http://127.0.0.1:1")
	stream := &generateStream{ctx: context.Background()}
	err := svc.Generate(&queravuev1.GenerateRequest{Request: &queravuev1.AssistantRequest{ProviderId: providerID, SessionId: sessionID}}, stream)
	if err != nil || len(stream.events) != 1 || stream.events[0].GetError().GetKind() != queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_INVALID {
		t.Fatalf("err=%v events=%v", err, stream.events)
	}
}
