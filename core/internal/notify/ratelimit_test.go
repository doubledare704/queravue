package notify

import (
	"testing"
	"time"
)

func TestFailureLimiterPrunesStaleEntries(t *testing.T) {
	l := newFailureLimiter()
	t0 := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)

	if ok, held := l.allow("job-expired", "ch1", t0); !ok || held != 0 {
		t.Fatalf("first allow = (%v, %d), want (true, 0)", ok, held)
	}
	if ok, held := l.allow("job-suppressed", "ch1", t0); !ok || held != 0 {
		t.Fatalf("suppressed first allow = (%v, %d), want (true, 0)", ok, held)
	}
	if ok, held := l.allow("job-suppressed", "ch1", t0.Add(time.Minute)); ok || held != 0 {
		t.Fatalf("suppressed second allow = (%v, %d), want (false, 0)", ok, held)
	}
	if ok, held := l.allow("job-active", "ch1", t0.Add(FailureInterval-time.Minute)); !ok || held != 0 {
		t.Fatalf("active allow = (%v, %d), want (true, 0)", ok, held)
	}

	t1 := t0.Add(FailureInterval)
	if ok, held := l.allow("job-trigger", "ch1", t1); !ok || held != 0 {
		t.Fatalf("trigger allow = (%v, %d), want (true, 0)", ok, held)
	}

	if _, exists := l.state[limitKey{"job-expired", "ch1"}]; exists {
		t.Fatal("expired entry with no held notifications was not pruned")
	}
	if _, exists := l.state[limitKey{"job-active", "ch1"}]; !exists {
		t.Fatal("active entry within FailureInterval was pruned")
	}
	if _, exists := l.state[limitKey{"job-suppressed", "ch1"}]; !exists {
		t.Fatal("entry with held notifications was pruned before stale TTL")
	}

	t2 := t0.Add(limiterStaleTTL)
	if ok, held := l.allow("job-trigger-2", "ch1", t2); !ok || held != 0 {
		t.Fatalf("late trigger allow = (%v, %d), want (true, 0)", ok, held)
	}
	if _, exists := l.state[limitKey{"job-suppressed", "ch1"}]; exists {
		t.Fatal("abandoned entry with held notifications was not pruned after stale TTL")
	}
	if len(l.state) != 1 {
		t.Fatalf("len(state) = %d, want 1", len(l.state))
	}
}
