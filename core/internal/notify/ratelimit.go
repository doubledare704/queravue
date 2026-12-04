package notify

import (
	"sync"
	"time"
)

const (
	// FailureInterval is the least time between two FAILURE notifications of one
	// job on one channel (ADR 0032 §2).
	FailureInterval = 15 * time.Minute

	limiterSweepInterval = FailureInterval
	limiterStaleTTL      = 24 * time.Hour
)

type limitKey struct{ jobID, channelID string }

type limitState struct {
	lastSent time.Time
	held     int
}

// failureLimiter lets one FAILURE through per job and channel per interval and
// counts what it held back for the next one that goes out.
type failureLimiter struct {
	mu        sync.Mutex
	state     map[limitKey]*limitState
	lastSweep time.Time
}

func newFailureLimiter() *failureLimiter { return &failureLimiter{state: map[limitKey]*limitState{}} }

// allow reports whether a notification may go out now; heldBack is the number
// suppressed since the previous one that did.
func (l *failureLimiter) allow(jobID, channelID string, now time.Time) (ok bool, heldBack int) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.maybeSweepLocked(now)
	key := limitKey{jobID, channelID}
	st := l.state[key]
	if st == nil {
		l.state[key] = &limitState{lastSent: now}
		return true, 0
	}
	if now.Sub(st.lastSent) >= FailureInterval || now.Before(st.lastSent) {
		heldBack = st.held
		st.lastSent, st.held = now, 0
		return true, heldBack
	}
	st.held++
	return false, 0
}

func (l *failureLimiter) maybeSweepLocked(now time.Time) {
	if l.lastSweep.IsZero() {
		l.lastSweep = now
		return
	}
	if now.Sub(l.lastSweep) < limiterSweepInterval && !now.Before(l.lastSweep) {
		return
	}
	l.lastSweep = now
	for k, st := range l.state {
		elapsed := now.Sub(st.lastSent)
		if elapsed >= limiterStaleTTL || (st.held == 0 && (elapsed >= FailureInterval || now.Before(st.lastSent))) {
			delete(l.state, k)
		}
	}
}

func (l *failureLimiter) forgetChannel(channelID string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	for k := range l.state {
		if k.channelID == channelID {
			delete(l.state, k)
		}
	}
}
