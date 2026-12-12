package tasks

import (
	"context"
	"errors"
	"fmt"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const slotCleanupTimeout = 5 * time.Second

// ErrSlotCleanup reports that the source resources may still exist.
var ErrSlotCleanup = errors.New("tasks: source cleanup could not be confirmed")

// DropSyncSlot pauses sync before removing its source state and checkpoint.
func (m *Manager) DropSyncSlot(ctx context.Context, jobID string) error {
	return m.cleanupSync(ctx, jobID, false)
}

func (m *Manager) cleanupSync(ctx context.Context, jobID string, deleting bool) error {
	release, err := m.Scheduler.QuiesceJob(ctx, jobID)
	if err != nil {
		return err
	}
	defer release()
	job, ok := m.Jobs.Get(jobID)
	if !ok {
		return ErrJobNotFound
	}
	if job.GetSync() == nil {
		return ErrJobInvalid
	}
	if job.GetEnabled() {
		if _, err := m.Jobs.Mutate(jobID, func(job *queravuev1.Job) error {
			job.Enabled = false
			return nil
		}); err != nil {
			return err
		}
	}
	sourceID, handle, err := m.Runs.syncSlot(ctx, jobID)
	if err != nil {
		return fmt.Errorf("tasks: read owned slot: %w", err)
	}
	var orphan bool
	if handle != "" {
		dropCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), slotCleanupTimeout)
		orphan = m.dropSyncSlot == nil || m.dropSyncSlot(dropCtx, sourceID, handle) != nil
		cancel()
	}
	if orphan && !deleting {
		return ErrSlotCleanup
	}
	saveCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), slotCleanupTimeout)
	defer cancel()
	if err := m.Runs.forgetSync(saveCtx, jobID, orphan); err != nil {
		return fmt.Errorf("tasks: record slot cleanup: %w", err)
	}
	m.slots.forget(jobID)
	if deleting {
		if err := m.Jobs.Delete(jobID); err != nil {
			return err
		}
	}
	if orphan {
		m.Runs.log.Warn("tasks: deleted sync job left a possible replication slot", "job", jobID)
	}
	return nil
}
