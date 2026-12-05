package connections

import (
	"cmp"
	"context"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/netpath"
	"github.com/doubledare704/queravue/core/internal/secrets"
)

// ErrNotFound means no connection has the requested id.
var ErrNotFound = errors.New("connections: not found")

// Persister loads and saves the full connection list.
type Persister interface {
	Load() ([]Connection, error)
	Save([]Connection) error
}

// Service is the connection manager. It is safe for concurrent use.
type Service struct {
	registry *engine.Registry
	store    Persister
	secrets  secrets.Store
	log      *slog.Logger
	hostKeys *netpath.HostKeys
	now      func() time.Time
	newID    func() string

	mu     sync.RWMutex
	conns  []Connection
	loaded bool
}

// Option configures a Service.
type Option func(*Service)

// WithClock sets the time source (tests).
func WithClock(now func() time.Time) Option { return func(s *Service) { s.now = now } }

// WithIDs sets the id generator (tests).
func WithIDs(f func() string) Option { return func(s *Service) { s.newID = f } }

// WithLogger sets the logger.
func WithLogger(l *slog.Logger) Option { return func(s *Service) { s.log = l } }

// WithKnownHosts sets the known_hosts files SSH host keys are checked against:
// the user's own (read only) and the one Queravue appends accepted keys to.
func WithKnownHosts(userFile, ownFile string) Option {
	return func(s *Service) { s.hostKeys = netpath.NewHostKeys(userFile, ownFile) }
}

// NewService returns a Service.
func NewService(reg *engine.Registry, store Persister, sec secrets.Store, opts ...Option) *Service {
	s := &Service{
		registry: reg, store: store, secrets: sec,
		log: slog.Default(), now: time.Now, newID: uuid.NewString,
		hostKeys: netpath.NewHostKeys("", ""),
	}
	for _, o := range opts {
		o(s)
	}
	return s
}

// Engines returns the registered engine descriptors.
func (s *Service) Engines() []engine.Descriptor {
	es := s.registry.List()
	out := make([]engine.Descriptor, len(es))
	for i, e := range es {
		out[i] = e.Descriptor()
	}
	return out
}

// ParseURI parses a connection string for engineID.
func (s *Service) ParseURI(engineID, uri string) (map[string]string, engine.Secret, error) {
	e, ok := s.registry.Get(engineID)
	if !ok {
		return nil, engine.Secret{}, engine.Errorf(engine.KindInvalidConfig, engineID, "parse uri", "unknown engine %q", engineID)
	}
	if !e.Descriptor().SupportsURI {
		return nil, engine.Secret{}, engine.Errorf(engine.KindInvalidConfig, engineID, "parse uri", "%s does not support connection strings", e.Descriptor().DisplayName)
	}
	cfg, sec, err := e.ParseURI(uri)
	if err != nil {
		return nil, engine.Secret{}, err
	}
	return cfg.Params, sec, nil
}

// load must be called with s.mu held.
func (s *Service) load() error {
	if s.loaded {
		return nil
	}
	conns, err := s.store.Load()
	if err != nil {
		return err
	}
	for i := range conns {
		s.migrateLegacyTLS(&conns[i])
	}
	s.conns, s.loaded = conns, true
	return nil
}

// migrateLegacyTLS moves engine-specific TLS params into TLSSettings.
func (s *Service) migrateLegacyTLS(c *Connection) {
	e, ok := s.registry.Get(c.EngineID)
	if !ok {
		return
	}
	family := e.Descriptor().Family
	if c.TLS != nil {
		if rest, dropped := dropKeys(c.Params, netpath.LegacyTLSKeys(family)); dropped {
			c.Params = rest
		}
		return
	}
	if t, rest, ok := netpath.MigrateLegacyTLS(family, c.Params); ok {
		c.TLS, c.Params = fromNetpath(t), rest
	}
}

func dropKeys(params map[string]string, keys []string) (map[string]string, bool) {
	var found bool
	for _, k := range keys {
		if _, ok := params[k]; ok {
			found = true
		}
	}
	if !found {
		return params, false
	}
	out := make(map[string]string, len(params))
	for k, v := range params {
		out[k] = v
	}
	for _, k := range keys {
		delete(out, k)
	}
	return out, true
}

func (s *Service) rlockLoaded() error {
	s.mu.RLock()
	if s.loaded {
		return nil
	}
	s.mu.RUnlock()

	s.mu.Lock()
	err := s.load()
	s.mu.Unlock()
	if err != nil {
		return err
	}
	s.mu.RLock()
	return nil
}

// List returns all connections sorted by folder, then name.
func (s *Service) List(_ context.Context) ([]Connection, error) {
	if err := s.rlockLoaded(); err != nil {
		return nil, err
	}
	out := make([]Connection, len(s.conns))
	for i, c := range s.conns {
		out[i] = c.Clone()
	}
	s.mu.RUnlock()
	slices.SortStableFunc(out, func(a, b Connection) int {
		return cmp.Or(
			cmp.Compare(strings.ToLower(a.Folder), strings.ToLower(b.Folder)),
			cmp.Compare(strings.ToLower(a.Name), strings.ToLower(b.Name)),
		)
	})
	return out, nil
}

// Get returns the connection with id.
func (s *Service) Get(_ context.Context, id string) (Connection, error) {
	if err := s.rlockLoaded(); err != nil {
		return Connection{}, err
	}
	defer s.mu.RUnlock()
	i := s.index(id)
	if i < 0 {
		return Connection{}, ErrNotFound
	}
	return s.conns[i].Clone(), nil
}

func (s *Service) index(id string) int {
	return slices.IndexFunc(s.conns, func(c Connection) bool { return c.ID == id })
}
