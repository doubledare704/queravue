package tasks_test

import (
	"context"
	"errors"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/changesource"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

const gib = uint64(1 << 30)

type fakeSlot struct {
	retained atomic.Uint64
	err      atomic.Pointer[error]
	reads    atomic.Int32
}

func (s *fakeSlot) read(context.Context, string, string) (uint64, error) {
	s.reads.Add(1)
	if err := s.err.Load(); err != nil {
		return 0, *err
	}
	return s.retained.Load(), nil
}

func (s *fakeSlot) fail(err error) { s.err.Store(&err) }

type stoppedSlotHarness struct {
	*harness
	slot          *fakeSlot
	notifications syncNotifications
	job           *v1.Job
}

func newStoppedSlotHarness(t *testing.T, runner *taskstest.FakeRunner) *stoppedSlotHarness {
	t.Helper()
	if runner == nil {
		runner = &taskstest.FakeRunner{KindValue: tasks.KindSync}
	}
	s := &stoppedSlotHarness{slot: &fakeSlot{}, notifications: make(syncNotifications, 8)}
	s.harness = newHarness(t, func(cfg *tasks.ManagerConfig) {
		cfg.Runners = append(cfg.Runners, runner)
		cfg.Sink = s.notifications
		cfg.ReadSyncSlot = s.slot.read
	})
	s.job = s.intervalJob(time.Hour, continuousTestJob)
	if err := s.mgr.Runs.ClaimSyncSlot(s.ctx, s.job.GetId(), "source", "queravue_slot"); err != nil {
		t.Fatal(err)
	}
	return s
}

func (s *stoppedSlotHarness) disable() {
	s.t.Helper()
	job, err := s.mgr.Jobs.Mutate(s.job.GetId(), func(j *v1.Job) error { j.Enabled = false; return nil })
	if err != nil {
		s.t.Fatal(err)
	}
	s.job = job
}

func (s *stoppedSlotHarness) status() *v1.GetSyncStatusResponse {
	s.t.Helper()
	out, err := s.mgr.SyncStatus(s.ctx, s.job.GetId())
	if err != nil {
		s.t.Fatal(err)
	}
	return out
}

func (s *stoppedSlotHarness) remind() (tasks.Notification, bool) {
	s.t.Helper()
	s.mgr.RemindStoppedSlots(s.ctx)
	select {
	case n := <-s.notifications:
		return n, true
	default:
		return tasks.Notification{}, false
	}
}

func TestStoppedSyncStatusShowsSlotWAL(t *testing.T) {
	s := newStoppedSlotHarness(t, nil)
	s.disable()
	s.slot.retained.Store(3 * gib)
	got := s.status()
	if !got.GetHoldsSlot() || got.GetRetainedUnknown() || got.GetRetainedBytes() != 3*gib || !got.GetRetainedReadAt().AsTime().Equal(epoch) {
		t.Fatalf("status = %v", got)
	}

	s.slot.retained.Store(4 * gib)
	if got = s.status(); got.GetRetainedBytes() != 3*gib || s.slot.reads.Load() != 1 {
		t.Fatalf("cached status = %v after %d reads", got, s.slot.reads.Load())
	}

	s.clock.Advance(time.Minute)
	s.slot.fail(errors.New("source unreachable"))
	if got = s.status(); !got.GetHoldsSlot() || !got.GetRetainedUnknown() || got.GetRetainedBytes() != 0 || got.GetRetainedReadAt() != nil {
		t.Fatalf("unreadable status = %v", got)
	}

	s.clock.Advance(time.Minute)
	s.slot.fail(changesource.ErrRecopyRequired)
	if got = s.status(); got.GetHoldsSlot() || got.GetRetainedUnknown() {
		t.Fatalf("lost slot status = %v", got)
	}
}

func TestStoppedSyncWithoutSlotSkipsTheSource(t *testing.T) {
	s := newStoppedSlotHarness(t, nil)
	s.job = s.intervalJob(time.Hour, continuousTestJob, func(j *v1.Job) { j.GetSync().SourceConnectionId = "other-source" })
	s.disable()
	if got := s.status(); got.GetHoldsSlot() || got.GetRetainedUnknown() || s.slot.reads.Load() != 0 {
		t.Fatalf("status = %v after %d reads", got, s.slot.reads.Load())
	}
}

func TestStoppedSyncSlotReminderCadence(t *testing.T) {
	s := newStoppedSlotHarness(t, nil)
	s.disable()
	s.slot.retained.Store(gib)
	if _, ok := s.remind(); ok {
		t.Fatal("reminded at the limit")
	}
	s.slot.retained.Store(gib + 1)
	n, ok := s.remind()
	if !ok || n.Status != tasks.StatusNeedsAttention || n.JobID != s.job.GetId() || !strings.Contains(n.Title, "slot still holds WAL") || !strings.Contains(n.Detail, "1.0 GiB") {
		t.Fatalf("first reminder = %+v, %v", n, ok)
	}

	s.slot.retained.Store(5 * gib)
	s.clock.Advance(59 * time.Minute)
	if _, ok := s.remind(); ok {
		t.Fatal("reminded twice within an hour")
	}
	s.clock.Advance(time.Minute)
	if n, ok = s.remind(); !ok || !strings.Contains(n.Detail, "5.0 GiB") {
		t.Fatalf("growth reminder = %+v, %v", n, ok)
	}

	s.slot.retained.Store(5*gib + 1)
	s.clock.Advance(23 * time.Hour)
	if _, ok := s.remind(); ok {
		t.Fatal("reminded without growth before a day passed")
	}
	s.clock.Advance(time.Hour)
	if _, ok := s.remind(); !ok {
		t.Fatal("missing daily reminder")
	}

	s.disable()
	if _, ok := s.remind(); !ok {
		t.Fatal("an edited job starts its reminders over")
	}
}

func TestStoppedSyncSlotReminderSkipsRunningAndEnabledJobs(t *testing.T) {
	s := newStoppedSlotHarness(t, nil)
	s.slot.retained.Store(10 * gib)
	if _, ok := s.remind(); ok {
		t.Fatal("reminded about an enabled job")
	}
	s.slot.fail(errors.New("source unreachable"))
	s.disable()
	if _, ok := s.remind(); ok {
		t.Fatal("reminded about an unknown size")
	}
}

func TestStoppedSyncSlotReminderFollowsTheGuardNotice(t *testing.T) {
	runner := &taskstest.FakeRunner{KindValue: tasks.KindSync, Func: func(context.Context, tasks.Job, *tasks.RunEnv) (tasks.RunResult, error) {
		return tasks.RunResult{}, &tasks.AttentionError{Reason: "retained_wal_limit", Message: "the slot holds more WAL than the job allows"}
	}}
	s := newStoppedSlotHarness(t, runner)
	s.tick()
	s.waitStatus(s.job.GetId(), tasks.StatusNeedsAttention, 1)
	<-s.notifications
	s.harness.eventually("paused job", func() bool { j, _ := s.mgr.Jobs.Get(s.job.GetId()); return !j.GetEnabled() })
	s.slot.retained.Store(gib + 1)
	if _, ok := s.remind(); ok {
		t.Fatal("reminded right after the guard's notice")
	}
	s.slot.retained.Store(2*gib + 1)
	s.clock.Advance(time.Hour)
	if _, ok := s.remind(); !ok {
		t.Fatal("missing reminder after the slot grew by a limit")
	}
}
