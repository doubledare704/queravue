package monitor

import (
	"context"
	"errors"
	"reflect"
	"sync"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/session"
)

type clockTick struct {
	delay time.Duration
	fire  chan time.Time
}

type fakeClock struct {
	mu    sync.Mutex
	now   time.Time
	ticks chan clockTick
}

func (c *fakeClock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.now
}

func (c *fakeClock) After(delay time.Duration) <-chan time.Time {
	tick := clockTick{delay: delay, fire: make(chan time.Time, 1)}
	c.ticks <- tick
	return tick.fire
}

func (c *fakeClock) advance(t *testing.T, delay time.Duration) {
	t.Helper()
	tick := <-c.ticks
	if tick.delay != delay {
		t.Fatalf("scheduled delay = %v, want %v", tick.delay, delay)
	}
	c.mu.Lock()
	c.now = c.now.Add(delay)
	tick.fire <- c.now
	c.mu.Unlock()
}

type fakeSample struct {
	values map[string]float64
	err    error
}

type fakeSource struct {
	engine.Conn
	samples chan fakeSample
	closed  atomic.Int32
	calls   atomic.Int32
}

func (s *fakeSource) Close() error { s.closed.Add(1); return nil }

func (*fakeSource) MetricCatalog() []engine.MetricDescriptor {
	return []engine.MetricDescriptor{{Key: "counter", Kind: engine.MetricCounter}, {Key: "gauge", Kind: engine.MetricGauge}}
}

func (s *fakeSource) SampleMetrics(ctx context.Context) (engine.MetricSample, error) {
	s.calls.Add(1)
	select {
	case sample := <-s.samples:
		return engine.MetricSample{Values: sample.values}, sample.err
	case <-ctx.Done():
		return engine.MetricSample{}, ctx.Err()
	}
}

func (*fakeSource) ListActivity(context.Context, bool) ([]engine.Activity, error) { return nil, nil }

type fakeOpener struct {
	source *fakeSource
	opens  atomic.Int32
}

func (o *fakeOpener) Open(context.Context, string) (engine.Conn, engine.Descriptor, error) {
	o.opens.Add(1)
	return o.source, engine.Descriptor{ID: "fake"}, nil
}

func setupWatch(t *testing.T) (*Manager, *session.Manager, *session.Session, *fakeOpener, *fakeClock) {
	t.Helper()
	source := &fakeSource{samples: make(chan fakeSample, 1)}
	opener := &fakeOpener{source: source}
	sessions := session.NewManager(opener)
	t.Cleanup(sessions.Shutdown)
	s, err := sessions.Open(t.Context(), "saved")
	if err != nil {
		t.Fatal(err)
	}
	clock := &fakeClock{ticks: make(chan clockTick, 1), now: time.Unix(1000, 0)}
	return NewManager(clock), sessions, s, opener, clock
}

func openWatch(t *testing.T, m *Manager, s *session.Session, interval time.Duration) Watch {
	t.Helper()
	w, err := m.Watch(t.Context(), s, s.Conn.(engine.Monitor).MetricCatalog(), interval)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(w.Close)
	return w
}

func TestSharedSamplerRatesBackfillAndLastWatchClose(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		m, _, s, opener, clock := setupWatch(t)
		first := openWatch(t, m, s, 100*time.Millisecond)
		if first.Interval != time.Second || len(first.Backfill) != 0 {
			t.Fatalf("initial watch interval/backfill = %v/%v", first.Interval, first.Backfill)
		}

		ticks := []struct {
			input, expected map[string]float64
		}{
			{map[string]float64{"counter": 10, "gauge": 8}, map[string]float64{"gauge": 8}},
			{map[string]float64{"counter": 15}, map[string]float64{"counter": 5}},
			{map[string]float64{"counter": 2}, map[string]float64{}},
			{map[string]float64{"gauge": 0}, map[string]float64{"gauge": 0}},
			{map[string]float64{"counter": 6}, map[string]float64{}},
			{map[string]float64{"counter": 6}, map[string]float64{"counter": 0}},
		}
		var second Watch
		for i, tick := range ticks {
			if i > 0 {
				clock.advance(t, time.Second)
			}
			opener.source.samples <- fakeSample{values: tick.input}
			event := <-first.Events
			if event.Sample == nil || !reflect.DeepEqual(event.Sample.Values, tick.expected) {
				t.Fatalf("tick %d = %+v, want %v", i, event, tick.expected)
			}
			if i == 0 {
				second = openWatch(t, m, s, 0)
				if second.Interval != time.Second || len(second.Backfill) != 1 || !reflect.DeepEqual(second.Backfill[0], *event.Sample) {
					t.Fatalf("second watch = %v/%v", second.Interval, second.Backfill)
				}
			} else if other := <-second.Events; other.Sample != event.Sample {
				t.Fatal("watches received different samples")
			}
		}
		first.Close()
		if opener.source.closed.Load() != 0 {
			t.Fatal("closing one of two watches closed the connection")
		}
		second.Close()
		calls := opener.source.calls.Load()
		clock.advance(t, time.Second)
		synctest.Wait()
		if opener.opens.Load() != 2 || opener.source.closed.Load() != 1 || opener.source.calls.Load() != calls {
			t.Fatalf("opens=%d closes=%d samples=%d", opener.opens.Load(), opener.source.closed.Load(), opener.source.calls.Load())
		}
	})
}

func TestSamplerBackoffPartialValuesAndNetworkStop(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		m, _, s, opener, clock := setupWatch(t)
		w := openWatch(t, m, s, 0)
		if w.Interval != 2*time.Second {
			t.Fatalf("default interval = %v", w.Interval)
		}
		transient := errors.New("transient")
		opener.source.samples <- fakeSample{values: map[string]float64{"gauge": 1}, err: transient}
		if event := <-w.Events; event.Sample == nil || event.Sample.Values["gauge"] != 1 {
			t.Fatalf("partial sample = %+v", event)
		}
		if event := <-w.Events; !errors.Is(event.Err, transient) {
			t.Fatalf("partial sample error = %+v", event)
		}
		clock.advance(t, 4*time.Second)
		opener.source.samples <- fakeSample{err: transient}
		if event := <-w.Events; !errors.Is(event.Err, transient) {
			t.Fatalf("second error = %+v", event)
		}
		clock.advance(t, 8*time.Second)
		opener.source.samples <- fakeSample{values: map[string]float64{"gauge": 1}}
		if event := <-w.Events; event.Sample == nil {
			t.Fatalf("recovery = %+v", event)
		}
		clock.advance(t, 2*time.Second)
		network := engine.Errorf(engine.KindNetwork, "fake", "sample", "connection lost")
		opener.source.samples <- fakeSample{err: network}
		if event := <-w.Events; !errors.Is(event.Err, network) {
			t.Fatalf("network event = %+v", event)
		}
		if _, open := <-w.Events; open {
			t.Fatal("network error did not end the watch")
		}
		if opener.source.closed.Load() != 1 {
			t.Fatal("network error did not retire the monitoring connection")
		}
	})
}

func TestSlowSubscriberReceivesTerminalNetworkError(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		m, _, s, opener, clock := setupWatch(t)
		slow := openWatch(t, m, s, time.Second)
		fast := openWatch(t, m, s, time.Second)
		for i := range 6 {
			if i > 0 {
				clock.advance(t, time.Second)
			}
			opener.source.samples <- fakeSample{values: map[string]float64{"gauge": float64(i)}}
			if got := <-fast.Events; got.Sample == nil || got.Sample.Values["gauge"] != float64(i) {
				t.Fatalf("sample %d = %+v", i, got)
			}
		}
		clock.advance(t, time.Second)
		network := engine.Errorf(engine.KindNetwork, "fake", "sample", "connection lost")
		opener.source.samples <- fakeSample{err: network}
		if got := <-fast.Events; !errors.Is(got.Err, network) {
			t.Fatalf("fast terminal event = %+v", got)
		}

		var last Event
		count := 0
		for event := range slow.Events {
			count++
			last = event
		}
		if count != cap(slow.Events) || !errors.Is(last.Err, network) {
			t.Fatalf("slow watch received %d events, last was %+v", count, last)
		}
	})
}

func TestSessionCloseCancelsBlockedSampleAndClosesCompanion(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		m, sessions, s, opener, _ := setupWatch(t)
		w := openWatch(t, m, s, 0)
		synctest.Wait()
		sessions.Close(s.ID)
		if _, open := <-w.Events; open {
			t.Fatal("session close did not end the watch")
		}
		if opener.source.calls.Load() != 1 || opener.source.closed.Load() != 2 {
			t.Fatalf("sample calls=%d closes=%d", opener.source.calls.Load(), opener.source.closed.Load())
		}
	})
}

func TestSessionCloseEndsWatchBeforeSamplerContextIsCancelled(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		m, sessions, s, opener, _ := setupWatch(t)
		e, err := m.acquire(t.Context(), s)
		if err != nil {
			t.Fatal(err)
		}
		events := make(chan Event, 4)
		e.subscribers[events] = struct{}{}
		e.stopSampler = func() {}
		go m.sample(t.Context(), e, nil, time.Second)
		synctest.Wait()
		if calls := opener.source.calls.Load(); calls != 1 {
			t.Fatalf("sample calls = %d, want 1", calls)
		}
		sessions.Close(s.ID)
		if event, open := <-events; open {
			t.Fatalf("closed session published %+v", event)
		}
	})
}

func TestHistoryIsBoundedAndTimeOrdered(t *testing.T) {
	var history history
	now := time.Unix(10000, 0)
	start := now.Add(-2 * historyWindow)
	for at := start; !at.After(now); at = at.Add(time.Second) {
		history.append(engine.MetricSample{At: at})
	}
	full := history.snapshot(now)
	if len(full) != historyCapacity || len(history.samples) != historyCapacity {
		t.Fatalf("history length = %d/%d", len(full), len(history.samples))
	}
	for i, sample := range full {
		want := now.Add(-historyWindow).Add(time.Duration(i) * time.Second)
		if !sample.At.Equal(want) {
			t.Fatalf("history[%d] = %v, want %v", i, sample.At, want)
		}
	}
	if kept := history.snapshot(now.Add(historyWindow + time.Second)); len(kept) != 0 {
		t.Fatalf("expired samples = %d", len(kept))
	}
}
