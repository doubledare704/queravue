// Package taskstest holds fakes for tests of the scheduler and its users.
package taskstest

import (
	"context"
	"sort"
	"sync"
	"time"

	"github.com/doubledare704/queravue/core/internal/tasks"
)

// FakeClock is a manually advanced Clock.
type FakeClock struct {
	mu     sync.Mutex
	now    time.Time
	timers []*fakeTimer
}

// NewFakeClock starts a clock at now.
func NewFakeClock(now time.Time) *FakeClock { return &FakeClock{now: now} }

// Now returns the fake wall-clock time.
func (c *FakeClock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.now
}

// NewTimer registers a timer that fires when the clock reaches now+d.
func (c *FakeClock) NewTimer(d time.Duration) tasks.Timer {
	c.mu.Lock()
	defer c.mu.Unlock()
	t := &fakeTimer{at: c.now.Add(d), ch: make(chan time.Time, 1), clock: c}
	if d <= 0 {
		t.fire(c.now)
		return t
	}
	c.timers = append(c.timers, t)
	return t
}

// Advance moves time forward, firing due timers in order.
func (c *FakeClock) Advance(d time.Duration) { c.Set(c.Now().Add(d)) }

// Set jumps to t (a sleep or a clock change) and fires every due timer.
func (c *FakeClock) Set(t time.Time) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.now = t
	sort.SliceStable(c.timers, func(i, j int) bool { return c.timers[i].at.Before(c.timers[j].at) })
	var pending []*fakeTimer
	for _, tm := range c.timers {
		if tm.at.After(t) {
			pending = append(pending, tm)
			continue
		}
		tm.fire(t)
	}
	c.timers = pending
}

// PendingTimers counts timers that have not fired or been stopped.
func (c *FakeClock) PendingTimers() int {
	c.mu.Lock()
	defer c.mu.Unlock()
	return len(c.timers)
}

type fakeTimer struct {
	at      time.Time
	ch      chan time.Time
	clock   *FakeClock
	stopped bool
	fired   bool
}

func (t *fakeTimer) fire(now time.Time) {
	t.fired = true
	t.ch <- now
}

func (t *fakeTimer) C() <-chan time.Time { return t.ch }

func (t *fakeTimer) Stop() bool {
	t.clock.mu.Lock()
	defer t.clock.mu.Unlock()
	if t.fired || t.stopped {
		return false
	}
	t.stopped = true
	for i, tm := range t.clock.timers {
		if tm == t {
			t.clock.timers = append(t.clock.timers[:i], t.clock.timers[i+1:]...)
			break
		}
	}
	return true
}

// RunFunc is the behaviour of a FakeRunner.
type RunFunc func(ctx context.Context, job tasks.Job, env *tasks.RunEnv) (tasks.RunResult, error)

// FakeRunner is a Runner whose behaviour a test supplies.
type FakeRunner struct {
	KindValue   tasks.Kind
	ValidateErr error
	Func        RunFunc

	mu    sync.Mutex
	calls []Call
}

// Call records one Run invocation.
type Call struct {
	JobID   string
	RunID   string
	Attempt int
}

// Kind returns the registered kind.
func (r *FakeRunner) Kind() tasks.Kind { return r.KindValue }

// Validate returns ValidateErr.
func (r *FakeRunner) Validate(context.Context, tasks.Job) error { return r.ValidateErr }

// Run records the call and delegates to Func; without Func it succeeds.
func (r *FakeRunner) Run(ctx context.Context, job tasks.Job, env *tasks.RunEnv) (tasks.RunResult, error) {
	r.mu.Lock()
	r.calls = append(r.calls, Call{JobID: job.ID, RunID: env.RunID, Attempt: env.Attempt})
	fn := r.Func
	r.mu.Unlock()
	if fn == nil {
		return tasks.RunResult{}, nil
	}
	return fn(ctx, job, env)
}

// Calls returns the recorded invocations.
func (r *FakeRunner) Calls() []Call {
	r.mu.Lock()
	defer r.mu.Unlock()
	return append([]Call(nil), r.calls...)
}
