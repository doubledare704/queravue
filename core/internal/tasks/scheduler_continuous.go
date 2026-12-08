package tasks

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"syscall"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func jobConnections(job *queravuev1.Job) [2]string {
	if spec := job.GetCompare(); spec != nil {
		return [2]string{spec.GetSourceConnectionId(), spec.GetTargetConnectionId()}
	}
	if spec := job.GetSync(); spec != nil {
		return [2]string{spec.GetSourceConnectionId(), spec.GetTargetConnectionId()}
	}
	return [2]string{job.GetConnectionId()}
}

func (s *Scheduler) evaluateContinuous(ctx context.Context, job *queravuev1.Job) {
	if !job.GetEnabled() || job.GetDefinitionError() != nil {
		s.CancelJob(ctx, job.GetId())
		return
	}
	s.mu.Lock()
	active, running := s.runningOfJobLocked(job.GetId())
	if running && active.version != job.GetVersion() {
		active.cancelReq = true
		active.cancel()
	}
	s.mu.Unlock()
	if running {
		return
	}
	_, err := s.enqueueContinuous(ctx, job, queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_UNSPECIFIED)
	if err != nil && !errors.Is(err, ErrJobBusy) {
		s.logContinuousFailure("tasks: queue continuous job", job.GetId(), err)
	}
}

func (s *Scheduler) enqueueContinuous(ctx context.Context, job *queravuev1.Job, trigger queravuev1.RunTriggerKind) (string, error) {
	id := job.GetId()
	s.mu.Lock()
	if s.baseCtx.Err() != nil || s.admitting[id] != nil || s.admitLocked(job) != "" {
		s.mu.Unlock()
		return "", ErrJobBusy
	}
	done := make(chan struct{})
	s.admitting[id] = done
	s.mu.Unlock()

	now := s.now()
	run := s.newRun(job, trigger, now)
	_, err := s.cfg.Runs.InsertRun(ctx, run)
	s.mu.Lock()
	delete(s.admitting, id)
	current, exists := s.cfg.Jobs.Get(id)
	canceled := !exists || !current.GetEnabled() || current.GetVersion() != job.GetVersion() || s.quiescing[id] || s.baseCtx.Err() != nil
	if err == nil && !canceled {
		s.queue = append(s.queue, &queuedRun{run: run, enqueuedAt: now})
	}
	s.mu.Unlock()
	defer close(done)
	if err != nil {
		return "", err
	}
	if canceled {
		run.Status, run.FinishedAt, run.Reason = StatusCanceled, s.now(), "the job was stopped before it could start"
		if err := s.cfg.Runs.UpdateRun(ctx, run); err != nil {
			return "", err
		}
	}
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	if !canceled {
		s.dispatch(ctx)
	}
	return run.ID, nil
}

func (s *Scheduler) pauseContinuous(job *queravuev1.Job) {
	_, err := s.cfg.Jobs.Mutate(job.GetId(), func(j *queravuev1.Job) error {
		if j.GetVersion() != job.GetVersion() || !j.GetEnabled() {
			return ErrConflict
		}
		j.Enabled = false
		return nil
	})
	if err != nil && !errors.Is(err, ErrJobNotFound) && !errors.Is(err, ErrConflict) {
		s.logContinuousFailure("tasks: pause continuous job", job.GetId(), err)
	}
}

func (s *Scheduler) logContinuousFailure(message, jobID string, err error) {
	var sqliteError interface{ Code() int }
	switch {
	case errors.As(err, &sqliteError):
		s.cfg.Logger.Error(message, "job", jobID, "sqlite_code", sqliteError.Code())
	case errors.Is(err, syscall.ENOSPC):
		s.cfg.Logger.Error(message, "job", jobID, "cause", "disk full")
	case errors.Is(err, fs.ErrPermission):
		s.cfg.Logger.Error(message, "job", jobID, "cause", "permission denied")
	default:
		s.cfg.Logger.Error(message, "job", jobID, "cause", "local persistence failed")
	}
}

// QuiesceJob waits for shutdown and holds admission until cleanup releases it.
func (s *Scheduler) QuiesceJob(ctx context.Context, id string) (func(), error) {
	s.mu.Lock()
	if s.quiescing[id] {
		s.mu.Unlock()
		return nil, ErrJobBusy
	}
	s.quiescing[id] = true
	admitting := s.admitting[id]
	var done chan struct{}
	if ar, ok := s.runningOfJobLocked(id); ok {
		done = ar.done
	}
	s.mu.Unlock()

	release := func() { s.mu.Lock(); delete(s.quiescing, id); s.mu.Unlock(); s.Kick() }
	s.CancelJob(ctx, id)
	for _, ch := range []chan struct{}{admitting, done} {
		if ch == nil {
			continue
		}
		select {
		case <-ch:
		case <-ctx.Done():
			release()
			return nil, fmt.Errorf("tasks: wait for sync shutdown: %w", ctx.Err())
		}
	}
	return release, nil
}
