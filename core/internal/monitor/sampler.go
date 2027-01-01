package monitor

import (
	"context"
	"math"
	"sync"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
	"github.com/doubledare704/queravue/core/internal/session"
)

const (
	defaultInterval  = 2 * time.Second
	minInterval      = time.Second
	historyWindow    = 15 * time.Minute
	historyCapacity  = int(historyWindow/minInterval) + 1
	operationTimeout = 10 * time.Second
	maxBackoff       = 30 * time.Second
)

// Event carries either a sample or an in-band failure.
type Event struct {
	Sample *engine.MetricSample
	Err    error
}

// Watch begins with history and follows it with live events.
type Watch struct {
	Backfill []engine.MetricSample
	Interval time.Duration
	Events   <-chan Event
	Close    func()
}

// Watch shares the first subscriber’s interval until all subscribers leave.
func (m *Manager) Watch(ctx context.Context, s *session.Session, catalog []engine.MetricDescriptor, interval time.Duration) (Watch, error) {
	e, err := m.acquire(ctx, s)
	if err != nil {
		return Watch{}, err
	}
	releaseHold := s.Hold()
	e.mu.Lock()
	if e.ctx.Err() != nil {
		e.mu.Unlock()
		releaseHold()
		m.release(e)
		return Watch{}, session.ErrNotFound
	}
	if e.stopSampler == nil {
		if interval == 0 {
			interval = defaultInterval
		}
		e.interval = max(interval, minInterval)
		var samplerCtx context.Context
		samplerCtx, e.stopSampler = context.WithCancel(e.ctx)
		go m.sample(samplerCtx, e, catalog, e.interval)
	}
	events := make(chan Event, 4)
	e.subscribers[events] = struct{}{}
	watch := Watch{Backfill: e.history.snapshot(m.clock.Now()), Interval: e.interval, Events: events}
	e.mu.Unlock()
	stopHold := context.AfterFunc(e.ctx, releaseHold)
	watch.Close = sync.OnceFunc(func() {
		stopHold()
		e.mu.Lock()
		e.removeSubscriber(events)
		e.mu.Unlock()
		releaseHold()
		m.release(e)
	})
	return watch, nil
}

func (e *entry) removeSubscriber(events chan Event) {
	if _, ok := e.subscribers[events]; !ok {
		return
	}
	delete(e.subscribers, events)
	close(events)
	if len(e.subscribers) == 0 {
		e.stopSampler()
		e.stopSampler = nil
		e.history = history{}
	}
}

func (m *Manager) sample(ctx context.Context, e *entry, catalog []engine.MetricDescriptor, interval time.Duration) {
	defer e.finishSampling(ctx)
	var previous engine.MetricSample
	delay := interval
	for ctx.Err() == nil {
		var raw engine.MetricSample
		sampleCtx, cancel := context.WithTimeout(ctx, operationTimeout)
		err := e.use(sampleCtx, func(ctx context.Context, _ engine.Conn, source engine.Monitor) error {
			var err error
			raw, err = source.SampleMetrics(ctx)
			return err
		})
		cancel()
		// Closing the session can cancel the sample before the cancellation reaches ctx.
		if ctx.Err() != nil || e.ctx.Err() != nil {
			return
		}
		terminal := monitorutil.IsNetwork(err)
		if err == nil || len(raw.Values) != 0 && !terminal {
			if raw.At.IsZero() {
				raw.At = m.clock.Now()
			}
			sample := rates(catalog, previous, raw)
			previous = raw
			e.publish(ctx, Event{Sample: &sample})
		} else {
			previous = engine.MetricSample{}
		}
		if err != nil {
			e.publish(ctx, Event{Err: err})
			if terminal {
				m.retire(e)
				return
			}
			delay = max(interval, min(delay*2, maxBackoff))
		} else {
			delay = interval
		}
		select {
		case <-ctx.Done():
			return
		case <-m.clock.After(delay):
		}
	}
}

func (e *entry) finishSampling(ctx context.Context) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if ctx.Err() != nil && e.ctx.Err() == nil {
		return
	}
	for events := range e.subscribers {
		e.removeSubscriber(events)
	}
}

func (e *entry) publish(ctx context.Context, event Event) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if ctx.Err() != nil {
		return
	}
	if event.Sample != nil {
		e.history.append(*event.Sample)
	}
	for events := range e.subscribers {
		select {
		case events <- event:
		default:
			// Keep slow subscribers attached so they can still receive a terminal error.
			select {
			case <-events:
			default:
			}
			events <- event
		}
	}
}

func rates(catalog []engine.MetricDescriptor, previous, current engine.MetricSample) engine.MetricSample {
	sample := engine.MetricSample{At: current.At, Values: make(map[string]float64, len(current.Values))}
	elapsed := current.At.Sub(previous.At).Seconds()
	for _, descriptor := range catalog {
		value, known := current.Values[descriptor.Key]
		if !known || math.IsNaN(value) || math.IsInf(value, 0) {
			continue
		}
		if descriptor.Kind == engine.MetricCounter {
			before, known := previous.Values[descriptor.Key]
			if !known || elapsed <= 0 || value < before {
				continue
			}
			value = (value - before) / elapsed
			if math.IsNaN(value) || math.IsInf(value, 0) {
				continue
			}
		}
		sample.Values[descriptor.Key] = value
	}
	return sample
}
