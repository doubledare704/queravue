package tasks_test

import (
	"context"
	"errors"
	"sync/atomic"
	"testing"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func TestDueFireRunsAndSucceeds(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Minute)
	h.tick()
	h.advanceAndTick(time.Minute)
	runs := h.waitStatus(job.GetId(), tasks.StatusSucceeded, 1)
	if runs[0].Trigger != queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_INTERVAL || runs[0].Attempt != 1 {
		t.Errorf("run = %+v", runs[0])
	}
	if got := len(h.runner.Calls()); got != 1 {
		t.Errorf("runner calls = %d, want 1", got)
	}
}

func TestNothingFiresBeforeItIsDue(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Minute)
	h.tick()
	h.advanceAndTick(59 * time.Second)
	if n := len(h.runs(job.GetId())); n != 0 {
		t.Fatalf("runs = %d, want 0", n)
	}
}

func TestReplayedWindowCreatesNoDuplicate(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Minute)
	h.tick()
	h.advanceAndTick(time.Minute)
	h.waitStatus(job.GetId(), tasks.StatusSucceeded, 1)
	h.settle()
	if err := h.mgr.Runs.SaveState(h.ctx, job.GetId(), tasks.JobState{LastEvaluated: epoch}); err != nil {
		t.Fatal(err)
	}
	h.reopen()
	h.tick()
	h.settle()
	if n := len(h.runs(job.GetId())); n != 1 {
		t.Fatalf("runs after replay = %d, want 1", n)
	}
}

func TestOverlapSkipRecordsSkippedRun(t *testing.T) {
	h := newHarness(t)
	b := newBlocker()
	h.blockWith(b, true)
	job := h.intervalJob(time.Minute)
	h.tick()
	h.advanceAndTick(time.Minute)
	b.waitStarted(t)
	h.advanceAndTick(time.Minute)
	skipped := h.waitStatus(job.GetId(), tasks.StatusSkipped, 1)
	if skipped[0].Reason == "" {
		t.Error("skipped run has no reason")
	}
	close(b.release)
	h.waitStatus(job.GetId(), tasks.StatusSucceeded, 1)
}

func TestOverlapQueueHoldsOneWaitingRun(t *testing.T) {
	h := newHarness(t)
	b := newBlocker()
	h.blockWith(b, true)
	job := h.intervalJob(time.Minute, withPolicy(&queravuev1.JobPolicy{Overlap: queravuev1.OverlapPolicy_OVERLAP_POLICY_QUEUE}))
	h.tick()
	h.advanceAndTick(time.Minute)
	b.waitStarted(t)
	h.advanceAndTick(time.Minute)
	h.advanceAndTick(time.Minute)
	h.waitStatus(job.GetId(), tasks.StatusQueued, 1)
	h.waitStatus(job.GetId(), tasks.StatusSkipped, 1)
	b.release <- struct{}{}
	b.waitStarted(t)
	b.release <- struct{}{}
	h.waitStatus(job.GetId(), tasks.StatusSucceeded, 2)
}

func TestGlobalLimitQueuesTheNextRun(t *testing.T) {
	h := newHarness(t, func(c *tasks.ManagerConfig) { c.Scheduler.MaxConcurrent = 1 })
	b := newBlocker()
	h.blockWith(b, true)
	first := h.intervalJob(time.Minute)
	second := h.intervalJob(time.Minute)
	h.tick()
	h.advanceAndTick(time.Minute)
	b.waitStarted(t)
	h.waitStatus(second.GetId(), tasks.StatusQueued, 1)
	if n := len(h.runs(first.GetId())); n != 1 {
		t.Fatalf("first runs = %d", n)
	}
	close(b.release)
	h.waitStatus(first.GetId(), tasks.StatusSucceeded, 1)
	h.waitStatus(second.GetId(), tasks.StatusSucceeded, 1)
}

func TestOneRunAtATimePerConnection(t *testing.T) {
	h := newHarness(t, func(c *tasks.ManagerConfig) { c.Scheduler.MaxConcurrent = 4 })
	b := newBlocker()
	h.blockWith(b, true)
	first := h.intervalJob(time.Minute, withConnection("shared"))
	second := h.intervalJob(time.Minute, withConnection("shared"))
	other := h.intervalJob(time.Minute, withConnection("other"))
	h.tick()
	h.advanceAndTick(time.Minute)
	b.waitStarted(t)
	b.waitStarted(t)
	h.waitStatus(other.GetId(), tasks.StatusRunning, 1)
	queued := len(h.runs(first.GetId())) + len(h.runs(second.GetId()))
	if queued != 2 || h.mgr.Scheduler.ActiveRuns() != 3 {
		t.Fatalf("runs = %d, active = %d", queued, h.mgr.Scheduler.ActiveRuns())
	}
	close(b.release)
	h.waitStatus(first.GetId(), tasks.StatusSucceeded, 1)
	h.waitStatus(second.GetId(), tasks.StatusSucceeded, 1)
}

func TestQueueWaitLimitSkipsTheRun(t *testing.T) {
	h := newHarness(t, func(c *tasks.ManagerConfig) { c.Scheduler.MaxConcurrent = 1 })
	b := newBlocker()
	h.blockWith(b, true)
	h.intervalJob(24 * time.Hour)
	waiting := h.intervalJob(24 * time.Hour)
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	b.waitStarted(t)
	h.waitStatus(waiting.GetId(), tasks.StatusQueued, 1)
	h.advanceAndTick(tasks.QueueWaitLimit + time.Second)
	skipped := h.waitStatus(waiting.GetId(), tasks.StatusSkipped, 1)
	if skipped[0].Reason == "" {
		t.Error("no reason recorded")
	}
	close(b.release)
}

func TestRetryScheduleUsesBackoffAndKeepsOneRun(t *testing.T) {
	h := newHarness(t)
	var attempts atomic.Int32
	h.runner.Func = func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) {
		if attempts.Add(1) < 3 {
			return tasks.RunResult{}, &tasks.RunError{Kind: tasks.ErrorNetwork, Message: "connection refused"}
		}
		return tasks.RunResult{}, nil
	}
	job := h.intervalJob(24*time.Hour, withPolicy(&queravuev1.JobPolicy{Retry: &queravuev1.RetryPolicy{MaxAttempts: 3}}))
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	h.waitStatus(job.GetId(), tasks.StatusQueued, 1)
	h.advanceAndTick(29 * time.Second)
	if attempts.Load() != 1 {
		t.Fatalf("retried too early: %d attempts", attempts.Load())
	}
	h.advanceAndTick(time.Second)
	h.eventually("second attempt", func() bool { return attempts.Load() == 2 })
	h.waitStatus(job.GetId(), tasks.StatusQueued, 1)
	h.advanceAndTick(59 * time.Second)
	if attempts.Load() != 2 {
		t.Fatalf("second retry too early: %d attempts", attempts.Load())
	}
	h.advanceAndTick(time.Second)
	runs := h.waitStatus(job.GetId(), tasks.StatusSucceeded, 1)
	if len(h.runs(job.GetId())) != 1 || runs[0].Attempt != 3 {
		t.Fatalf("runs = %+v", h.runs(job.GetId()))
	}
}

func TestRetriesStopAtMaxAttempts(t *testing.T) {
	h := newHarness(t)
	h.runner.Func = func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) {
		return tasks.RunResult{}, &tasks.RunError{Kind: tasks.ErrorTunnelLost, Message: "tunnel dropped"}
	}
	job := h.intervalJob(24*time.Hour, withPolicy(&queravuev1.JobPolicy{Retry: &queravuev1.RetryPolicy{MaxAttempts: 2}}))
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	h.waitStatus(job.GetId(), tasks.StatusQueued, 1)
	h.advanceAndTick(time.Minute)
	failed := h.waitStatus(job.GetId(), tasks.StatusFailed, 1)
	if failed[0].ErrorKind != tasks.ErrorTunnelLost || failed[0].Attempt != 2 {
		t.Errorf("run = %+v", failed[0])
	}
}

func TestNeverRetriedKindsFailAtOnce(t *testing.T) {
	for _, kind := range []tasks.ErrorKind{tasks.ErrorAuth, tasks.ErrorParse, tasks.ErrorMapping, tasks.ErrorConstraint, tasks.ErrorUnsupported, tasks.ErrorConfirmationRequired} {
		t.Run(string(kind), func(t *testing.T) {
			h := newHarness(t)
			h.runner.Func = func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) {
				return tasks.RunResult{}, &tasks.RunError{Kind: kind, Message: "no"}
			}
			job := h.intervalJob(24*time.Hour, withPolicy(&queravuev1.JobPolicy{Retry: &queravuev1.RetryPolicy{MaxAttempts: 5}}))
			h.tick()
			h.advanceAndTick(24 * time.Hour)
			failed := h.waitStatus(job.GetId(), tasks.StatusFailed, 1)
			if failed[0].Attempt != 1 {
				t.Errorf("attempts = %d, want 1", failed[0].Attempt)
			}
		})
	}
}

func TestJobPausesAfterThreeAuthFailures(t *testing.T) {
	h := newHarness(t)
	h.runner.Func = func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) {
		return tasks.RunResult{}, &tasks.RunError{Kind: tasks.ErrorAuth, Message: "password rejected"}
	}
	job := h.intervalJob(time.Hour)
	h.tick()
	for i := 1; i <= 3; i++ {
		h.advanceAndTick(time.Hour)
		h.waitStatus(job.GetId(), tasks.StatusFailed, i)
		h.settle()
	}
	stored, _ := h.mgr.Jobs.Get(job.GetId())
	if stored.GetEnabled() {
		t.Fatal("job still enabled after 3 AUTH failures")
	}
	h.advanceAndTick(time.Hour)
	h.settle()
	if n := len(h.runs(job.GetId())); n != 3 {
		t.Fatalf("runs = %d, want 3", n)
	}
}

func TestOtherFailureResetsTheAuthCount(t *testing.T) {
	h := newHarness(t)
	var calls atomic.Int32
	h.runner.Func = func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) {
		if calls.Add(1) == 3 {
			return tasks.RunResult{}, nil
		}
		return tasks.RunResult{}, &tasks.RunError{Kind: tasks.ErrorAuth, Message: "no"}
	}
	job := h.intervalJob(time.Hour)
	h.tick()
	for i := 1; i <= 4; i++ {
		h.advanceAndTick(time.Hour)
		h.eventually("run", func() bool { return len(h.runs(job.GetId())) == i && h.mgr.Scheduler.ActiveRuns() == 0 })
	}
	stored, _ := h.mgr.Jobs.Get(job.GetId())
	if !stored.GetEnabled() {
		t.Fatal("job paused although a success broke the streak")
	}
}

func TestTimeoutMarksTimedOut(t *testing.T) {
	h := newHarness(t)
	b := newBlocker()
	h.blockWith(b, true)
	job := h.intervalJob(24*time.Hour, withPolicy(&queravuev1.JobPolicy{TimeoutSeconds: 10}))
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	b.waitStarted(t)
	h.eventually("timed out", func() bool {
		h.clock.Advance(10 * time.Second)
		return len(h.runs(job.GetId())) == 1 && h.runs(job.GetId())[0].Status == tasks.StatusTimedOut
	})
	runs := h.waitStatus(job.GetId(), tasks.StatusTimedOut, 1)
	if runs[0].ErrorKind != tasks.ErrorTimeout {
		t.Errorf("error kind = %q", runs[0].ErrorKind)
	}
}

func TestCancelRunningRun(t *testing.T) {
	h := newHarness(t)
	b := newBlocker()
	h.blockWith(b, true)
	job := h.intervalJob(24 * time.Hour)
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	b.waitStarted(t)
	running := h.waitStatus(job.GetId(), tasks.StatusRunning, 1)
	if err := h.mgr.Scheduler.CancelRun(h.ctx, running[0].ID); err != nil {
		t.Fatal(err)
	}
	h.waitStatus(job.GetId(), tasks.StatusCanceled, 1)
}

func TestCanceledRunKeepsThePartialSummary(t *testing.T) {
	h := newHarness(t)
	started := make(chan struct{}, 1)
	h.runner.Func = func(ctx context.Context, _ tasks.Job, _ *tasks.RunEnv) (tasks.RunResult, error) {
		started <- struct{}{}
		<-ctx.Done()
		return tasks.RunResult{Summary: tasks.RunSummary{Rows: 42, Bytes: 7}}, ctx.Err()
	}
	job := h.intervalJob(24 * time.Hour)
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	<-started
	running := h.waitStatus(job.GetId(), tasks.StatusRunning, 1)
	if err := h.mgr.Scheduler.CancelRun(h.ctx, running[0].ID); err != nil {
		t.Fatal(err)
	}
	canceled := h.waitStatus(job.GetId(), tasks.StatusCanceled, 1)
	if got := canceled[0].Summary; got.Rows != 42 || got.Bytes != 7 {
		t.Fatalf("summary = %+v, want rows 42 bytes 7", got)
	}
}

func TestCancelWaitingRun(t *testing.T) {
	h := newHarness(t, func(c *tasks.ManagerConfig) { c.Scheduler.MaxConcurrent = 1 })
	b := newBlocker()
	h.blockWith(b, true)
	h.intervalJob(24 * time.Hour)
	waiting := h.intervalJob(24 * time.Hour)
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	b.waitStarted(t)
	queued := h.waitStatus(waiting.GetId(), tasks.StatusQueued, 1)
	if err := h.mgr.Scheduler.CancelRun(h.ctx, queued[0].ID); err != nil {
		t.Fatal(err)
	}
	h.waitStatus(waiting.GetId(), tasks.StatusCanceled, 1)
	close(b.release)
}

func TestCancelUnknownRun(t *testing.T) {
	h := newHarness(t)
	if err := h.mgr.Scheduler.CancelRun(h.ctx, "nope"); !errors.Is(err, tasks.ErrRunNotFound) {
		t.Fatalf("err = %v, want ErrRunNotFound", err)
	}
}

func TestRunnerThatIgnoresCancelIsAbandonedAndKeepsItsSlot(t *testing.T) {
	h := newHarness(t, func(c *tasks.ManagerConfig) { c.Scheduler.MaxConcurrent = 1 })
	b := newBlocker()
	h.blockWith(b, false)
	stuck := h.intervalJob(24 * time.Hour)
	next := h.intervalJob(24 * time.Hour)
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	b.waitStarted(t)
	running := h.waitStatus(stuck.GetId(), tasks.StatusRunning, 1)
	if err := h.mgr.Scheduler.CancelRun(h.ctx, running[0].ID); err != nil {
		t.Fatal(err)
	}
	h.eventually("abandoned", func() bool {
		h.clock.Advance(tasks.AbandonAfter)
		return len(h.runs(stuck.GetId())) == 1 && h.runs(stuck.GetId())[0].Status == tasks.StatusAbandoned
	})
	h.waitStatus(next.GetId(), tasks.StatusQueued, 1)
	b.release <- struct{}{}
	b.waitStarted(t)
	h.waitStatus(stuck.GetId(), tasks.StatusAbandoned, 1)
	close(b.release)
	h.waitStatus(next.GetId(), tasks.StatusSucceeded, 1)
}

func TestPanickingRunnerFailsTheRun(t *testing.T) {
	h := newHarness(t)
	h.runner.Func = func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) { panic("boom") }
	job := h.intervalJob(time.Hour)
	h.tick()
	h.advanceAndTick(time.Hour)
	failed := h.waitStatus(job.GetId(), tasks.StatusFailed, 1)
	if failed[0].ErrorKind != tasks.ErrorInternal {
		t.Errorf("error kind = %q", failed[0].ErrorKind)
	}
}

func TestUnknownKindFailsWithUnsupportedKind(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Hour, func(j *queravuev1.Job) { j.Kind = queravuev1.JobKind_JOB_KIND_COMPARE })
	h.tick()
	h.advanceAndTick(time.Hour)
	failed := h.waitStatus(job.GetId(), tasks.StatusFailed, 1)
	if failed[0].ErrorKind != tasks.ErrorUnsupportedKind || failed[0].Attempt != 1 {
		t.Errorf("run = %+v", failed[0])
	}
}

func TestStartMarksLeftoverRunsInterrupted(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Hour)
	for i, status := range []tasks.Status{tasks.StatusRunning, tasks.StatusQueued} {
		_, err := h.mgr.Runs.InsertRun(h.ctx, tasks.Run{
			ID: string(status), JobID: job.GetId(), JobName: "j", Kind: tasks.KindScript, Status: status,
			ScheduledAt: epoch, StartedAt: epoch.Add(time.Duration(i) * time.Second), FireKey: "k" + string(status),
		})
		if err != nil {
			t.Fatal(err)
		}
	}
	h.reopen()
	if err := h.mgr.Scheduler.Recover(h.ctx); err != nil {
		t.Fatal(err)
	}
	h.waitStatus(job.GetId(), tasks.StatusInterrupted, 2)
	if got := h.mgr.Scheduler.ActiveRuns(); got != 0 {
		t.Errorf("active = %d", got)
	}
}

func TestOnceTriggerFiresOnceAndDisablesItself(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Hour, func(j *queravuev1.Job) {
		j.Triggers = []*queravuev1.Trigger{{Id: "once", Enabled: true, Schedule: &queravuev1.Trigger_Once{Once: &queravuev1.OnceSchedule{At: tsAt(epoch.Add(20 * time.Second))}}}}
	})
	h.tick()
	h.advanceAndTick(20 * time.Second)
	h.waitStatus(job.GetId(), tasks.StatusSucceeded, 1)
	stored, _ := h.mgr.Jobs.Get(job.GetId())
	if stored.GetTriggers()[0].GetEnabled() {
		t.Fatal("once trigger stayed enabled")
	}
	h.advanceAndTick(time.Hour)
	h.settle()
	if n := len(h.runs(job.GetId())); n != 1 {
		t.Fatalf("runs = %d, want 1", n)
	}
}

func TestRunNowQueuesAManualRun(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(24 * time.Hour)
	id, err := h.mgr.Scheduler.RunNow(h.ctx, job.GetId())
	if err != nil {
		t.Fatal(err)
	}
	runs := h.waitStatus(job.GetId(), tasks.StatusSucceeded, 1)
	if runs[0].ID != id || runs[0].Trigger != queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_MANUAL {
		t.Errorf("run = %+v", runs[0])
	}
}

func TestRunNowRefusesWhileTheJobIsRunning(t *testing.T) {
	h := newHarness(t)
	b := newBlocker()
	h.blockWith(b, true)
	job := h.intervalJob(24 * time.Hour)
	if _, err := h.mgr.Scheduler.RunNow(h.ctx, job.GetId()); err != nil {
		t.Fatal(err)
	}
	b.waitStarted(t)
	if _, err := h.mgr.Scheduler.RunNow(h.ctx, job.GetId()); !errors.Is(err, tasks.ErrJobBusy) {
		t.Fatalf("err = %v, want ErrJobBusy", err)
	}
	close(b.release)
}

func TestSleepFollowsTheCatchUpPolicy(t *testing.T) {
	cases := []struct {
		name    string
		policy  *queravuev1.JobPolicy
		jump    time.Duration
		every   time.Duration
		missed  int
		catchUp int
	}{
		{"run once within the window", nil, 3*time.Hour + 30*time.Minute, time.Hour, 2, 1},
		{"skip policy records only missed", &queravuev1.JobPolicy{CatchUp: queravuev1.CatchUpPolicy_CATCH_UP_POLICY_SKIP}, 3*time.Hour + 30*time.Minute, time.Hour, 3, 0},
		{"outside the window", nil, 40 * time.Hour, 24 * time.Hour, 1, 0},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			h := newHarness(t)
			job := h.intervalJob(tc.every, withPolicy(tc.policy))
			h.tick()
			h.clock.Set(epoch.Add(tc.jump))
			h.tick()
			h.settle()
			var missed, caught int
			for _, r := range h.runs(job.GetId()) {
				switch {
				case r.Status == tasks.StatusMissed:
					missed++
				case r.Trigger == queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_CATCH_UP:
					caught++
				}
			}
			if missed != tc.missed || caught != tc.catchUp {
				t.Errorf("missed = %d, catch-up = %d; want %d and %d", missed, caught, tc.missed, tc.catchUp)
			}
			if tc.catchUp == 1 {
				h.waitStatus(job.GetId(), tasks.StatusSucceeded, 1)
			}
		})
	}
}

func TestRestartAppliesTheCatchUpPolicy(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Hour)
	h.tick()
	if err := h.mgr.Runs.SaveState(h.ctx, job.GetId(), tasks.JobState{LastEvaluated: epoch}); err != nil {
		t.Fatal(err)
	}
	h.reopen()
	h.clock.Set(epoch.Add(2*time.Hour + 10*time.Minute))
	h.tick()
	h.settle()
	runs := h.runs(job.GetId())
	if len(runs) != 2 {
		t.Fatalf("runs = %+v", runs)
	}
}

func TestDisabledJobDoesNotBackfillWhenEnabled(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Hour, func(j *queravuev1.Job) { j.Enabled = false })
	h.tick()
	for range 5 {
		h.advanceAndTick(time.Hour)
	}
	if _, err := h.mgr.Jobs.Mutate(job.GetId(), func(j *queravuev1.Job) error { j.Enabled = true; return nil }); err != nil {
		t.Fatal(err)
	}
	h.advanceAndTick(time.Minute)
	h.settle()
	if n := len(h.runs(job.GetId())); n != 0 {
		t.Fatalf("runs = %d, want 0", n)
	}
}

func TestNextFireReportsTheEarliestEnabledJob(t *testing.T) {
	h := newHarness(t)
	h.intervalJob(2 * time.Hour)
	h.intervalJob(time.Hour)
	next, ok := h.mgr.Scheduler.NextFire()
	if !ok || !next.Equal(epoch.Add(time.Hour)) {
		t.Fatalf("next = %v, %v", next, ok)
	}
}

func TestSchedulerLoopRunsDueJobs(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Minute)
	if err := h.mgr.Start(h.ctx); err != nil {
		t.Fatal(err)
	}
	h.eventually("loop timer", func() bool { return h.clock.PendingTimers() > 0 })
	h.clock.Advance(time.Minute)
	h.waitStatus(job.GetId(), tasks.StatusSucceeded, 1)
}

func TestStopCancelsActiveRunsAsInterrupted(t *testing.T) {
	h := newHarness(t)
	b := newBlocker()
	h.blockWith(b, true)
	job := h.intervalJob(24 * time.Hour)
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	b.waitStarted(t)
	h.mgr.Scheduler.Stop(false, 0)
	h.waitStatus(job.GetId(), tasks.StatusInterrupted, 1)
}

func TestManyJobsRunConcurrentlyWithoutRaces(t *testing.T) {
	h := newHarness(t, func(c *tasks.ManagerConfig) { c.Scheduler.MaxConcurrent = 8 })
	var ids []string
	for range 12 {
		ids = append(ids, h.intervalJob(time.Minute).GetId())
	}
	h.tick()
	for range 3 {
		h.advanceAndTick(time.Minute)
		h.settle()
	}
	for _, id := range ids {
		if n := len(h.runs(id)); n != 3 {
			t.Fatalf("job %s runs = %d, want 3", id, n)
		}
	}
}

func tsAt(t time.Time) *timestampT { return timestampOf(t) }

func TestCatchUpFindsTheLatestFireAfterALongSleep(t *testing.T) {
	h := newHarness(t)
	job := h.intervalJob(time.Minute)
	h.tick()
	h.clock.Set(epoch.Add(30 * time.Hour))
	h.tick()
	h.settle()
	runs := h.runs(job.GetId())
	var caught *tasks.Run
	for i, r := range runs {
		if r.Trigger == queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_CATCH_UP {
			caught = &runs[i]
		}
	}
	if caught == nil || !caught.ScheduledAt.Equal(epoch.Add(30*time.Hour)) {
		t.Fatalf("catch-up run = %+v", caught)
	}
}

func TestQueuedFireWaitsBehindAnEarlierRetry(t *testing.T) {
	h := newHarness(t)
	var attempts atomic.Int32
	h.runner.Func = func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) {
		if attempts.Add(1) == 1 {
			return tasks.RunResult{}, &tasks.RunError{Kind: tasks.ErrorNetwork, Message: "down"}
		}
		return tasks.RunResult{}, nil
	}
	job := h.intervalJob(time.Minute, withPolicy(&queravuev1.JobPolicy{
		Overlap: queravuev1.OverlapPolicy_OVERLAP_POLICY_QUEUE, Retry: &queravuev1.RetryPolicy{MaxAttempts: 2, InitialBackoffSeconds: 600}}))
	h.tick()
	h.advanceAndTick(time.Minute)
	h.waitStatus(job.GetId(), tasks.StatusQueued, 1)
	h.advanceAndTick(time.Minute)
	h.waitStatus(job.GetId(), tasks.StatusQueued, 2)
	time.Sleep(100 * time.Millisecond)
	if attempts.Load() != 1 {
		t.Fatalf("a newer run started ahead of the retrying one: %d attempts", attempts.Load())
	}
}

func TestStopInterruptsRunsWaitingToRetry(t *testing.T) {
	h := newHarness(t)
	h.runner.Func = func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) {
		return tasks.RunResult{}, &tasks.RunError{Kind: tasks.ErrorNetwork, Message: "down"}
	}
	job := h.intervalJob(24*time.Hour, withPolicy(&queravuev1.JobPolicy{Retry: &queravuev1.RetryPolicy{MaxAttempts: 3}}))
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	h.waitStatus(job.GetId(), tasks.StatusQueued, 1)
	h.mgr.Scheduler.Stop(false, 0)
	h.waitStatus(job.GetId(), tasks.StatusInterrupted, 1)
	if _, ok := h.mgr.Logs.Active(h.runs(job.GetId())[0].ID); ok {
		t.Error("the retry waiter's log pipeline stayed open")
	}
}

func TestVeryLongIntervalStillFires(t *testing.T) {
	h := newHarness(t)
	year := 365 * 24 * time.Hour
	job := h.intervalJob(year)
	h.tick()
	h.advanceAndTick(year)
	h.waitStatus(job.GetId(), tasks.StatusSucceeded, 1)
}

func TestRunnerSkipReasonRecordsASkippedRunWithItsSummary(t *testing.T) {
	h := newHarness(t)
	h.runner.Func = func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) {
		return tasks.RunResult{SkipReason: "the input file was not found", Summary: tasks.RunSummary{RowsSkipped: 3}}, nil
	}
	job := h.intervalJob(24 * time.Hour)
	h.tick()
	h.advanceAndTick(24 * time.Hour)
	skipped := h.waitStatus(job.GetId(), tasks.StatusSkipped, 1)
	if skipped[0].Reason != "the input file was not found" || skipped[0].Summary.RowsSkipped != 3 {
		t.Fatalf("run = %+v", skipped[0])
	}
}
