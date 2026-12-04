package api

import (
	"context"
	"sync/atomic"
	"testing"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestLiveAgentStatus(t *testing.T) {
	svc := NewLiveAgentService(LiveAgentConfig{RunMode: queravuev1.RunMode_RUN_MODE_AGENT, StartedAt: time.Unix(100, 0), Stop: func() {}})
	svc.SetInstanceID("abc")
	got, err := svc.GetAgentStatus(context.Background(), &queravuev1.GetAgentStatusRequest{})
	if err != nil {
		t.Fatal(err)
	}
	if got.RunMode != queravuev1.RunMode_RUN_MODE_AGENT || got.InstanceId != "abc" || got.ActiveRuns != 0 || got.NextFireAt != nil || got.Pid == 0 {
		t.Errorf("status = %+v", got)
	}
}

func TestStopAgentDrain(t *testing.T) {
	tests := []struct {
		name        string
		drain       bool
		runsEndIn   time.Duration
		waitSeconds uint32
		wantStopAt  func(elapsed time.Duration) bool
	}{
		{"no drain stops at once", false, time.Hour, 5, func(e time.Duration) bool { return e < 200*time.Millisecond }},
		{"drain waits for runs", true, 300 * time.Millisecond, 5, func(e time.Duration) bool { return e >= 300*time.Millisecond && e < 3*time.Second }},
		{"drain gives up after wait", true, time.Hour, 1, func(e time.Duration) bool { return e >= time.Second && e < 3*time.Second }},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			start := time.Now()
			var active atomic.Uint32
			active.Store(1)
			time.AfterFunc(tt.runsEndIn, func() { active.Store(0) })
			stopped := make(chan time.Duration, 1)
			svc := NewLiveAgentService(LiveAgentConfig{
				ActiveRuns: active.Load, DrainPoll: 10 * time.Millisecond,
				Stop: func() { stopped <- time.Since(start) },
			})
			resp, err := svc.StopAgent(context.Background(), &queravuev1.StopAgentRequest{Drain: tt.drain, WaitSeconds: tt.waitSeconds})
			if err != nil {
				t.Fatal(err)
			}
			if resp.ActiveRuns != 1 {
				t.Errorf("active runs = %d, want 1", resp.ActiveRuns)
			}
			select {
			case elapsed := <-stopped:
				if !tt.wantStopAt(elapsed) {
					t.Errorf("stopped after %v", elapsed)
				}
			case <-time.After(5 * time.Second):
				t.Fatal("never stopped")
			}
		})
	}
}

func TestLiveAgentStatusReportsTheScheduler(t *testing.T) {
	next := time.Unix(5000, 0)
	svc := NewLiveAgentService(LiveAgentConfig{
		RunMode: queravuev1.RunMode_RUN_MODE_AGENT, Stop: func() {}, ActiveRuns: func() uint32 { return 2 },
		NextFire: func() (time.Time, bool) { return next, true },
	})
	got, err := svc.GetAgentStatus(context.Background(), &queravuev1.GetAgentStatusRequest{})
	if err != nil {
		t.Fatal(err)
	}
	if !got.SchedulerRunning || got.ActiveRuns != 2 || !got.NextFireAt.AsTime().Equal(next) {
		t.Errorf("status = %+v", got)
	}
}

func TestStopAgentOnceNilStopAndPanicRecovery(t *testing.T) {
	var calls atomic.Int32
	stopped := make(chan struct{}, 2)
	svc := NewLiveAgentService(LiveAgentConfig{
		Stop: func() {
			calls.Add(1)
			stopped <- struct{}{}
		},
	})
	for range 3 {
		if _, err := svc.StopAgent(context.Background(), &queravuev1.StopAgentRequest{}); err != nil {
			t.Fatal(err)
		}
	}
	select {
	case <-stopped:
	case <-time.After(time.Second):
		t.Fatal("Stop was not called")
	}
	time.Sleep(30 * time.Millisecond)
	if calls.Load() != 1 {
		t.Errorf("Stop called %d times, want 1", calls.Load())
	}

	nilSvc := NewLiveAgentService(LiveAgentConfig{})
	if _, err := nilSvc.StopAgent(context.Background(), &queravuev1.StopAgentRequest{}); err != nil {
		t.Fatal(err)
	}
	panicSvc := NewLiveAgentService(LiveAgentConfig{Stop: func() { panic("stop boom") }})
	panicSvc.stopAfter(false, 0)
}
