package agent

import (
	"sync"
	"time"
)

// Leases counts open client streams. When the last one ends and none returns
// within grace, onIdle runs once.
type Leases struct {
	grace  time.Duration
	onIdle func()

	mu    sync.Mutex
	held  int
	timer *time.Timer
}

// NewLeases returns Leases that call onIdle after grace without a lease.
func NewLeases(grace time.Duration, onIdle func()) *Leases {
	return &Leases{grace: grace, onIdle: onIdle}
}

// Acquire takes a lease and returns its release function.
func (l *Leases) Acquire() (release func()) {
	l.mu.Lock()
	l.held++
	if l.timer != nil {
		l.timer.Stop()
		l.timer = nil
	}
	l.mu.Unlock()
	var once sync.Once
	return func() { once.Do(l.release) }
}

func (l *Leases) release() {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.held--
	if l.held > 0 {
		return
	}
	var t *time.Timer
	t = time.AfterFunc(l.grace, func() {
		l.mu.Lock()
		current := l.timer == t && l.held == 0
		if current {
			l.timer = nil
		}
		l.mu.Unlock()
		if current {
			l.onIdle()
		}
	})
	l.timer = t
}
