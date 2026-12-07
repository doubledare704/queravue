// Package session keeps live database connections for the UI. A session owns
// one engine.Conn; statements on it run one at a time. Idle sessions close
// themselves.
package session

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"sync"
	"time"

	"github.com/google/uuid"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// DefaultIdleTimeout closes sessions that run nothing for this long.
const DefaultIdleTimeout = 30 * time.Minute

// DefaultProbeInterval is how often idle sessions are pinged to find dead connections.
const DefaultProbeInterval = 15 * time.Second

var (
	// ErrNotFound means no open session has the id.
	ErrNotFound = errors.New("session: not found")
	// ErrBusy means the session is already running a statement.
	ErrBusy = errors.New("session: busy")
)

// Opener connects to a saved connection. *connections.Service implements it.
type Opener interface {
	Open(ctx context.Context, connectionID string) (engine.Conn, engine.Descriptor, error)
}

// ReleasingOpener is an Opener whose connections hold more than the Conn, such
// as an SSH tunnel. The release function runs after the Conn is closed.
type ReleasingOpener interface {
	OpenReleasing(ctx context.Context, connectionID string) (engine.Conn, engine.Descriptor, func(), error)
}

// CompanionOpener returns a factory that reuses the primary connection’s saved route.
type CompanionOpener interface {
	OpenWithCompanion(ctx context.Context, connectionID string) (engine.Conn, engine.Descriptor, func(), func(context.Context, string) (engine.Conn, error), error)
}

// Session is one live connection.
type Session struct {
	// ID identifies the session on the wire.
	ID string
	// ConnectionID is the ID of the saved connection profile.
	ConnectionID string
	// Conn is the live connection. Use it only inside a Begin/finish pair.
	Conn engine.Conn
	// Desc is the engine descriptor.
	Desc engine.Descriptor
	// Dialect is the SQL dialect of the engine; nil if it is not a SQL engine.
	Dialect sqldialect.Dialect

	now           func() time.Time
	release       func()
	lifetime      context.Context
	endLifetime   context.CancelFunc
	companions    sync.WaitGroup
	holdsWG       sync.WaitGroup
	openCompanion func(context.Context, string) (engine.Conn, error)

	runMu sync.Mutex // held while a statement runs

	mu       sync.Mutex
	cancel   context.CancelFunc
	holds    int
	lastUsed time.Time
	closed   bool
}

// Begin marks the session busy and returns a context to run a statement
// with; Cancel cancels it. Call finish when the statement ends. ErrBusy if a
// statement is already running.
func (s *Session) Begin(parent context.Context) (ctx context.Context, finish func(), err error) {
	if !s.runMu.TryLock() {
		return nil, nil, ErrBusy
	}
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		s.runMu.Unlock()
		return nil, nil, ErrNotFound
	}
	ctx, cancel := context.WithCancel(parent)
	s.cancel = cancel
	s.lastUsed = s.now()
	s.mu.Unlock()
	var once sync.Once
	return ctx, func() {
		once.Do(func() {
			cancel()
			s.mu.Lock()
			s.cancel = nil
			s.lastUsed = s.now()
			s.mu.Unlock()
			s.runMu.Unlock()
		})
	}, nil
}

// Cancel cancels the running statement, if any.
func (s *Session) Cancel() {
	s.mu.Lock()
	c := s.cancel
	s.mu.Unlock()
	if c != nil {
		c()
	}
}

func (s *Session) idleSince() (time.Time, bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.lastUsed, s.cancel == nil && s.holds == 0
}

// Touch records activity so the session does not count as idle.
func (s *Session) Touch() {
	s.mu.Lock()
	s.lastUsed = s.now()
	s.mu.Unlock()
}

// Hold keeps the session from idling out until release is called. Unlike
// Begin it does not exclude other calls: key-value reads and subscriptions
// overlap.
func (s *Session) Hold() (release func()) {
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		return func() {}
	}
	s.holds++
	s.holdsWG.Add(1)
	s.lastUsed = s.now()
	s.mu.Unlock()
	var once sync.Once
	return func() {
		once.Do(func() {
			s.mu.Lock()
			s.holds--
			s.lastUsed = s.now()
			s.mu.Unlock()
			s.holdsWG.Done()
		})
	}
}

// AttachCompanion registers work that must release its connection before the session's tunnel closes.
func (s *Session) AttachCompanion() (context.Context, func(), error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.closed {
		return nil, nil, ErrNotFound
	}
	s.companions.Add(1)
	return s.lifetime, s.companions.Done, nil
}

// OpenCompanion uses the session’s established route. The caller must hold a companion attachment.
func (s *Session) OpenCompanion(ctx context.Context, applicationName string) (engine.Conn, error) {
	return s.openCompanion(ctx, applicationName)
}

// shutdown cancels any statement, waits for it, and closes the connection.
func (s *Session) shutdown() error {
	s.mu.Lock()
	s.closed = true
	s.mu.Unlock()
	s.endLifetime()
	s.Cancel()
	s.companions.Wait()
	s.holdsWG.Wait()
	s.runMu.Lock()
	defer s.runMu.Unlock()
	err := s.Conn.Close()
	if s.release != nil {
		s.release()
	}
	return err
}

// Manager owns all open sessions.
type Manager struct {
	opener  Opener
	idle    time.Duration
	log     *slog.Logger
	now     func() time.Time
	onClose func(sessionID string)
	onOpen  func(*Session)
	probe   time.Duration

	mu       sync.Mutex
	sessions map[string]*Session
	stop     chan struct{}
	stopped  bool
}

// Option configures a Manager.
type Option func(*Manager)

// WithIdleTimeout sets the idle timeout; <= 0 keeps the default.
func WithIdleTimeout(d time.Duration) Option {
	return func(m *Manager) {
		if d > 0 {
			m.idle = d
		}
	}
}

// WithProbeInterval sets how often idle sessions are pinged; <= 0 keeps the default.
func WithProbeInterval(d time.Duration) Option {
	return func(m *Manager) {
		if d > 0 {
			m.probe = d
		}
	}
}

// WithClock sets the time source (tests).
func WithClock(now func() time.Time) Option { return func(m *Manager) { m.now = now } }

// WithLogger sets the logger.
func WithLogger(l *slog.Logger) Option { return func(m *Manager) { m.log = l } }

// WithOnClose registers a hook called after a session closes, for example to
// drop its spooled results.
func WithOnClose(f func(sessionID string)) Option { return func(m *Manager) { m.onClose = f } }

// WithOnOpen registers a hook called after a session opens, for example to
// warm its schema catalog in the background. It must not block.
func WithOnOpen(f func(*Session)) Option { return func(m *Manager) { m.onOpen = f } }

// NewManager returns a Manager and starts its idle sweeper. Call Shutdown to
// stop it and close all sessions.
func NewManager(opener Opener, opts ...Option) *Manager {
	m := &Manager{
		opener: opener, idle: DefaultIdleTimeout, probe: DefaultProbeInterval, log: slog.Default(), now: time.Now,
		sessions: map[string]*Session{}, stop: make(chan struct{}),
	}
	for _, o := range opts {
		o(m)
	}
	go m.janitor()
	return m
}

// Open connects and registers a session.
func (m *Manager) Open(ctx context.Context, connectionID string) (*Session, error) {
	var (
		conn      engine.Conn
		desc      engine.Descriptor
		release   func()
		err       error
		companion func(context.Context, string) (engine.Conn, error)
	)
	if co, ok := m.opener.(CompanionOpener); ok {
		conn, desc, release, companion, err = co.OpenWithCompanion(ctx, connectionID)
	} else if ro, ok := m.opener.(ReleasingOpener); ok {
		conn, desc, release, err = ro.OpenReleasing(ctx, connectionID)
	} else {
		conn, desc, err = m.opener.Open(ctx, connectionID)
	}
	if err != nil {
		return nil, err
	}
	if companion == nil {
		companion = func(ctx context.Context, _ string) (engine.Conn, error) {
			conn, _, err := m.opener.Open(ctx, connectionID)
			return conn, err
		}
	}
	lifetime, endLifetime := context.WithCancel(context.Background())
	s := &Session{ID: uuid.NewString(), ConnectionID: connectionID, Conn: conn, Desc: desc, now: m.now, lastUsed: m.now(), release: release,
		lifetime: lifetime, endLifetime: endLifetime, openCompanion: companion}
	s.Dialect, _ = sqldialect.Of(conn)
	m.mu.Lock()
	if m.stopped {
		m.mu.Unlock()
		_ = s.shutdown()
		return nil, fmt.Errorf("session: manager is shut down")
	}
	m.sessions[s.ID] = s
	m.mu.Unlock()
	if m.onOpen != nil {
		m.onOpen(s)
	}
	return s, nil
}

// Get returns an open session.
func (m *Manager) Get(id string) (*Session, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	s, ok := m.sessions[id]
	if !ok {
		return nil, ErrNotFound
	}
	return s, nil
}

// Close ends a session. Unknown ids are ignored.
func (m *Manager) Close(id string) {
	m.mu.Lock()
	s, ok := m.sessions[id]
	delete(m.sessions, id)
	m.mu.Unlock()
	if ok {
		m.finish(s)
	}
}

func (m *Manager) finish(s *Session) {
	if err := s.shutdown(); err != nil {
		m.log.Warn("close session connection", "session", s.ID, "err", err)
	}
	if m.onClose != nil {
		m.onClose(s.ID)
	}
}

// Len returns the number of open sessions.
func (m *Manager) Len() int {
	m.mu.Lock()
	defer m.mu.Unlock()
	return len(m.sessions)
}

// Sweep closes sessions idle for longer than the timeout and returns how many.
func (m *Manager) Sweep() int {
	now := m.now()
	var victims []*Session
	m.mu.Lock()
	for id, s := range m.sessions {
		if last, idle := s.idleSince(); idle && now.Sub(last) > m.idle {
			victims = append(victims, s)
			delete(m.sessions, id)
		}
	}
	m.mu.Unlock()
	for _, s := range victims {
		m.log.Info("closing idle session", "session", s.ID)
		m.finish(s)
	}
	return len(victims)
}

func (m *Manager) janitor() {
	every := min(max(m.idle/4, time.Second), time.Minute)
	t := time.NewTicker(every)
	defer t.Stop()
	p := time.NewTicker(m.probe)
	defer p.Stop()
	for {
		select {
		case <-t.C:
			m.Sweep()
		case <-p.C:
			m.DropDead()
		case <-m.stop:
			return
		}
	}
}

// CloseAll closes every open session and keeps the manager usable.
func (m *Manager) CloseAll() {
	m.mu.Lock()
	all := m.sessions
	m.sessions = map[string]*Session{}
	m.mu.Unlock()
	for _, s := range all {
		m.finish(s)
	}
}

// Shutdown stops the sweeper and closes every session.
func (m *Manager) Shutdown() {
	m.mu.Lock()
	if m.stopped {
		m.mu.Unlock()
		return
	}
	m.stopped = true
	close(m.stop)
	all := m.sessions
	m.sessions = map[string]*Session{}
	m.mu.Unlock()
	for _, s := range all {
		m.finish(s)
	}
}

// IDsForConnection lists the open sessions of a saved connection.
func (m *Manager) IDsForConnection(connectionID string) []string {
	m.mu.Lock()
	defer m.mu.Unlock()
	var ids []string
	for id, s := range m.sessions {
		if s.ConnectionID == connectionID {
			ids = append(ids, id)
		}
	}
	return ids
}
