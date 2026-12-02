package tasks_test

import (
	"context"
	"fmt"
	"io"
	"log/slog"
	"sync/atomic"
	"testing"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

var epoch = time.Date(2026, 3, 10, 10, 0, 0, 0, time.UTC)

type harness struct {
	t       *testing.T
	ctx     context.Context
	clock   *taskstest.FakeClock
	mgr     *tasks.Manager
	runner  *taskstest.FakeRunner
	configs string
	state   string
	jobSeq  atomic.Int32
}

type harnessOption func(*tasks.ManagerConfig)

func quietLogger() *slog.Logger { return slog.New(slog.NewTextHandler(io.Discard, nil)) }

func newHarness(t *testing.T, opts ...harnessOption) *harness {
	t.Helper()
	h := &harness{t: t, ctx: context.Background(), clock: taskstest.NewFakeClock(epoch), configs: t.TempDir(), state: t.TempDir()}
	h.runner = &taskstest.FakeRunner{KindValue: tasks.KindScript}
	h.open(opts...)
	return h
}

func (h *harness) open(opts ...harnessOption) {
	h.t.Helper()
	cfg := tasks.ManagerConfig{
		ConfigDir: h.configs, StateDir: h.state, Clock: h.clock, Runners: []tasks.Runner{h.runner}, Logger: quietLogger(),
		Scheduler: tasks.SchedulerConfig{Jitter: func() float64 { return 0.5 }},
	}
	for _, opt := range opts {
		opt(&cfg)
	}
	mgr, err := tasks.NewManager(cfg)
	if err != nil {
		h.t.Fatal(err)
	}
	h.mgr = mgr
	h.t.Cleanup(func() { mgr.Shutdown(false, 0) })
}

func (h *harness) reopen(opts ...harnessOption) {
	h.t.Helper()
	h.mgr.Shutdown(false, 0)
	h.open(opts...)
}

type jobOption func(*queravuev1.Job)

func (h *harness) intervalJob(every time.Duration, opts ...jobOption) *queravuev1.Job {
	h.t.Helper()
	n := h.jobSeq.Add(1)
	job := &queravuev1.Job{
		Name: fmt.Sprintf("job-%d", n), Enabled: true, ConnectionId: fmt.Sprintf("conn-%d", n),
		Kind: queravuev1.JobKind_JOB_KIND_SCRIPT,
		Spec: &queravuev1.Job_Script{Script: &queravuev1.ScriptSpec{Source: &queravuev1.ScriptSpec_InlineText{InlineText: "x"}}},
		Triggers: []*queravuev1.Trigger{{Id: "t1", Enabled: true, Schedule: &queravuev1.Trigger_Interval{Interval: &queravuev1.IntervalSchedule{
			EverySeconds: uint32(every.Seconds()), Anchor: timestamppb.New(epoch)}}}},
	}
	for _, opt := range opts {
		opt(job)
	}
	created, err := h.mgr.Jobs.Create(job, fmt.Sprintf("job%d", n))
	if err != nil {
		h.t.Fatal(err)
	}
	return created
}

func withPolicy(p *queravuev1.JobPolicy) jobOption { return func(j *queravuev1.Job) { j.Policy = p } }
func withConnection(id string) jobOption           { return func(j *queravuev1.Job) { j.ConnectionId = id } }

func (h *harness) tick() { h.mgr.Scheduler.Tick(h.ctx) }

func (h *harness) advanceAndTick(d time.Duration) {
	h.clock.Advance(d)
	h.tick()
}

func (h *harness) runs(jobID string) []tasks.Run {
	h.t.Helper()
	runs, _, err := h.mgr.Runs.ListRuns(h.ctx, tasks.RunFilter{JobID: jobID, Limit: 500})
	if err != nil {
		h.t.Fatal(err)
	}
	return runs
}

func (h *harness) eventually(what string, cond func() bool) {
	h.t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for !cond() {
		if time.Now().After(deadline) {
			h.t.Fatalf("timed out waiting for %s", what)
		}
		time.Sleep(time.Millisecond)
	}
}

func (h *harness) waitStatus(jobID string, status tasks.Status, count int) []tasks.Run {
	h.t.Helper()
	var matched []tasks.Run
	h.eventually(string(status), func() bool {
		matched = matched[:0]
		for _, r := range h.runs(jobID) {
			if r.Status == status {
				matched = append(matched, r)
			}
		}
		return len(matched) == count
	})
	return matched
}

func (h *harness) settle() {
	h.t.Helper()
	h.eventually("no active runs", func() bool { return h.mgr.Scheduler.ActiveRuns() == 0 })
}

type blocker struct {
	started chan string
	release chan struct{}
}

func newBlocker() *blocker {
	return &blocker{started: make(chan string, 64), release: make(chan struct{})}
}

func (h *harness) blockWith(b *blocker, honorContext bool) {
	h.runner.Func = func(ctx context.Context, job tasks.Job, _ *tasks.RunEnv) (tasks.RunResult, error) {
		b.started <- job.ID
		if honorContext {
			select {
			case <-b.release:
			case <-ctx.Done():
				return tasks.RunResult{}, ctx.Err()
			}
			return tasks.RunResult{}, nil
		}
		<-b.release
		return tasks.RunResult{}, nil
	}
}

func (b *blocker) waitStarted(t *testing.T) string {
	t.Helper()
	select {
	case id := <-b.started:
		return id
	case <-time.After(5 * time.Second):
		t.Fatal("runner did not start")
		return ""
	}
}

type timestampT = timestamppb.Timestamp

func timestampOf(t time.Time) *timestamppb.Timestamp { return timestamppb.New(t) }
