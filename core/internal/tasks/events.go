package tasks

import (
	"context"
	"sync"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const eventBuffer = 256

// Change is a change a WatchTasks stream forwards. Exactly one field is set.
type Change struct {
	JobChanged *queravuev1.Job
	JobRemoved string
	RunChanged *queravuev1.Run
}

// Events fans changes out to watchers without ever blocking the publisher.
type Events struct {
	mu   sync.Mutex
	subs map[*EventSub]struct{}
}

// NewEvents returns an empty hub.
func NewEvents() *Events { return &Events{subs: map[*EventSub]struct{}{}} }

// EventSub is one watcher.
type EventSub struct {
	hub   *Events
	queue *dropQueue[Change]
}

// Subscribe starts a watcher; Close it when done.
func (e *Events) Subscribe() *EventSub {
	s := &EventSub{hub: e, queue: newDropQueue[Change](eventBuffer)}
	e.mu.Lock()
	e.subs[s] = struct{}{}
	e.mu.Unlock()
	return s
}

func (e *Events) publish(ev Change) {
	if e == nil {
		return
	}
	e.mu.Lock()
	defer e.mu.Unlock()
	for s := range e.subs {
		s.queue.Push(ev)
	}
}

// Next blocks for the next event. missed > 0 means that many events were
// dropped for a slow watcher and its view must be refreshed from a snapshot.
func (s *EventSub) Next(ctx context.Context) (ev Change, missed int, ok bool) {
	return s.queue.Pop(ctx)
}

// Close stops the watcher.
func (s *EventSub) Close() {
	s.hub.mu.Lock()
	delete(s.hub.subs, s)
	s.hub.mu.Unlock()
	s.queue.Close()
}
