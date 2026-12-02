package tasks

import (
	"context"
	"sync"
)

// dropQueue is a bounded queue whose producer never blocks: when full it drops
// the oldest item and the consumer is told how many were lost.
type dropQueue[T any] struct {
	mu      sync.Mutex
	items   []T
	max     int
	dropped int
	closed  bool
	notify  chan struct{}
}

func newDropQueue[T any](capacity int) *dropQueue[T] {
	return &dropQueue[T]{max: capacity, notify: make(chan struct{}, 1)}
}

func (q *dropQueue[T]) Push(v T) {
	q.mu.Lock()
	if q.closed {
		q.mu.Unlock()
		return
	}
	if len(q.items) >= q.max {
		q.items = q.items[1:]
		q.dropped++
	}
	q.items = append(q.items, v)
	q.mu.Unlock()
	q.wake()
}

func (q *dropQueue[T]) Close() {
	q.mu.Lock()
	q.closed = true
	q.mu.Unlock()
	q.wake()
}

func (q *dropQueue[T]) wake() {
	select {
	case q.notify <- struct{}{}:
	default:
	}
}

// Pop blocks for the next item. A positive gap means that many items were
// dropped before the next one; item is then the zero value.
func (q *dropQueue[T]) Pop(ctx context.Context) (item T, gap int, ok bool) {
	for {
		q.mu.Lock()
		switch {
		case q.dropped > 0:
			gap, q.dropped = q.dropped, 0
			q.mu.Unlock()
			return item, gap, true
		case len(q.items) > 0:
			item = q.items[0]
			q.items = q.items[1:]
			q.mu.Unlock()
			return item, 0, true
		case q.closed:
			q.mu.Unlock()
			return item, 0, false
		}
		q.mu.Unlock()
		select {
		case <-q.notify:
		case <-ctx.Done():
			return item, 0, false
		}
	}
}
