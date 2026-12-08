package tasks

import (
	"context"
	"errors"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/changesource"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

var errCrash = errors.New("simulated process exit")

func TestCopyWALLimitExplainsHowToRecover(t *testing.T) {
	progress := &syncProgress{status: &v1.GetSyncStatusResponse{Phase: v1.SyncPhase_SYNC_PHASE_COPYING}}
	err := progress.sample(time.Now(), 1025, 1024, time.Minute)
	var attention *AttentionError
	if !errors.As(err, &attention) || attention.Reason != "retained_wal_limit" || !strings.Contains(attention.Message, "initial copy") {
		t.Fatalf("unexpected copy guard error %v", err)
	}
}

type boundarySession struct {
	syncSession
	rows   map[int]bool
	apply  func(context.Context) error
	ackErr error
}

func (s *boundarySession) Apply(ctx context.Context, tx changesource.Transaction) (uint64, uint64, error) {
	if s.apply != nil {
		if err := s.apply(ctx); err != nil {
			return 0, 0, err
		}
	}
	for _, change := range tx.Changes {
		id := change.Key["id"].(int)
		if change.Op == changesource.OpDelete {
			delete(s.rows, id)
		} else {
			s.rows[id] = true
		}
	}
	return uint64(len(tx.Changes)), 0, nil
}
func (s *boundarySession) Acknowledge(context.Context, changesource.Spec, changesource.Checkpoint) error {
	return s.ackErr
}
func (s *boundarySession) RetainedBytes(context.Context, changesource.Spec) (uint64, error) {
	return 0, nil
}

type failSave struct{ checkpointWriter }

func (failSave) Save(context.Context, changesource.Checkpoint, time.Time) error { return errCrash }

func TestSyncRestartAtDurabilityBoundaries(t *testing.T) {
	for _, stage := range []string{"after read", "after apply", "after checkpoint"} {
		t.Run(stage, func(t *testing.T) {
			ctx := context.Background()
			path := filepath.Join(t.TempDir(), "tasks.db")
			store, err := OpenRunStore(path, nil)
			if err != nil {
				t.Fatal(err)
			}
			cp := store.Checkpoints("job", "spec")
			session := &boundarySession{rows: map[int]bool{1: true}}
			p := syncPipeline{session: session, store: cp, progress: &syncProgress{status: &v1.GetSyncStatusResponse{}}}
			tx := changesource.Transaction{End: "end", Changes: []changesource.Change{
				{Op: changesource.OpDelete, Key: map[string]any{"id": 1}},
				{Op: changesource.OpInsert, Key: map[string]any{"id": 2}},
			}}
			switch stage {
			case "after read":
				session.apply = func(context.Context) error { return errCrash }
			case "after apply":
				p.store = failSave{cp}
			case "after checkpoint":
				session.ackErr = errCrash
			}
			if err := p.apply(ctx, tx); !errors.Is(err, errCrash) {
				t.Fatalf("exit error = %v", err)
			}
			if err := store.Close(); err != nil {
				t.Fatal(err)
			}
			store, err = OpenRunStore(path, nil)
			if err != nil {
				t.Fatal(err)
			}
			defer func() { _ = store.Close() }()
			cp = store.Checkpoints("job", "spec")
			p.store = cp
			session.apply, session.ackErr = nil, nil
			position, err := cp.Load(ctx)
			if err != nil {
				t.Fatal(err)
			}
			if position == "" {
				if err := p.apply(ctx, tx); err != nil {
					t.Fatal(err)
				}
			}
			if position != "" && stage != "after checkpoint" {
				t.Fatalf("position advanced after %s", stage)
			}
			if len(session.rows) != 1 || !session.rows[2] {
				t.Fatal("target does not match source after restart")
			}
		})
	}
}

func TestSyncLagGuardCancelsBlockedTarget(t *testing.T) {
	ctx, cancel := context.WithCancelCause(context.Background())
	defer cancel(nil)
	started := make(chan struct{})
	session := &boundarySession{apply: func(ctx context.Context) error { close(started); <-ctx.Done(); return ctx.Err() }}
	now := time.Now()
	progress := &syncProgress{status: &v1.GetSyncStatusResponse{}, oldest: now}
	p := syncPipeline{session: session, progress: progress, lagLimit: 30 * time.Millisecond, guardInterval: time.Millisecond}
	stopped := make(chan struct{})
	applied := make(chan error, 1)
	go p.monitor(ctx, cancel, stopped)
	go func() { applied <- p.apply(ctx, changesource.Transaction{CommitTime: now}) }()
	<-started
	select {
	case err := <-applied:
		var attention *AttentionError
		if !errors.Is(err, context.Canceled) || !errors.As(context.Cause(ctx), &attention) {
			t.Fatalf("apply: %v, guard: %v", err, context.Cause(ctx))
		}
	case <-time.After(3 * time.Second):
		t.Fatal("lag guard did not cancel the blocked target")
	}
	<-stopped
}
