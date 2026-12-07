package session

import (
	"context"
	"time"
)

const probeTimeout = 5 * time.Second

// ping checks an idle session's connection without counting as activity.
// A busy session is alive by definition.
func (s *Session) ping(ctx context.Context) error {
	if !s.runMu.TryLock() {
		return nil
	}
	defer s.runMu.Unlock()
	s.mu.Lock()
	closed := s.closed
	s.mu.Unlock()
	if closed {
		return nil
	}
	ctx, cancel := context.WithTimeout(ctx, probeTimeout)
	defer cancel()
	return s.Conn.Ping(ctx)
}

// DropDead closes idle sessions whose connection no longer answers a ping and
// returns how many. Later calls on them fail with ErrNotFound, so the UI
// reconnects instead of waiting on a connection that is gone.
func (m *Manager) DropDead() int {
	m.mu.Lock()
	all := make([]*Session, 0, len(m.sessions))
	for _, s := range m.sessions {
		all = append(all, s)
	}
	m.mu.Unlock()
	dropped := 0
	for _, s := range all {
		err := s.ping(context.Background())
		if err == nil {
			continue
		}
		m.mu.Lock()
		_, still := m.sessions[s.ID]
		delete(m.sessions, s.ID)
		m.mu.Unlock()
		if still {
			m.log.Warn("closing session with a dead connection", "session", s.ID, "err", err)
			m.finish(s)
			dropped++
		}
	}
	return dropped
}
