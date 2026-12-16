package tasks

import (
	"context"
	"fmt"
	"time"

	"github.com/doubledare704/queravue/core/internal/crashreport"

	"github.com/google/uuid"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type startedRun struct {
	ar  *activeRun
	job *queravuev1.Job
}

func (s *Scheduler) newRun(job *queravuev1.Job, trigger queravuev1.RunTriggerKind, scheduled time.Time) Run {
	return Run{
		ID: uuid.NewString(), JobID: job.GetId(), JobName: job.GetName(), Kind: KindOf(job.GetKind()),
		Status: StatusQueued, Trigger: trigger, ScheduledAt: scheduled,
	}
}

func (s *Scheduler) fire(ctx context.Context, job *queravuev1.Job, t BuiltTrigger, at time.Time, kind queravuev1.RunTriggerKind, now time.Time) {
	run := s.newRun(job, kind, at)
	run.FireKey = FireKey(job.GetId(), t.Def.GetId(), at)
	s.mu.Lock()
	skip := s.admitLocked(job)
	if skip != "" {
		s.mu.Unlock()
		run.Status, run.FinishedAt, run.Reason = StatusSkipped, now, skip
		inserted, err := s.cfg.Runs.InsertRun(ctx, run)
		if err != nil {
			s.cfg.Logger.Warn("tasks: record fire", "job", job.GetId(), "err", err)
			return
		}
		if inserted {
			s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
		}
		return
	}
	inserted, err := s.cfg.Runs.InsertRun(ctx, run)
	if err != nil {
		s.cfg.Logger.Warn("tasks: record fire", "job", job.GetId(), "err", err)
	}
	if err == nil && inserted {
		s.queue = append(s.queue, &queuedRun{run: run, enqueuedAt: now})
	}
	s.mu.Unlock()
	if err == nil && inserted {
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	}
}

// admitLocked applies the overlap policy and the queue cap; it returns the
// reason a fire is SKIPPED, or "" when it may queue.
func (s *Scheduler) admitLocked(job *queravuev1.Job) string {
	if s.quiescing[job.GetId()] {
		return "the job is stopping"
	}
	policy := PolicyOf(job.GetPolicy())
	busy, waiting := false, false
	if _, ok := s.runningOfJobLocked(job.GetId()); ok {
		busy = true
	}
	for _, q := range s.queue {
		if q.run.JobID != job.GetId() {
			continue
		}
		busy = true
		waiting = waiting || q.notBefore.IsZero()
	}
	switch {
	case busy && (job.GetSync() != nil || policy.Overlap != queravuev1.OverlapPolicy_OVERLAP_POLICY_QUEUE):
		return "a previous run of this job is still active"
	case waiting:
		return "a run of this job is already waiting"
	case len(s.queue)+len(s.admitting) >= QueueCap:
		return "the run queue is full"
	}
	return ""
}

func (s *Scheduler) runningOfJobLocked(jobID string) (*activeRun, bool) {
	for _, ar := range s.running {
		if ar.run.JobID == jobID {
			return ar, true
		}
	}
	return nil, false
}

// RunNow queues a manual run of a job.
func (s *Scheduler) RunNow(ctx context.Context, jobID string) (string, error) {
	job, ok := s.cfg.Jobs.Get(jobID)
	if !ok {
		return "", ErrJobNotFound
	}
	if job.GetDefinitionError() != nil || job.GetSync() != nil && !job.GetEnabled() {
		return "", ErrJobInvalid
	}
	if job.GetSync() != nil {
		return s.enqueueContinuous(ctx, job, queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_MANUAL)
	}
	now := s.now()
	run := s.newRun(job, queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_MANUAL, now)
	s.mu.Lock()
	if skip := s.admitLocked(job); skip != "" {
		s.mu.Unlock()
		return "", ErrJobBusy
	}
	if _, err := s.cfg.Runs.InsertRun(ctx, run); err != nil {
		s.mu.Unlock()
		return "", err
	}
	s.queue = append(s.queue, &queuedRun{run: run, enqueuedAt: now})
	s.mu.Unlock()
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	s.dispatch(s.baseCtx)
	return run.ID, nil
}

func (s *Scheduler) expireQueue(ctx context.Context, now time.Time) {
	var expired []Run
	s.mu.Lock()
	kept := s.queue[:0]
	for _, q := range s.queue {
		if q.run.Kind != KindSync && q.notBefore.IsZero() && now.Sub(q.enqueuedAt) > s.cfg.QueueWait {
			q.run.Status, q.run.FinishedAt = StatusSkipped, now
			q.run.Reason = fmt.Sprintf("waited %s for a free slot", s.cfg.QueueWait)
			expired = append(expired, q.run)
			continue
		}
		kept = append(kept, q)
	}
	s.queue = kept
	s.mu.Unlock()
	for _, run := range expired {
		_ = s.cfg.Runs.UpdateRun(ctx, run)
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	}
}

// dispatch starts queued runs while the global and per-connection limits allow.
func (s *Scheduler) dispatch(ctx context.Context) {
	if s.baseCtx.Err() != nil {
		return
	}
	now := s.now()
	var canceled []Run
	var started []startedRun
	s.mu.Lock()
	if s.baseCtx.Err() != nil {
		s.mu.Unlock()
		return
	}
	syncs, finite := 0, 0
	for _, run := range s.running {
		if run.run.Kind == KindSync {
			syncs++
		} else {
			finite++
		}
	}
	for i := 0; i < len(s.queue); {
		q := s.queue[i]
		if (q.run.Kind == KindSync && syncs >= s.cfg.MaxConcurrentSync) || (q.run.Kind != KindSync && finite >= s.cfg.MaxConcurrent) {
			i++
			continue
		}
		if !q.notBefore.IsZero() && now.Before(q.notBefore) {
			i++
			continue
		}
		job, ok := s.cfg.Jobs.Get(q.run.JobID)
		if !ok {
			s.queue = append(s.queue[:i], s.queue[i+1:]...)
			run := q.run
			run.Status, run.FinishedAt, run.Reason = StatusCanceled, now, "the job was deleted"
			canceled = append(canceled, run)
			continue
		}
		if _, busy := s.runningOfJobLocked(q.run.JobID); s.quiescing[q.run.JobID] || job.GetSync() != nil && !job.GetEnabled() || busy || s.connectionBusyLocked(job) || s.queuedAheadLocked(i) {
			i++
			continue
		}
		s.queue = append(s.queue[:i], s.queue[i+1:]...)
		started = append(started, startedRun{ar: s.claimLocked(job, q.run, now), job: job})
		if q.run.Kind == KindSync {
			syncs++
		} else {
			finite++
		}
	}
	s.mu.Unlock()
	for _, run := range canceled {
		_ = s.cfg.Runs.UpdateRun(ctx, run)
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
		if logger, ok := s.cfg.Logs.Active(run.ID); ok {
			logger.Close()
		}
	}
	for _, st := range started {
		s.launch(ctx, st.ar, st.job)
	}
}

func (s *Scheduler) queuedAheadLocked(index int) bool {
	for _, earlier := range s.queue[:index] {
		if earlier.run.JobID == s.queue[index].run.JobID {
			return true
		}
	}
	return false
}

func (s *Scheduler) connectionBusyLocked(job *queravuev1.Job) bool {
	for _, id := range jobConnections(job) {
		if id != "" {
			if _, busy := s.connBusy[id]; busy {
				return true
			}
		}
	}
	return false
}

func (s *Scheduler) claimLocked(job *queravuev1.Job, run Run, now time.Time) *activeRun {
	runCtx, cancel := context.WithCancel(s.baseCtx)
	run.Status, run.Reason = StatusRunning, ""
	run.Attempt++
	if run.StartedAt.IsZero() {
		run.StartedAt = now
	}
	ar := &activeRun{run: run, ctx: runCtx, cancel: cancel, version: job.GetVersion(), done: make(chan struct{})}
	s.running[run.ID] = ar
	for _, id := range jobConnections(job) {
		if id != "" {
			s.connBusy[id] = run.ID
		}
	}
	s.wg.Add(1)
	return ar
}

func (s *Scheduler) launch(ctx context.Context, ar *activeRun, job *queravuev1.Job) {
	if err := s.cfg.Runs.UpdateRun(ctx, ar.run); err != nil {
		s.cfg.Logger.Warn("tasks: mark run running", "run", ar.run.ID, "err", err)
	}
	s.cfg.Events.publish(Change{RunChanged: RunProto(ar.run)})
	go func() {
		defer s.wg.Done()
		defer close(ar.done)
		defer func() {
			if r := recover(); r != nil {
				crashreport.Record("tasks: execute", r)
				s.cfg.Logger.Error("tasks: execute panicked", "run", ar.run.ID, "job", ar.run.JobID, "frames", panicFrames())
				s.release(ar)
				if logger, ok := s.cfg.Logs.Active(ar.run.ID); ok {
					logger.Close()
				}
				s.Kick()
			}
		}()
		s.execute(ar, job)
	}()
}
