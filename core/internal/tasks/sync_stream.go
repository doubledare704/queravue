package tasks

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"sync"
	"time"

	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/changesource"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type syncSession interface {
	changesource.Source
	Copy(context.Context, changesource.Snapshot) (uint64, error)
	Apply(context.Context, changesource.Transaction) (uint64, uint64, error)
}

type checkpointWriter interface {
	Save(context.Context, changesource.Checkpoint, time.Time) error
}
type syncProgress struct {
	mu         sync.Mutex
	status     *v1.GetSyncStatusResponse
	oldest     time.Time
	applied    uint64
	lastSample time.Time
	sampled    uint64
}

func (p *syncProgress) snapshot() *v1.GetSyncStatusResponse {
	p.mu.Lock()
	defer p.mu.Unlock()
	return proto.Clone(p.status).(*v1.GetSyncStatusResponse)
}
func (p *syncProgress) phase(phase v1.SyncPhase) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.status.Phase = phase
}

func (p *syncProgress) committed(cp changesource.Checkpoint, now time.Time) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.status.Checkpoint = string(cp)
	p.status.CheckpointAt = timestamppb.New(now)
}

func (p *syncProgress) sample(now time.Time, retained uint64, walLimit uint64, lagLimit time.Duration) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.status.RetainedBytes = retained
	if !p.lastSample.IsZero() && now.After(p.lastSample) {
		p.status.ChangesPerSecond = float64(p.applied-p.sampled) / now.Sub(p.lastSample).Seconds()
	}
	p.lastSample, p.sampled = now, p.applied
	if retained > walLimit {
		if p.status.GetPhase() == v1.SyncPhase_SYNC_PHASE_COPYING {
			return &AttentionError{Reason: "retained_wal_limit", Message: "initial copy reached the retained WAL limit; drop the slot, then re-copy with less source write activity or a higher limit that fits the source disk"}
		}
		return &AttentionError{Reason: "retained_wal_limit", Message: "retained WAL exceeded the limit; drop the slot and re-copy"}
	}
	if !p.oldest.IsZero() {
		p.status.LagSeconds = max(0, now.Sub(p.oldest).Seconds())
		if now.Sub(p.oldest) > lagLimit {
			return &AttentionError{Reason: "lag_limit", Message: "target lag exceeded the limit; check the target and resume sync"}
		}
	}
	return nil
}

type syncPipeline struct {
	session                 syncSession
	spec                    changesource.Spec
	store                   checkpointWriter
	progress                *syncProgress
	walLimit                uint64
	lagLimit, guardInterval time.Duration
}

func (p *syncPipeline) monitor(ctx context.Context, cancel context.CancelCauseFunc, done chan<- struct{}) {
	defer close(done)
	defer func() {
		if recover() != nil {
			slog.Error("sync guard failed")
			cancel(errors.New("sync guard failed"))
		}
	}()
	tick := time.NewTicker(p.guardInterval)
	defer tick.Stop()
	for {
		probe, stop := context.WithTimeout(ctx, 5*time.Second)
		retained, err := p.session.RetainedBytes(probe, p.spec)
		stop()
		if err == nil {
			err = p.progress.sample(time.Now(), retained, p.walLimit, p.lagLimit)
		}
		if err != nil {
			cancel(err)
			return
		}
		select {
		case <-ctx.Done():
			return
		case <-tick.C:
		}
	}
}

func (p *syncPipeline) read(ctx context.Context, from changesource.Checkpoint, out chan<- changesource.Transaction, failure chan<- error, done chan<- struct{}) {
	var err error
	defer close(done)
	defer close(out)
	defer func() {
		if recover() != nil {
			slog.Error("sync reader failed")
			err = errors.New("sync reader failed")
		}
		failure <- err
	}()
	err = p.session.Stream(ctx, p.spec, from, func(tx changesource.Transaction) error {
		select {
		case <-ctx.Done():
			return fmt.Errorf("sync: stop reading changes: %w", ctx.Err())
		case out <- tx:
			return nil
		}
	})
}

func (p *syncPipeline) stream(ctx context.Context, from changesource.Checkpoint) error {
	ctx, cancel := context.WithCancel(ctx)
	transactions := make(chan changesource.Transaction)
	failure := make(chan error, 1)
	done := make(chan struct{})
	go p.read(ctx, from, transactions, failure, done)
	defer func() { cancel(); <-done }()
	ticker := time.NewTicker(250 * time.Millisecond)
	defer ticker.Stop()
	var batch changesource.Transaction
	flush := func() error {
		if len(batch.Changes) == 0 && batch.End == "" {
			return nil
		}
		err := p.apply(ctx, batch)
		batch = changesource.Transaction{}
		return err
	}
	for {
		select {
		case <-ctx.Done():
			return fmt.Errorf("sync: stop applying changes: %w", ctx.Err())
		case <-ticker.C:
			if err := flush(); err != nil {
				return err
			}
		case tx, ok := <-transactions:
			if !ok {
				err := <-failure
				if err != nil {
					return err
				}
				if err = flush(); err != nil {
					return err
				}
				return errors.New("sync stream ended")
			}
			if len(batch.Changes)+len(tx.Changes) > 1000 || batch.Bytes+tx.Bytes > 8<<20 || tx.End == "" {
				if err := flush(); err != nil {
					return err
				}
			}
			if len(batch.Changes) == 0 && len(tx.Changes) > 0 {
				p.progress.mu.Lock()
				p.progress.oldest = tx.CommitTime
				p.progress.mu.Unlock()
			}
			if len(batch.Changes) == 0 {
				batch = tx
			} else {
				batch.Changes = append(batch.Changes, tx.Changes...)
				batch.End = tx.End
				batch.CommitTime = tx.CommitTime
				batch.Bytes += tx.Bytes
			}
			if len(batch.Changes) >= 1000 || tx.End == "" {
				if err := flush(); err != nil {
					return err
				}
			}
		}
	}
}

func (p *syncPipeline) apply(ctx context.Context, tx changesource.Transaction) error {
	applied, skipped, err := p.session.Apply(ctx, tx)
	if err != nil {
		return err
	}
	now := time.Now()
	if tx.End != "" {
		if err := p.store.Save(ctx, tx.End, now); err != nil {
			return err
		}
		p.progress.committed(tx.End, now)
		if err := p.session.Acknowledge(ctx, p.spec, tx.End); err != nil {
			return err
		}
	}
	p.progress.mu.Lock()
	defer p.progress.mu.Unlock()
	p.progress.applied += applied
	p.progress.status.SkippedDeletes += skipped
	if !tx.CommitTime.IsZero() {
		p.progress.status.LagSeconds = max(0, now.Sub(tx.CommitTime).Seconds())
	}
	p.progress.oldest = time.Time{}
	return nil
}
