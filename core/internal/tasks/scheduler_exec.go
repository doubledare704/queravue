package tasks

import (
	"context"
	"errors"
	"fmt"
	"runtime"
	"time"

	"github.com/google/uuid"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/redact"
)

const (
	pruneMinInterval = time.Minute
	pruneEveryRuns   = 25
)

type outcome struct {
	result RunResult
	err    error
}

type verdict struct {
	status  Status
	kind    ErrorKind
	message string
	reason  string
	retry   bool
}

func (s *Scheduler) execute(ar *activeRun, job *queravuev1.Job) {
	logger := s.cfg.Logs.Open(ar.run.ID)
	logger.Log(LevelInfo, fmt.Sprintf("attempt %d started", ar.run.Attempt))
	out, abandoned := s.runAttempt(ar, job, logger)
	s.finishAttempt(ar, job, logger, out, abandoned)
}

func (s *Scheduler) runAttempt(ar *activeRun, job *queravuev1.Job, logger *RunLogger) (outcome, bool) {
	runner, ok := s.cfg.Registry.Runner(KindOf(job.GetKind()))
	if !ok {
		return outcome{err: &RunError{Kind: ErrorUnsupportedKind, Message: "this Queravue cannot run " + string(KindOf(job.GetKind())) + " jobs"}}, false
	}
	done := make(chan outcome, 1)
	env := &RunEnv{RunID: ar.run.ID, Attempt: ar.run.Attempt, Log: logger, Clock: s.cfg.Clock, Outputs: runOutputs{s.cfg.Runs}}
	go func() {
		defer func() {
			if r := recover(); r != nil {
				crashreport.Record("tasks: runner", r)
				s.cfg.Logger.Error("tasks: runner panicked", "run", ar.run.ID, "kind", string(ar.run.Kind), "frames", panicFrames())
				done <- outcome{err: &RunError{Kind: ErrorInternal, Message: "the runner failed unexpectedly"}}
			}
		}()
		result, err := runner.Run(ar.ctx, RunnerJob(job), env)
		done <- outcome{result: result, err: err}
	}()
	var timeoutC <-chan time.Time
	if ar.run.Kind != KindSync {
		timeout := s.cfg.Clock.NewTimer(PolicyOf(job.GetPolicy()).Timeout)
		defer timeout.Stop()
		timeoutC = timeout.C()
	}
	select {
	case out := <-done:
		return out, false
	case <-timeoutC:
		s.mu.Lock()
		ar.timedOut = true
		s.mu.Unlock()
		ar.cancel()
	case <-ar.ctx.Done():
	}
	abandon := s.cfg.Clock.NewTimer(s.cfg.AbandonAfter)
	defer abandon.Stop()
	select {
	case out := <-done:
		return out, false
	case <-abandon.C():
		s.markAbandoned(ar, logger)
		return <-done, true
	}
}

func panicFrames() []string {
	var callers [10]uintptr
	count := runtime.Callers(4, callers[:])
	if count == 0 {
		return nil
	}
	frames := runtime.CallersFrames(callers[:count])
	var functions []string
	for {
		frame, more := frames.Next()
		functions = append(functions, fmt.Sprintf("%s:%d", frame.Function, frame.Line))
		if !more {
			return functions
		}
	}
}

func (s *Scheduler) markAbandoned(ar *activeRun, logger *RunLogger) {
	logger.Log(LevelError, fmt.Sprintf("the run did not stop %s after cancel or timeout; it is abandoned and its slot stays held", s.cfg.AbandonAfter))
	s.cfg.Logger.Error("tasks: run abandoned", "run", ar.run.ID, "job", ar.run.JobID)
	s.mu.Lock()
	ar.abandoned = true
	ar.run.Status, ar.run.FinishedAt = StatusAbandoned, s.now()
	ar.run.ErrorKind, ar.run.ErrorMessage = ErrorInternal, "the runner did not stop after cancel or timeout"
	run := ar.run
	s.mu.Unlock()
	_ = s.cfg.Runs.UpdateRun(context.Background(), run)
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	s.notify(context.Background(), run)
}

func (s *Scheduler) classify(ar *activeRun, out outcome) verdict {
	var runErr *RunError
	var attention *AttentionError
	switch {
	case ar.run.Kind == KindSync && ar.shutdown:
		return verdict{status: StatusInterrupted, reason: "the core stopped during sync"}
	case ar.run.Kind == KindSync && ar.cancelReq:
		return verdict{status: StatusCanceled, kind: ErrorCanceled, message: "the run was canceled"}
	case out.err == nil && out.result.SkipReason != "":
		return verdict{status: StatusSkipped, reason: out.result.SkipReason}
	case out.err == nil:
		return verdict{status: StatusSucceeded}
	case ar.shutdown:
		return verdict{status: StatusInterrupted, reason: "the core stopped while this run was running"}
	case ar.cancelReq:
		return verdict{status: StatusCanceled, kind: ErrorCanceled, message: "the run was canceled"}
	case ar.timedOut:
		return verdict{status: StatusTimedOut, kind: ErrorTimeout, message: "the run exceeded its timeout"}
	case errors.As(out.err, &attention):
		return verdict{status: StatusNeedsAttention, kind: ErrorConstraint, message: attention.Message, reason: attention.Reason}
	case !errors.As(out.err, &runErr):
		return verdict{status: StatusFailed, kind: ErrorInternal, message: "the runner returned an unclassified error"}
	case runErr.Kind == ErrorCanceled:
		return verdict{status: StatusCanceled, kind: ErrorCanceled, message: redact.Secrets(runErr.Message)}
	}
	return verdict{status: StatusFailed, kind: runErr.Kind, message: redact.Secrets(runErr.Message), retry: Retryable(runErr.Kind)}
}

func (s *Scheduler) finishAttempt(ar *activeRun, job *queravuev1.Job, logger *RunLogger, out outcome, abandoned bool) {
	if abandoned {
		s.release(ar)
		logger.Close()
		s.dispatch(s.baseCtx)
		return
	}
	s.mu.Lock()
	v := s.classify(ar, out)
	policy := PolicyOf(job.GetPolicy())
	now := s.now()
	if v.retry && (ar.run.Kind == KindSync || ar.run.Attempt < policy.MaxAttempts) {
		run := ar.run
		s.mu.Unlock()
		s.scheduleRetry(ar, run, v, policy, now, logger)
		return
	}
	run := ar.run
	run.Status, run.FinishedAt, run.ErrorKind, run.ErrorMessage, run.Reason = v.status, now, v.kind, v.message, v.reason
	if v.status == StatusSucceeded || out.result.Summary != (RunSummary{}) {
		run.Summary = out.result.Summary
	}
	quiescing := s.quiescing[job.GetId()]
	s.mu.Unlock()
	if run.Kind == KindSync {
		if !quiescing && run.Status != StatusInterrupted {
			if run.Status == StatusNeedsAttention {
				if err := s.cfg.Runs.saveSyncAttention(context.Background(), run.JobID, job.GetVersion()+1, run.ErrorMessage); err != nil {
					s.logContinuousFailure("tasks: save sync attention", run.JobID, err)
				}
			}
			s.pauseContinuous(job)
		}
	} else {
		run.Reason = s.recordAuthOutcome(job, run)
	}
	if v.message != "" {
		logger.Log(LevelError, fmt.Sprintf("run ended %s: %s", v.status, v.message))
	} else {
		logger.Log(LevelInfo, "run ended "+string(v.status))
	}
	logger.Close()
	if err := s.cfg.Runs.UpdateRun(context.Background(), run); err != nil {
		s.cfg.Logger.Warn("tasks: store run result", "run", run.ID, "err", err)
	}
	s.release(ar)
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	if run.Status != StatusSucceeded || !out.result.SuppressNotify {
		var title, detail string
		if run.Status == StatusSucceeded {
			title, detail = out.result.NotifyTitle, out.result.NotifyDetail
		}
		s.notifyWith(context.Background(), run, title, detail)
	}
	if s.shouldPrune(now) {
		if _, err := s.cfg.Runs.Prune(context.Background(), s.cfg.Retention, now); err != nil {
			s.cfg.Logger.Warn("tasks: prune runs", "err", err)
		}
	}
	s.dispatch(s.baseCtx)
}

func (s *Scheduler) scheduleRetry(ar *activeRun, run Run, v verdict, policy EffectivePolicy, now time.Time, logger *RunLogger) {
	delay := policy.RetryDelay(run.Attempt+1, s.cfg.Jitter())
	run.Status, run.ErrorKind, run.ErrorMessage = StatusQueued, v.kind, v.message
	run.Reason = fmt.Sprintf("attempt %d failed (%s); retrying in %s", run.Attempt, v.kind, delay.Round(time.Second))
	logger.Log(LevelWarn, run.Reason)
	_ = s.cfg.Runs.UpdateRun(context.Background(), run)

	s.mu.Lock()
	shutdown, canceled := ar.shutdown, ar.cancelReq
	delete(s.running, ar.run.ID)
	s.releaseConnectionLocked(ar.run)
	if !shutdown && !canceled {
		s.queue = append(s.queue, &queuedRun{run: run, enqueuedAt: now, notBefore: now.Add(delay)})
	}
	s.mu.Unlock()
	ar.cancel()

	if shutdown || canceled {
		logger.Close()
		if shutdown {
			run.Status, run.FinishedAt, run.Reason = StatusInterrupted, s.now(), "the core stopped while this run waited to retry"
			run.ErrorKind, run.ErrorMessage = "", ""
		} else {
			run.Status, run.FinishedAt, run.Reason = StatusCanceled, s.now(), "canceled before it started"
			run.ErrorKind, run.ErrorMessage = ErrorCanceled, "the run was canceled"
		}
		_ = s.cfg.Runs.UpdateRun(context.Background(), run)
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
		if shutdown {
			s.notify(context.Background(), run)
		}
		return
	}
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	s.Kick()
	s.dispatch(s.baseCtx)
}

func (s *Scheduler) shouldPrune(now time.Time) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.runsSincePrune++
	if !s.lastPrune.IsZero() && now.Sub(s.lastPrune) < pruneMinInterval && s.runsSincePrune < pruneEveryRuns {
		return false
	}
	s.lastPrune = now
	s.runsSincePrune = 0
	return true
}

func (s *Scheduler) release(ar *activeRun) {
	ar.cancel()
	s.mu.Lock()
	defer s.mu.Unlock()
	delete(s.running, ar.run.ID)
	s.releaseConnectionLocked(ar.run)
}

func (s *Scheduler) releaseConnectionLocked(run Run) {
	for conn, id := range s.connBusy {
		if id == run.ID {
			delete(s.connBusy, conn)
		}
	}
}

// recordAuthOutcome counts consecutive AUTH failures and pauses the job at the
// threshold; it returns the run's reason.
func (s *Scheduler) recordAuthOutcome(job *queravuev1.Job, run Run) string {
	s.tickMu.Lock()
	defer s.tickMu.Unlock()
	ctx := context.Background()
	st, _ := s.stateOf(ctx, job, s.now())
	switch {
	case run.ErrorKind == ErrorAuth:
		st.AuthFailures++
	case run.Status == StatusCanceled || run.Status == StatusInterrupted:
		return run.Reason
	default:
		st.AuthFailures = 0
	}
	paused := st.AuthFailures >= AuthPauseThreshold
	if paused {
		st.AuthFailures = 0
		_, err := s.cfg.Jobs.Mutate(job.GetId(), func(j *queravuev1.Job) error { j.Enabled = false; return nil })
		if err != nil {
			s.cfg.Logger.Warn("tasks: pause job", "job", job.GetId(), "err", err)
		}
	}
	s.persistState(ctx, job.GetId(), st, s.now(), true)
	if paused {
		return fmt.Sprintf("the job was paused after %d consecutive authentication failures", AuthPauseThreshold)
	}
	return run.Reason
}

func (s *Scheduler) notify(ctx context.Context, run Run) {
	s.notifyWith(ctx, run, "", "")
}

func (s *Scheduler) notifyWith(ctx context.Context, run Run, title, detail string) {
	if s.cfg.Sink == nil {
		return
	}
	event, ok := notificationEvent(run.Status)
	if !ok {
		return
	}
	job, found := s.cfg.Jobs.Get(run.JobID)
	if !found {
		return
	}
	n := Notification{
		DeliveryID: uuid.NewString(), Event: event, JobID: run.JobID, JobName: run.JobName, JobKind: run.Kind,
		RunID: run.ID, Status: run.Status, Attempt: run.Attempt, ErrorKind: run.ErrorKind, Summary: run.Summary,
		ErrorMessage: run.ErrorMessage, Trigger: run.Trigger, ScheduledAt: run.ScheduledAt, StartedAt: run.StartedAt, FinishedAt: run.FinishedAt,
		Title: title, Detail: detail,
	}
	if !run.StartedAt.IsZero() && !run.FinishedAt.IsZero() {
		n.Duration = run.FinishedAt.Sub(run.StartedAt)
	}
	s.cfg.Sink.Emit(ctx, job, n)
}

func notificationEvent(status Status) (Event, bool) {
	switch status {
	case StatusSucceeded:
		return EventSuccess, true
	case StatusFailed, StatusTimedOut, StatusInterrupted, StatusAbandoned, StatusNeedsAttention:
		return EventFailure, true
	case StatusMissed:
		return EventMissed, true
	}
	return "", false
}
