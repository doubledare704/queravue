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
	head    int
	count   int
	dropped int
	closed  bool
	notify  chan struct{}
}

func newDropQueue[T any](capacity int) *dropQueue[T] {
	return &dropQueue[T]{
		items:  make([]T, max(capacity, 1)),
		notify: make(chan struct{}, 1),
	}
}

func (q *dropQueue[T]) Push(v T) {
	q.mu.Lock()
	if q.closed {
		q.mu.Unlock()
		return
	}
	if q.count == len(q.items) {
		q.items[q.head] = v
		q.head = (q.head + 1) % len(q.items)
		q.dropped++
	} else {
		q.items[(q.head+q.count)%len(q.items)] = v
		q.count++
	}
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
		case q.count > 0:
			var zero T
			item = q.items[q.head]
			q.items[q.head] = zero
			q.head = (q.head + 1) % len(q.items)
			q.count--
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
