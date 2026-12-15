package assistant

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/secrets"
)

func newTestRegistry(t *testing.T) (*Registry, *secrets.Memory, string) {
	t.Helper()
	dir := t.TempDir()
	mem := secrets.NewMemory()
	return NewRegistry(dir, mem, nil), mem, dir
}

func ptr[T any](v T) *T { return &v }

func TestRegistryKeysLiveOnlyInKeychain(t *testing.T) {
	r, mem, dir := newTestRegistry(t)
	saved, err := r.Save(Config{Name: "Claude", Kind: KindAnthropic}, ptr(canaryKey), false)
	if err != nil {
		t.Fatal(err)
	}
	if !saved.HasKey || saved.Model != DefaultAnthropicModel || saved.Local {
		t.Fatalf("saved %+v", saved)
	}
	if got, err := mem.Get("assistant/" + saved.ID); err != nil || got != canaryKey {
		t.Fatalf("keychain entry: %q %v", got, err)
	}
	file, err := os.ReadFile(filepath.Join(dir, FileName))
	if err != nil || strings.Contains(string(file), canaryKey) {
		t.Fatalf("config file holds the key or is unreadable: %v", err)
	}
	if _, err := r.Provider(saved.ID); err != nil {
		t.Fatal(err)
	}
}

func TestRegistryUpdateKeepsOrClearsKey(t *testing.T) {
	r, _, _ := newTestRegistry(t)
	saved, _ := r.Save(Config{Name: "A", Kind: KindAnthropic}, ptr("k1"), false)
	saved.Name = "B"
	kept, err := r.Save(saved, nil, false)
	if err != nil || !kept.HasKey || kept.Name != "B" {
		t.Fatalf("kept %+v %v", kept, err)
	}
	cleared, err := r.Save(saved, ptr("ignored"), true)
	if err != nil || !cleared.HasKey {
		t.Fatalf("api_key wins over clear: %+v %v", cleared, err)
	}
	cleared, err = r.Save(saved, nil, true)
	if err != nil || cleared.HasKey {
		t.Fatalf("cleared %+v %v", cleared, err)
	}
	if _, err := r.Provider(saved.ID); err == nil {
		t.Fatal("anthropic provider built without a key")
	}
}

func TestRegistryDeleteRemovesKey(t *testing.T) {
	r, mem, _ := newTestRegistry(t)
	saved, _ := r.Save(Config{Name: "A", Kind: KindAnthropic}, ptr("k"), false)
	if err := r.Delete(saved.ID); err != nil {
		t.Fatal(err)
	}
	if mem.Len() != 0 {
		t.Fatal("key left behind")
	}
	if e, _ := AsError(r.Delete(saved.ID)); e == nil || e.Kind != ErrProviderNotFound {
		t.Fatalf("second delete: %v", e)
	}
	if list, _ := r.List(); len(list) != 0 {
		t.Fatalf("list %v", list)
	}
}

func TestRegistryOllamaPresetIsLocalAndKeyless(t *testing.T) {
	r, mem, _ := newTestRegistry(t)
	saved, err := r.Save(Config{Name: "Local", Kind: KindOllama}, nil, false)
	if err != nil {
		t.Fatal(err)
	}
	if saved.BaseURL != OllamaBaseURL || !saved.Local || saved.HasKey || mem.Len() != 0 {
		t.Fatalf("saved %+v", saved)
	}
	if _, err := r.Provider(saved.ID); err != nil {
		t.Fatal(err)
	}
}

func TestRegistryValidation(t *testing.T) {
	r, _, _ := newTestRegistry(t)
	cases := map[string]Config{
		"name":        {Kind: KindAnthropic},
		"kind":        {Name: "x"},
		"base_url":    {Name: "x", Kind: KindOpenAICompatible},
		"base_url: m": {Name: "x", Kind: KindOpenAICompatible, BaseURL: "ftp://h"},
		"effort":      {Name: "x", Kind: KindAnthropic, Effort: "extreme"},
		"temperature": {Name: "x", Kind: KindOllama, Temperature: ptr(3.0)},
	}
	for field, cfg := range cases {
		_, err := r.Save(cfg, nil, false)
		if e, ok := AsError(err); !ok || e.Kind != ErrInvalid || !strings.HasPrefix(e.Message, strings.Split(field, ":")[0]) {
			t.Errorf("%s: err = %v", field, err)
		}
	}
	_, err := r.Save(Config{ID: "p-missing", Name: "x", Kind: KindOllama}, nil, false)
	if e, ok := AsError(err); !ok || e.Kind != ErrProviderNotFound {
		t.Fatalf("update of a missing provider: %v", err)
	}
}

func TestIsLoopback(t *testing.T) {
	for url, want := range map[string]bool{
		"http://localhost:11434/v1": true, "http://127.0.0.1:1234": true, "http://[::1]:1/v1": true,
		"https://api.openai.com/v1": false, "": false, "http://192.168.1.5:11434": false,
	} {
		if got := isLoopback(url); got != want {
			t.Errorf("%q: %v", url, got)
		}
	}
}
