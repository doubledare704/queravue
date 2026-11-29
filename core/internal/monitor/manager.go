// Package monitor shares one sampler and connection across a session’s monitoring calls.
package monitor

import (
	"context"
	"fmt"
	"sync"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
	"github.com/doubledare704/queravue/core/internal/session"
)

// Clock supplies the sampling timestamps and delays.
type Clock interface {
	Now() time.Time
	After(time.Duration) <-chan time.Time
}

type systemClock struct{}

func (systemClock) Now() time.Time                         { return time.Now() }
func (systemClock) After(d time.Duration) <-chan time.Time { return time.After(d) }

// Manager owns dedicated connections and closes them before the session tunnel.
type Manager struct {
	clock Clock

	mu      sync.Mutex
	entries map[string]*entry
}

// NewManager uses the system clock when clock is nil.
func NewManager(clock Clock) *Manager {
	if clock == nil {
		clock = systemClock{}
	}
	return &Manager{clock: clock, entries: make(map[string]*entry)}
}

type entry struct {
	session *session.Session
	ctx     context.Context
	cancel  context.CancelFunc
	detach  func()
	stop    func() bool

	gate chan struct{}
	conn engine.Conn

	// The manager mutex protects references and retirement.
	refs    int
	closing bool
	done    chan struct{}

	mu          sync.Mutex
	subscribers map[chan Event]struct{}
	stopSampler context.CancelFunc
	interval    time.Duration
	history     history
}

func (m *Manager) acquire(ctx context.Context, s *session.Session) (*entry, error) {
	for {
		m.mu.Lock()
		e := m.entries[s.ID]
		if e == nil {
			lifetime, detach, err := s.AttachCompanion()
			if err != nil {
				m.mu.Unlock()
				return nil, err
			}
			e = &entry{session: s, detach: detach, gate: make(chan struct{}, 1), done: make(chan struct{}),
				subscribers: make(map[chan Event]struct{})}
			e.ctx, e.cancel = context.WithCancel(lifetime)
			m.entries[s.ID] = e
			e.stop = context.AfterFunc(lifetime, func() { m.retire(e) })
		}
		if !e.closing {
			e.refs++
			m.mu.Unlock()
			return e, nil
		}
		m.mu.Unlock()
		select {
		case <-ctx.Done():
			return nil, fmt.Errorf("wait for monitoring connection: %w", ctx.Err())
		case <-e.done:
		}
	}
}

func (m *Manager) release(e *entry) {
	m.mu.Lock()
	e.refs--
	closeEntry := e.refs == 0 && !e.closing
	e.closing = e.closing || closeEntry
	m.mu.Unlock()
	if closeEntry {
		m.closeEntry(e)
	}
}

func (m *Manager) retire(e *entry) {
	m.mu.Lock()
	if e.closing {
		m.mu.Unlock()
		return
	}
	e.closing = true
	m.mu.Unlock()
	m.closeEntry(e)
}

func (m *Manager) closeEntry(e *entry) {
	defer e.detach()
	e.stop()
	e.cancel()
	e.gate <- struct{}{}
	if e.conn != nil {
		closeConnection(e.conn)
		e.conn = nil
	}
	<-e.gate
	m.mu.Lock()
	delete(m.entries, e.session.ID)
	close(e.done)
	m.mu.Unlock()
}

func closeConnection(conn engine.Conn) {
	defer func() { _ = recover() }()
	_ = conn.Close()
}

// WithMonitor serializes operations on the dedicated connection.
func (m *Manager) WithMonitor(ctx context.Context, s *session.Session, fn func(context.Context, engine.Conn, engine.Monitor) error) error {
	e, err := m.acquire(ctx, s)
	if err != nil {
		return err
	}
	defer m.release(e)
	releaseHold := s.Hold()
	defer releaseHold()
	opCtx, cancel := context.WithTimeout(ctx, operationTimeout)
	defer cancel()
	return e.use(opCtx, fn)
}

func (e *entry) use(ctx context.Context, fn func(context.Context, engine.Conn, engine.Monitor) error) (err error) {
	defer func() {
		if recover() != nil {
			err = engine.Errorf(engine.KindServer, e.session.Desc.ID, "monitor", "monitoring driver failed")
		}
	}()
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	stop := context.AfterFunc(e.ctx, cancel)
	defer stop()
	select {
	case e.gate <- struct{}{}:
		defer func() { <-e.gate }()
	case <-ctx.Done():
		return fmt.Errorf("wait for monitoring operation: %w", ctx.Err())
	}
	if e.ctx.Err() != nil {
		return context.Canceled
	}
	if ctx.Err() != nil {
		return fmt.Errorf("monitoring operation: %w", ctx.Err())
	}
	if e.conn == nil {
		conn, err := e.session.OpenCompanion(ctx, monitorutil.ApplicationName)
		if err != nil {
			return fmt.Errorf("open monitoring connection: %w", err)
		}
		e.conn = conn
	}
	source, ok := engine.As[engine.Monitor](e.conn)
	if !ok {
		return engine.Errorf(engine.KindUnsupported, e.session.Desc.ID, "monitor", "monitoring is unavailable on this connection")
	}
	return fn(ctx, e.conn, source)
}
