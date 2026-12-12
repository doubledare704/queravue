package tasks

import (
	"context"
	"errors"

	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/changesource"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// SyncStatus reads live progress or the last persisted state.
func (m *Manager) SyncStatus(ctx context.Context, jobID string) (*v1.GetSyncStatusResponse, error) {
	job, ok := m.Jobs.Get(jobID)
	if !ok || job.GetSync() == nil {
		return nil, ErrJobNotFound
	}
	runner, _ := m.Registry.Runner(KindSync)
	if r, ok := runner.(*syncRunner); ok {
		r.mu.Lock()
		active := r.active[jobID]
		r.mu.Unlock()
		if active != nil {
			return active.snapshot(), nil
		}
	}
	out := &v1.GetSyncStatusResponse{Phase: v1.SyncPhase_SYNC_PHASE_PAUSED}
	slot, err := m.stoppedSlot(ctx, jobID, false)
	if err != nil {
		return nil, err
	}
	out.HoldsSlot, out.RetainedBytes, out.RetainedUnknown = slot.holds, slot.retained, slot.holds && !slot.known
	if slot.holds && slot.known {
		out.RetainedReadAt = timestamppb.New(slot.readAt)
	}
	cp, at, err := m.Runs.Checkpoints(jobID, checkpointHash(job.GetSync())).Read(ctx)
	if err != nil && !errors.Is(err, changesource.ErrRecopyRequired) {
		return nil, err
	}
	if cp != "" {
		out.Checkpoint = string(cp)
		out.CheckpointAt = timestamppb.New(at)
	}
	if !job.GetEnabled() {
		message, err := m.Runs.syncAttention(ctx, jobID, job.GetVersion())
		if err != nil {
			return nil, err
		}
		if message != "" {
			out.Phase = v1.SyncPhase_SYNC_PHASE_NEEDS_ATTENTION
			out.Error = &v1.CompareError{Kind: v1.CompareErrorKind_COMPARE_ERROR_KIND_PREFLIGHT_FAILED, Message: message}
			return out, nil
		}
	}
	runs, _, err := m.Runs.ListRuns(ctx, RunFilter{JobID: jobID, Limit: 1})
	if err != nil {
		return nil, err
	}
	if job.GetEnabled() {
		out.Phase = v1.SyncPhase_SYNC_PHASE_PREFLIGHT
		if len(runs) > 0 && runs[0].Status == StatusQueued && runs[0].ErrorKind != "" {
			out.Error = &v1.CompareError{Kind: v1.CompareErrorKind_COMPARE_ERROR_KIND_PREFLIGHT_FAILED, Message: runs[0].Reason, Hint: runs[0].ErrorMessage}
		}
	}
	return out, nil
}
