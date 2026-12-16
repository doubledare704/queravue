package completion

import (
	"slices"
	"strings"
	"sync"
	"time"
)

const (
	recencyVeryRecent = 2 * time.Minute
	recencyRecent     = 30 * time.Minute
	recencyMaxEntries = 1024
)

// Recency remembers which names a session used lately.
type Recency struct {
	mu   sync.RWMutex
	now  func() time.Time
	last map[string]time.Time
}

// NewRecency returns an empty Recency.
func NewRecency() *Recency { return &Recency{now: time.Now, last: map[string]time.Time{}} }

// Touch marks names as just used, case-insensitively.
func (r *Recency) Touch(names ...string) {
	if r == nil {
		return
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	at := r.now()
	for _, n := range names {
		r.last[lower(n)] = at
	}
	if len(r.last) <= recencyMaxEntries {
		return
	}
	for k, t := range r.last {
		if at.Sub(t) > recencyRecent {
			delete(r.last, k)
		}
	}
	if len(r.last) <= recencyMaxEntries {
		return
	}
	type entry struct {
		key string
		at  time.Time
	}
	entries := make([]entry, 0, len(r.last))
	for k, t := range r.last {
		entries = append(entries, entry{key: k, at: t})
	}
	slices.SortFunc(entries, func(a, b entry) int {
		if c := a.at.Compare(b.at); c != 0 {
			return c
		}
		return strings.Compare(a.key, b.key)
	})
	for _, e := range entries[:len(entries)-recencyMaxEntries] {
		delete(r.last, e.key)
	}
}

type recencySnapshot struct {
	r   *Recency
	now time.Time
}

func (r *Recency) snapshot() recencySnapshot {
	if r == nil {
		return recencySnapshot{}
	}
	r.mu.RLock()
	return recencySnapshot{r: r, now: r.now()}
}

func (s recencySnapshot) close() {
	if s.r != nil {
		s.r.mu.RUnlock()
	}
}

func (s recencySnapshot) bucket(name string) int {
	if s.r == nil || len(s.r.last) == 0 {
		return 2
	}
	at, ok := s.r.last[lower(name)]
	if !ok {
		return 2
	}
	switch age := s.now.Sub(at); {
	case age < recencyVeryRecent:
		return 0
	case age < recencyRecent:
		return 1
	}
	return 2
}

// SetClock replaces the time source, for tests.
func (r *Recency) SetClock(now func() time.Time) {
	r.mu.Lock()
	r.now = now
	r.mu.Unlock()
}

// Bucket says how lately name was used: 0 within minutes, 1 within half an hour, else 2.
func (r *Recency) Bucket(name string) int {
	s := r.snapshot()
	defer s.close()
	return s.bucket(name)
}
