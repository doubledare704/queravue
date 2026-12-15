package api

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/assistant"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
)

func newAssistantTestService(t *testing.T) (*AssistantService, *secrets.Memory) {
	t.Helper()
	mem := secrets.NewMemory()
	return NewAssistantService(assistant.NewRegistry(t.TempDir(), mem, nil)), mem
}

func TestAssistantProviderLifecycle(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer sekret" {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		switch r.URL.Path {
		case "/v1/models":
			_, _ = fmt.Fprint(w, `{"data":[{"id":"m1"},{"id":"m2"}]}`)
		case "/v1/chat/completions":
			_, _ = fmt.Fprint(w, `{}`)
		}
	}))
	defer srv.Close()
	svc, mem := newAssistantTestService(t)
	ctx := context.Background()

	saved, err := svc.SaveProvider(ctx, &queravuev1.SaveProviderRequest{
		Provider: &queravuev1.AssistantProvider{
			Name: "LM", Kind: queravuev1.AssistantProviderKind_ASSISTANT_PROVIDER_KIND_OPENAI_COMPATIBLE,
			BaseUrl: srv.URL + "/v1", Model: "m1",
		},
		ApiKey: new("sekret"),
	})
	if err != nil || saved.Error != nil {
		t.Fatalf("save: %v %v", err, saved.GetError())
	}
	id := saved.Provider.Id
	if id == "" || !saved.Provider.HasApiKey || !saved.Provider.Local {
		t.Fatalf("saved %+v", saved.Provider)
	}
	if got, _ := mem.Get("assistant/" + id); got != "sekret" {
		t.Fatalf("keychain: %q", got)
	}

	list, _ := svc.ListProviders(ctx, &queravuev1.ListProvidersRequest{})
	if len(list.Providers) != 1 || strings.Contains(list.String(), "sekret") {
		t.Fatalf("list %v", list)
	}
	if tp, err := svc.TestProvider(ctx, &queravuev1.TestProviderRequest{Id: id}); err != nil || !tp.Ok {
		t.Fatalf("test: %v %v", tp, err)
	}
	models, err := svc.ListModels(ctx, &queravuev1.ListModelsRequest{ProviderId: id})
	if err != nil || len(models.Models) != 2 || models.Models[1].Id != "m2" {
		t.Fatalf("models: %v %v", models, err)
	}

	if _, err := svc.SaveProvider(ctx, &queravuev1.SaveProviderRequest{Provider: saved.Provider, ClearApiKey: true}); err != nil {
		t.Fatal(err)
	}
	tp, _ := svc.TestProvider(ctx, &queravuev1.TestProviderRequest{Id: id})
	if tp.Ok || tp.Error.Kind != queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_AUTH {
		t.Fatalf("test without key: %v", tp)
	}

	if del, err := svc.DeleteProvider(ctx, &queravuev1.DeleteProviderRequest{Id: id}); err != nil || del.Error != nil {
		t.Fatalf("delete: %v %v", err, del.GetError())
	}
	ml, _ := svc.ListModels(ctx, &queravuev1.ListModelsRequest{ProviderId: id})
	if ml.Error.GetKind() != queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_PROVIDER_NOT_FOUND {
		t.Fatalf("models of deleted provider: %v", ml)
	}
}

func TestAssistantSaveRejectsInvalid(t *testing.T) {
	svc, _ := newAssistantTestService(t)
	resp, err := svc.SaveProvider(context.Background(), &queravuev1.SaveProviderRequest{Provider: &queravuev1.AssistantProvider{Name: "x"}})
	if err != nil || resp.Error.GetKind() != queravuev1.AssistantErrorKind_ASSISTANT_ERROR_KIND_INVALID || !strings.HasPrefix(resp.Error.Message, "kind") {
		t.Fatalf("resp %v err %v", resp, err)
	}
}

func TestAssistantCancelledTestIsGRPCError(t *testing.T) {
	block := make(chan struct{})
	srv := httptest.NewServer(http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
		select {
		case <-r.Context().Done():
		case <-block:
		}
	}))
	defer srv.Close()
	defer close(block)
	svc, _ := newAssistantTestService(t)
	saved, _ := svc.SaveProvider(context.Background(), &queravuev1.SaveProviderRequest{Provider: &queravuev1.AssistantProvider{
		Name: "slow", Kind: queravuev1.AssistantProviderKind_ASSISTANT_PROVIDER_KIND_OPENAI_COMPATIBLE, BaseUrl: srv.URL, Model: "m",
	}})
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	_, err := svc.TestProvider(ctx, &queravuev1.TestProviderRequest{Id: saved.Provider.Id})
	if status.Code(err) != codes.Canceled {
		t.Fatalf("err = %v", err)
	}
}
