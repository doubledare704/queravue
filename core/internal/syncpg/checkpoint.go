// Package syncpg implements PostgreSQL-to-PostgreSQL initial snapshot copy,
// mapping validation, foreign-key ordering, preflight orchestration, and
// idempotent streaming apply (ADR 0036).
package syncpg

import (
	"context"
	"sync"
	"time"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

// CheckpointStore persists the last target-committed source checkpoint.
// PR 7 provides the SQLite-backed implementation in tasks.db.
type CheckpointStore interface {
	Save(ctx context.Context, cp changesource.Checkpoint, at time.Time) error
	Load(ctx context.Context) (changesource.Checkpoint, error)
}

// MemoryCheckpointStore is a thread-safe in-memory CheckpointStore for tests.
type MemoryCheckpointStore struct {
	mu sync.Mutex
	cp changesource.Checkpoint
	at time.Time
}

// Save stores cp and at.
func (m *MemoryCheckpointStore) Save(_ context.Context, cp changesource.Checkpoint, at time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.cp = cp
	m.at = at
	return nil
}

// Load returns the last saved checkpoint.
func (m *MemoryCheckpointStore) Load(_ context.Context) (changesource.Checkpoint, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.cp, nil
}
