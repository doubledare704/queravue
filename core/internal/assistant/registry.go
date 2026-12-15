package assistant

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"

	"github.com/doubledare704/queravue/core/internal/atomicfile"
	"github.com/doubledare704/queravue/core/internal/secrets"
)

// FileName is the provider config file inside the config dir.
const FileName = "assistant.json"

const (
	fileVersion  = 1
	keyRefPrefix = "assistant/"
)

type fileFormat struct {
	Version   int      `json:"version"`
	Providers []Config `json:"providers"`
}

// Registry stores provider configs in the config dir and keys in the keychain.
type Registry struct {
	path    string
	secrets secrets.Store
	http    *http.Client
	mu      sync.Mutex
}

// NewRegistry returns a registry for dir/assistant.json. A nil client uses http.DefaultClient.
func NewRegistry(dir string, store secrets.Store, client *http.Client) *Registry {
	if client == nil {
		client = http.DefaultClient
	}
	return &Registry{path: filepath.Join(dir, FileName), secrets: store, http: client}
}

func keyRef(id string) string { return keyRefPrefix + id }

func (r *Registry) load() ([]Config, error) {
	b, err := os.ReadFile(r.path)
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("assistant: read %s: %w", r.path, err)
	}
	var f fileFormat
	if err := json.Unmarshal(b, &f); err != nil {
		return nil, fmt.Errorf("assistant: parse %s: %w", r.path, err)
	}
	if f.Version > fileVersion {
		return nil, fmt.Errorf("assistant: %s has version %d; this core supports %d", r.path, f.Version, fileVersion)
	}
	return f.Providers, nil
}

func (r *Registry) store(providers []Config) error {
	if providers == nil {
		providers = []Config{}
	}
	b, err := json.MarshalIndent(fileFormat{Version: fileVersion, Providers: providers}, "", "  ")
	if err != nil {
		return fmt.Errorf("assistant: encode: %w", err)
	}
	if err := os.MkdirAll(filepath.Dir(r.path), 0o700); err != nil {
		return fmt.Errorf("assistant: create dir: %w", err)
	}
	if err := atomicfile.Write(r.path, append(b, '\n'), 0o600); err != nil {
		return fmt.Errorf("assistant: %w", err)
	}
	return nil
}

func (r *Registry) decorate(c Config) Config {
	_, err := r.secrets.Get(keyRef(c.ID))
	c.HasKey = err == nil
	c.Local = isLoopback(c.BaseURL)
	return c
}

// List returns every provider with output fields filled.
func (r *Registry) List() ([]Config, error) {
	r.mu.Lock()
	providers, err := r.load()
	r.mu.Unlock()
	if err != nil {
		return nil, err
	}
	for i := range providers {
		providers[i] = r.decorate(providers[i])
	}
	return providers, nil
}

// Get returns one provider, or an ErrProviderNotFound error.
func (r *Registry) Get(id string) (Config, error) {
	r.mu.Lock()
	providers, err := r.load()
	r.mu.Unlock()
	if err != nil {
		return Config{}, err
	}
	for _, c := range providers {
		if c.ID == id {
			return r.decorate(c), nil
		}
	}
	return Config{}, newError(ErrProviderNotFound, "provider not found", "")
}

// Save creates (empty ID) or updates a provider. apiKey nil keeps the stored
// key; clearKey removes it unless apiKey is set.
func (r *Registry) Save(cfg Config, apiKey *string, clearKey bool) (Config, error) {
	cfg, err := normalize(cfg)
	if err != nil {
		return Config{}, err
	}
	creating := cfg.ID == ""
	if creating {
		if cfg.ID, err = newID(); err != nil {
			return Config{}, err
		}
	} else if _, err := r.Get(cfg.ID); err != nil {
		return Config{}, err
	}

	restore, err := r.writeKey(cfg.ID, apiKey, clearKey)
	if err != nil {
		return Config{}, err
	}
	if err := r.upsert(cfg); err != nil {
		restore()
		return Config{}, err
	}
	return r.decorate(cfg), nil
}

func (r *Registry) writeKey(id string, apiKey *string, clearKey bool) (restore func(), err error) {
	if apiKey == nil && !clearKey {
		return func() {}, nil
	}
	old, getErr := r.secrets.Get(keyRef(id))
	hadOld := getErr == nil
	if apiKey != nil && *apiKey != "" {
		err = r.secrets.Set(keyRef(id), *apiKey)
	} else {
		err = r.secrets.Delete(keyRef(id))
	}
	if err != nil {
		return nil, fmt.Errorf("assistant: store key: %w", err)
	}
	return func() {
		if hadOld {
			_ = r.secrets.Set(keyRef(id), old)
		} else {
			_ = r.secrets.Delete(keyRef(id))
		}
	}, nil
}

func (r *Registry) upsert(cfg Config) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	providers, err := r.load()
	if err != nil {
		return err
	}
	replaced := false
	for i := range providers {
		if providers[i].ID == cfg.ID {
			providers[i], replaced = cfg, true
		}
	}
	if !replaced {
		providers = append(providers, cfg)
	}
	return r.store(providers)
}

// Delete removes a provider, then its key.
func (r *Registry) Delete(id string) error {
	r.mu.Lock()
	providers, err := r.load()
	if err == nil {
		kept := providers[:0:0]
		for _, c := range providers {
			if c.ID != id {
				kept = append(kept, c)
			}
		}
		if len(kept) == len(providers) {
			err = newError(ErrProviderNotFound, "provider not found", "")
		} else {
			err = r.store(kept)
		}
	}
	r.mu.Unlock()
	if err != nil {
		return err
	}
	if err := r.secrets.Delete(keyRef(id)); err != nil {
		return fmt.Errorf("assistant: delete key: %w", err)
	}
	return nil
}

// Provider builds the live provider for id.
func (r *Registry) Provider(id string) (Provider, error) {
	cfg, err := r.Get(id)
	if err != nil {
		return nil, err
	}
	key, err := r.secrets.Get(keyRef(id))
	if err != nil && !errors.Is(err, secrets.ErrNotFound) {
		return nil, fmt.Errorf("assistant: read key: %w", err)
	}
	switch cfg.Kind {
	case KindAnthropic:
		if key == "" {
			return nil, newError(ErrAuth, "no API key is stored for this provider", "Add an API key.")
		}
		return newAnthropic(cfg, key), nil
	case KindOpenAICompatible, KindOllama:
		return newOpenAI(cfg, key, r.http), nil
	}
	return nil, newError(ErrInvalid, "kind: unknown provider kind", "")
}

func normalize(cfg Config) (Config, error) {
	cfg.Name = strings.TrimSpace(cfg.Name)
	cfg.BaseURL = strings.TrimRight(strings.TrimSpace(cfg.BaseURL), "/")
	cfg.Model = strings.TrimSpace(cfg.Model)
	cfg.Effort = strings.TrimSpace(cfg.Effort)
	if cfg.Name == "" {
		return cfg, newError(ErrInvalid, "name: required", "")
	}
	if cfg.BaseURL != "" {
		u, err := url.Parse(cfg.BaseURL)
		if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
			return cfg, newError(ErrInvalid, "base_url: must be an http or https URL", "")
		}
	}
	if cfg.Temperature != nil && (*cfg.Temperature < 0 || *cfg.Temperature > 2) {
		return cfg, newError(ErrInvalid, "temperature: must be between 0 and 2", "")
	}
	switch cfg.Kind {
	case KindAnthropic:
		if cfg.Model == "" {
			cfg.Model = DefaultAnthropicModel
		}
		if _, ok := anthropicEfforts[cfg.Effort]; cfg.Effort != "" && !ok {
			return cfg, newError(ErrInvalid, "effort: must be low, medium, high, xhigh or max", "")
		}
	case KindOpenAICompatible:
		if cfg.BaseURL == "" {
			return cfg, newError(ErrInvalid, "base_url: required", "")
		}
	case KindOllama:
		if cfg.BaseURL == "" {
			cfg.BaseURL = OllamaBaseURL
		}
	default:
		return cfg, newError(ErrInvalid, "kind: required", "")
	}
	return cfg, nil
}

func newID() (string, error) {
	var b [8]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", fmt.Errorf("assistant: new id: %w", err)
	}
	return "p-" + hex.EncodeToString(b[:]), nil
}

func isLoopback(baseURL string) bool {
	u, err := url.Parse(baseURL)
	if err != nil || u.Hostname() == "" {
		return false
	}
	if u.Hostname() == "localhost" {
		return true
	}
	ip := net.ParseIP(u.Hostname())
	return ip != nil && ip.IsLoopback()
}
