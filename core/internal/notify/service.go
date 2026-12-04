package notify

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"sync"
	"time"

	"github.com/google/uuid"

	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

// Config wires a Service.
type Config struct {
	Channels *Store
	Secrets  secrets.Store
	Runs     *tasks.RunStore
	Clock    tasks.Clock
	Desktop  tasks.Notifier
	HTTP     *http.Client
	Logger   *slog.Logger
	// OnChannelDeleted lets the owner of the job definitions drop rules that point at the channel.
	OnChannelDeleted func(channelID string)
}

// Service owns channels, the dispatcher and the outbox worker.
type Service struct {
	cfg      Config
	secrets  secrets.Store
	limiter  *failureLimiter
	wake     chan struct{}
	inflight sync.Map
}

// NewService returns a Service. Secret reads run under the unattended
// deadline, which on macOS kills the child process behind a locked keychain.
func NewService(cfg Config) *Service {
	if cfg.Clock == nil {
		cfg.Clock = tasks.SystemClock{}
	}
	if cfg.HTTP == nil {
		cfg.HTTP = newHTTPClient()
	}
	if cfg.Desktop == nil {
		cfg.Desktop = NewDesktopNotifier()
	}
	if cfg.Logger == nil {
		cfg.Logger = slog.Default()
	}
	return &Service{
		cfg: cfg, secrets: secrets.WithDeadline(cfg.Secrets, secrets.DefaultReadDeadline),
		limiter: newFailureLimiter(), wake: make(chan struct{}, 1),
	}
}

// Channels lists channel definitions.
func (s *Service) Channels() []Channel { return s.cfg.Channels.List() }

// Secrets are the write-only inputs of SaveChannel. Empty fields keep the stored value.
type Secrets struct {
	URL           string
	Headers       map[string]string
	SigningSecret string
	Clear         bool
}

func secretRef(channelID, slot string) string { return "task-channel:" + channelID + ":" + slot }

const (
	slotURL     = "url"
	slotHeaders = "headers"
	slotSigning = "signing"
)

// Save creates (empty ID) or updates a channel and stores its secrets in the keychain.
func (s *Service) Save(c Channel, in Secrets) (Channel, error) {
	if err := validateName(c.Name); err != nil {
		return Channel{}, err
	}
	previous, exists := s.cfg.Channels.Get(c.ID)
	if c.ID != "" && !exists {
		return Channel{}, ErrChannelNotFound
	}
	if exists && previous.Kind != c.Kind {
		return Channel{}, invalid("the kind of a channel cannot change")
	}
	switch c.Kind {
	case KindDesktop:
		if in.URL != "" || len(in.Headers) > 0 || in.SigningSecret != "" {
			return Channel{}, invalid("a desktop channel has no secrets")
		}
		c.IncludeErrorMessage, c.HasURL, c.HasHeaders, c.HasSigningSecret = false, false, false, false
	case KindWebhook, KindSlack:
		if c.Kind == KindSlack {
			c.IncludeErrorMessage = false
		}
		if c.ID == "" {
			c.ID = uuid.NewString()
		}
		if err := s.applySecrets(&c, previous, exists, in); err != nil {
			return Channel{}, err
		}
		if c.Kind == KindSlack {
			c.HasHeaders, c.HasSigningSecret = false, false
		}
	default:
		return Channel{}, invalid("choose a channel kind")
	}
	saved, err := s.cfg.Channels.Put(c)
	if err != nil {
		if !exists && c.Kind != KindDesktop {
			s.deleteSecrets(c.ID)
		}
		return Channel{}, err
	}
	return saved, nil
}

func (s *Service) applySecrets(c *Channel, previous Channel, exists bool, in Secrets) error {
	if exists {
		c.HasURL, c.HasHeaders, c.HasSigningSecret = previous.HasURL, previous.HasHeaders, previous.HasSigningSecret
	}
	if in.Clear {
		c.HasURL, c.HasHeaders, c.HasSigningSecret = false, false, false
	}
	if in.URL != "" {
		if err := ValidateURL(c.Kind, in.URL); err != nil {
			return err
		}
		c.HasURL = true
	}
	if len(in.Headers) > 0 {
		if c.Kind == KindSlack {
			return invalid("a Slack channel takes no headers")
		}
		if err := ValidateHeaders(in.Headers); err != nil {
			return err
		}
		c.HasHeaders = true
	}
	if in.SigningSecret != "" {
		if c.Kind == KindSlack {
			return invalid("a Slack channel takes no signing secret")
		}
		if len(in.SigningSecret) > maxSecretLength {
			return invalid("the signing secret is too long")
		}
		c.HasSigningSecret = true
	}
	if !c.HasURL {
		return invalid("a %s channel needs a URL", c.Kind)
	}
	return s.writeSecrets(c, in, !exists)
}

func (s *Service) writeSecrets(c *Channel, in Secrets, isNew bool) error {
	type entry struct {
		slot  string
		value string
	}
	var writes []entry
	if in.URL != "" {
		writes = append(writes, entry{slotURL, in.URL})
	}
	if len(in.Headers) > 0 {
		data, err := json.Marshal(in.Headers)
		if err != nil {
			return fmt.Errorf("notify: encode channel headers: %w", err)
		}
		writes = append(writes, entry{slotHeaders, string(data)})
	}
	if in.SigningSecret != "" {
		writes = append(writes, entry{slotSigning, in.SigningSecret})
	}
	for _, w := range writes {
		if err := s.cfg.Secrets.Set(secretRef(c.ID, w.slot), w.value); err != nil {
			if isNew {
				s.deleteSecrets(c.ID)
			}
			return fmt.Errorf("notify: store channel secrets: %w", err)
		}
	}
	if in.Clear {
		if in.URL == "" {
			s.deleteSecret(c.ID, slotURL)
		}
		if len(in.Headers) == 0 {
			s.deleteSecret(c.ID, slotHeaders)
		}
		if in.SigningSecret == "" {
			s.deleteSecret(c.ID, slotSigning)
		}
	}
	return nil
}

func (s *Service) deleteSecret(channelID, slot string) {
	if err := s.cfg.Secrets.Delete(secretRef(channelID, slot)); err != nil {
		s.cfg.Logger.Warn("notify: delete channel secret", "slot", slot, "err", err)
	}
}

func (s *Service) deleteSecrets(channelID string) {
	for _, slot := range []string{slotURL, slotHeaders, slotSigning} {
		s.deleteSecret(channelID, slot)
	}
}

// Delete removes a channel, its secrets, its queued deliveries and the rules that use it.
func (s *Service) Delete(ctx context.Context, id string) error {
	if err := s.cfg.Channels.Remove(id); err != nil {
		return err
	}
	s.deleteSecrets(id)
	s.limiter.forgetChannel(id)
	if err := s.cfg.Runs.DeleteOutboxForChannel(ctx, id); err != nil {
		s.cfg.Logger.Warn("notify: drop channel deliveries", "err", err)
	}
	if s.cfg.OnChannelDeleted != nil {
		s.cfg.OnChannelDeleted(id)
	}
	return nil
}

// ErrSecretsLocked means a channel secret could not be read now; retry later.
var ErrSecretsLocked = errors.New("notify: secret store locked")

func (s *Service) loadTarget(c Channel) (target, error) {
	read := func(slot string) (string, error) {
		v, err := s.secrets.Get(secretRef(c.ID, slot))
		switch {
		case err == nil:
			return v, nil
		case errors.Is(err, secrets.ErrLocked):
			return "", fmt.Errorf("%w", ErrSecretsLocked)
		case errors.Is(err, secrets.ErrNotFound):
			return "", nil
		}
		return "", fmt.Errorf("notify: read channel secret: %w", err)
	}
	var t target
	var err error
	if t.url, err = read(slotURL); err != nil {
		return target{}, err
	}
	if t.url == "" {
		return target{}, &permanentError{errors.New("the channel has no URL")}
	}
	if c.HasHeaders {
		raw, err := read(slotHeaders)
		if err != nil {
			return target{}, err
		}
		if raw != "" {
			if err := json.Unmarshal([]byte(raw), &t.headers); err != nil {
				s.cfg.Logger.Warn("notify: decode channel headers", "channel_id", c.ID, "err", err)
				return target{}, &permanentError{fmt.Errorf("notify: decode channel headers: %w", err)}
			}
		}
	}
	if c.HasSigningSecret {
		if t.signingSecret, err = read(slotSigning); err != nil {
			return target{}, err
		}
	}
	return t, nil
}

type permanentError struct{ error }

func (s *Service) deliver(ctx context.Context, c Channel, n tasks.Notification, deliveryID string) sendOutcome {
	if c.Kind == KindDesktop {
		if err := s.cfg.Desktop.Notify(ctx, n); err != nil {
			return sendOutcome{err: err}
		}
		return sendOutcome{}
	}
	t, err := s.loadTarget(c)
	if err != nil {
		var perm *permanentError
		return sendOutcome{final: errors.As(err, &perm), err: err}
	}
	var body []byte
	if c.Kind == KindSlack {
		body, err = BuildSlackPayload(n)
	} else {
		body, err = BuildWebhookPayload(n, c.IncludeErrorMessage)
	}
	if err != nil {
		return sendOutcome{final: true, err: fmt.Errorf("notify: build payload: %w", err)}
	}
	return post(ctx, s.cfg.HTTP, c.Kind, t, deliveryID, body, s.cfg.Clock.Now())
}

// TestResult is the outcome of a sample delivery.
type TestResult struct {
	Delivered  bool
	HTTPStatus int
	Err        error
}

// Test sends a sample event through a channel once, without the outbox.
func (s *Service) Test(ctx context.Context, id string) (TestResult, error) {
	c, ok := s.cfg.Channels.Get(id)
	if !ok {
		return TestResult{}, ErrChannelNotFound
	}
	now := s.cfg.Clock.Now()
	n := tasks.Notification{
		Event: tasks.EventSuccess, JobID: "test", JobName: "Queravue test notification", JobKind: tasks.KindScript,
		RunID: "test", Status: tasks.StatusSucceeded, Attempt: 1, ScheduledAt: now, StartedAt: now, FinishedAt: now,
		Duration: 1200 * time.Millisecond, Summary: tasks.RunSummary{Rows: 1, Statements: 1},
	}
	out := s.deliver(ctx, c, n, "test-"+now.Format("20060102T150405"))
	return TestResult{Delivered: out.delivered(), HTTPStatus: out.httpStatus, Err: out.err}, nil
}
