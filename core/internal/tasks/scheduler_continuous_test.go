package tasks_test

import (
	"bytes"
	"context"
	"fmt"
	"log/slog"
	"strings"
	"testing"
	"time"

	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

type syncNotifications chan tasks.Notification

func (n syncNotifications) Emit(_ context.Context, _ *v1.Job, outcome tasks.Notification) {
	n <- outcome
}

func continuousTestJob(j *v1.Job) {
	j.Kind = v1.JobKind_JOB_KIND_SYNC
	j.ConnectionId = ""
	j.Spec = &v1.Job_Sync{Sync: &v1.SyncSpec{SourceConnectionId: "source", TargetConnectionId: "target"}}
	j.Triggers = nil
}

func TestContinuousRunsLeaveCapacityForScheduledJobs(t *testing.T) {
	r := &taskstest.FakeRunner{KindValue: tasks.KindSync, Func: func(ctx context.Context, _ tasks.Job, _ *tasks.RunEnv) (tasks.RunResult, error) {
		<-ctx.Done()
		return tasks.RunResult{}, ctx.Err()
	}}
	h := newHarness(t, func(cfg *tasks.ManagerConfig) { cfg.Runners = append(cfg.Runners, r) })
	for i := range tasks.DefaultConcurrency {
		job := h.intervalJob(time.Hour, func(j *v1.Job) {
			continuousTestJob(j)
			j.GetSync().SourceConnectionId = fmt.Sprintf("source-%d", i)
			j.GetSync().TargetConnectionId = fmt.Sprintf("target-%d", i)
		})
		h.tick()
		h.waitStatus(job.GetId(), tasks.StatusRunning, 1)
	}
	script := h.intervalJob(time.Minute, withConnection("unrelated"))
	h.tick()
	h.advanceAndTick(time.Minute)
	h.waitStatus(script.GetId(), tasks.StatusSucceeded, 1)
}

func TestContinuousJobHoldsBothConnectionsUntilQuiesced(t *testing.T) {
	started := make(chan *v1.SyncSpec, 1)
	r := &taskstest.FakeRunner{KindValue: tasks.KindSync, Func: func(ctx context.Context, j tasks.Job, _ *tasks.RunEnv) (tasks.RunResult, error) {
		started <- j.Spec.(*v1.SyncSpec)
		<-ctx.Done()
		return tasks.RunResult{}, ctx.Err()
	}}
	h := newHarness(t, func(cfg *tasks.ManagerConfig) { cfg.Runners = append(cfg.Runners, r); cfg.Scheduler.MaxConcurrent = 4 })
	job := h.intervalJob(time.Hour, continuousTestJob)
	h.tick()
	if spec := <-started; spec.GetSourceConnectionId() != "source" || spec.GetTargetConnectionId() != "target" {
		t.Fatal("lost sync spec")
	}
	for _, connection := range []string{"source", "target", "other"} {
		script := h.intervalJob(24*time.Hour, withConnection(connection))
		_, err := h.mgr.Scheduler.RunNow(h.ctx, script.GetId())
		if err != nil {
			t.Fatal(err)
		}
		if connection == "other" {
			h.waitStatus(script.GetId(), tasks.StatusSucceeded, 1)
		} else {
			h.waitStatus(script.GetId(), tasks.StatusQueued, 1)
		}
	}
	h.clock.Advance(2 * tasks.DefaultTimeout)
	h.waitStatus(job.GetId(), tasks.StatusRunning, 1)
	if calls := h.runner.Calls(); len(calls) != 1 {
		t.Fatalf("expected one unrelated script, got %d", len(calls))
	}
	ctx, cancel := context.WithTimeout(h.ctx, 5*time.Second)
	defer cancel()
	release, err := h.mgr.Scheduler.QuiesceJob(ctx, job.GetId())
	if err != nil {
		t.Fatal(err)
	}
	defer release()
	h.tick()
	h.settle()
	if len(r.Calls()) != 1 || len(h.runner.Calls()) != 3 {
		t.Fatal("quiescence did not release both claims")
	}
}

func TestContinuousRetriesBeyondPolicyThenPersistsAttentionAcrossRestart(t *testing.T) {
	const canary = "row-canary-944; password=credential-canary"
	const reason = "checkpoint is unavailable; re-copy the collection"
	notifications := make(syncNotifications, 8)
	r := &taskstest.FakeRunner{KindValue: tasks.KindSync, Func: func(_ context.Context, _ tasks.Job, env *tasks.RunEnv) (tasks.RunResult, error) {
		if env.Attempt <= 2 {
			return tasks.RunResult{}, &tasks.RunError{Kind: tasks.ErrorNetwork, Message: "source unreachable"}
		}
		return tasks.RunResult{}, fmt.Errorf("%s: %w", canary, &tasks.AttentionError{Message: reason})
	}}
	var logs bytes.Buffer
	opts := func(cfg *tasks.ManagerConfig) {
		cfg.Runners = append(cfg.Runners, r)
		cfg.Sink = notifications
		cfg.Logger = slog.New(slog.NewTextHandler(&logs, nil))
	}
	h := newHarness(t, opts)
	job := h.intervalJob(time.Hour, continuousTestJob)
	h.tick()
	for _, delay := range []time.Duration{tasks.DefaultBackoff, 2 * tasks.DefaultBackoff} {
		h.waitStatus(job.GetId(), tasks.StatusQueued, 1)
		syncStatus, err := h.mgr.SyncStatus(h.ctx, job.GetId())
		if err != nil || syncStatus.GetPhase() != v1.SyncPhase_SYNC_PHASE_PREFLIGHT || !strings.Contains(syncStatus.GetError().GetMessage(), "retrying") {
			t.Fatalf("retry status = %v, %v", syncStatus, err)
		}
		h.advanceAndTick(delay - time.Second)
		h.waitStatus(job.GetId(), tasks.StatusQueued, 1)
		h.advanceAndTick(time.Second)
	}
	run := h.waitStatus(job.GetId(), tasks.StatusNeedsAttention, 1)[0]
	select {
	case n := <-notifications:
		if n.Event != tasks.EventFailure || n.Status != tasks.StatusNeedsAttention || n.ErrorMessage != reason {
			t.Fatalf("unexpected notification %+v", n)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("missing attention notification")
	}
	if run.Attempt != 3 || run.ErrorMessage != reason {
		t.Fatalf("unexpected terminal result %+v", run)
	}
	var runLogs strings.Builder
	if err := h.mgr.Logs.Stream(h.ctx, run.ID, 0, func(item tasks.LogItem) error { fmt.Fprint(&runLogs, item); return nil }); err != nil {
		t.Fatal(err)
	}
	h.reopen(opts)
	h.tick()
	if _, err := h.mgr.Runs.Prune(h.ctx, tasks.Retention{MaxAge: time.Second}, h.clock.Now().Add(time.Hour)); err != nil {
		t.Fatal(err)
	}
	syncStatus, err := h.mgr.SyncStatus(h.ctx, job.GetId())
	if err != nil || syncStatus.GetPhase() != v1.SyncPhase_SYNC_PHASE_NEEDS_ATTENTION || syncStatus.GetError().GetMessage() != reason {
		t.Fatalf("pruned attention status = %v, %v", syncStatus, err)
	}
	if len(r.Calls()) != 3 || strings.Contains(runLogs.String()+logs.String(), "canary") {
		t.Fatal("job restarted or leaked canary")
	}
	if saved, _ := h.mgr.Jobs.Get(job.GetId()); saved.GetEnabled() {
		t.Fatal("attention job must stay paused")
	}
}

func TestEnabledSyncRestartsWhenSchedulerRecovers(t *testing.T) {
	r := &taskstest.FakeRunner{KindValue: tasks.KindSync, Func: func(ctx context.Context, _ tasks.Job, _ *tasks.RunEnv) (tasks.RunResult, error) {
		<-ctx.Done()
		return tasks.RunResult{}, nil
	}}
	opts := func(cfg *tasks.ManagerConfig) { cfg.Runners = append(cfg.Runners, r) }
	h := newHarness(t, opts)
	job := h.intervalJob(time.Hour, continuousTestJob)
	h.tick()
	h.eventually("initial sync", func() bool { return len(r.Calls()) == 1 })
	h.reopen(opts)
	h.waitStatus(job.GetId(), tasks.StatusInterrupted, 1)
	if err := h.mgr.Start(h.ctx); err != nil {
		t.Fatal(err)
	}
	h.eventually("automatic resumption", func() bool { return len(r.Calls()) == 2 })
	_, err := h.mgr.Jobs.Mutate(job.GetId(), func(j *v1.Job) error { j.Enabled = false; return nil })
	if err != nil {
		t.Fatal(err)
	}
	h.mgr.Scheduler.Kick()
	h.waitStatus(job.GetId(), tasks.StatusCanceled, 1)
	h.settle()
}
