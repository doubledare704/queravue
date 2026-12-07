package session

import (
	"context"
	"errors"
	"log/slog"
	"sync"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

type fakeConn struct {
	mu     sync.Mutex
	closed int
}

func (c *fakeConn) Ping(context.Context) error { return nil }
func (c *fakeConn) ServerInfo(context.Context) (engine.ServerInfo, error) {
	return engine.ServerInfo{}, nil
}
func (c *fakeConn) Close() error { c.mu.Lock(); c.closed++; c.mu.Unlock(); return nil }

type fakeOpener struct {
	conns []*fakeConn
	err   error
}

func (o *fakeOpener) Open(_ context.Context, id string) (engine.Conn, engine.Descriptor, error) {
	if o.err != nil {
		return nil, engine.Descriptor{}, o.err
	}
	c := &fakeConn{}
	o.conns = append(o.conns, c)
	return c, engine.Descriptor{ID: id, Family: "postgres"}, nil
}

func newMgr(t *testing.T, o Opener, opts ...Option) *Manager {
	t.Helper()
	opts = append([]Option{WithLogger(slog.New(slog.DiscardHandler))}, opts...)
	m := NewManager(o, opts...)
	t.Cleanup(m.Shutdown)
	return m
}

func TestOpenGetClose(t *testing.T) {
	var closedHook []string
	o := &fakeOpener{}
	m := newMgr(t, o, WithOnClose(func(id string) { closedHook = append(closedHook, id) }))
	s, err := m.Open(context.Background(), "pg")
	if err != nil {
		t.Fatal(err)
	}
	if s.Dialect == nil || s.Dialect.Lexer() != sqlsplit.Postgres {
		t.Errorf("dialect = %v", s.Dialect)
	}
	if got, err := m.Get(s.ID); err != nil || got != s {
		t.Fatalf("Get: %v", err)
	}
	m.Close(s.ID)
	m.Close(s.ID) // idempotent
	if _, err := m.Get(s.ID); !errors.Is(err, ErrNotFound) {
		t.Errorf("Get after close: %v", err)
	}
	if o.conns[0].closed != 1 || len(closedHook) != 1 || closedHook[0] != s.ID {
		t.Errorf("closed=%d hook=%v", o.conns[0].closed, closedHook)
	}
}

func TestOpenError(t *testing.T) {
	want := errors.New("boom")
	m := newMgr(t, &fakeOpener{err: want})
	if _, err := m.Open(context.Background(), "x"); !errors.Is(err, want) {
		t.Errorf("err = %v", err)
	}
	if m.Len() != 0 {
		t.Error("session registered after failed open")
	}
}

func TestSequentialPerSession(t *testing.T) {
	m := newMgr(t, &fakeOpener{})
	s, _ := m.Open(context.Background(), "pg")
	ctx, finish, err := s.Begin(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if _, _, err := s.Begin(context.Background()); !errors.Is(err, ErrBusy) {
		t.Errorf("second Begin: %v", err)
	}
	s.Cancel()
	if ctx.Err() == nil {
		t.Error("Cancel did not cancel the run context")
	}
	finish()
	if _, f2, err := s.Begin(context.Background()); err != nil {
		t.Errorf("Begin after finish: %v", err)
	} else {
		f2()
	}
	s.Cancel() // nothing running: no-op
}

func TestIdleTimeout(t *testing.T) {
	var mu sync.Mutex
	now := time.Unix(1000, 0)
	clock := func() time.Time { mu.Lock(); defer mu.Unlock(); return now }
	advance := func(d time.Duration) { mu.Lock(); now = now.Add(d); mu.Unlock() }

	o := &fakeOpener{}
	m := newMgr(t, o, WithIdleTimeout(time.Minute), WithClock(clock))
	idle, _ := m.Open(context.Background(), "a")
	busy, _ := m.Open(context.Background(), "b")
	_, finish, _ := busy.Begin(context.Background())

	advance(30 * time.Second)
	if n := m.Sweep(); n != 0 {
		t.Fatalf("swept %d too early", n)
	}
	advance(2 * time.Minute)
	if n := m.Sweep(); n != 1 {
		t.Fatalf("swept %d, want 1 (a running session must survive)", n)
	}
	if _, err := m.Get(idle.ID); !errors.Is(err, ErrNotFound) {
		t.Error("idle session still open")
	}
	if _, err := m.Get(busy.ID); err != nil {
		t.Error("busy session was closed")
	}
	finish()
	advance(30 * time.Second) // finishing refreshes lastUsed
	if n := m.Sweep(); n != 0 {
		t.Errorf("swept %d right after activity", n)
	}
}

func TestCloseCancelsRunningStatement(t *testing.T) {
	m := newMgr(t, &fakeOpener{})
	s, _ := m.Open(context.Background(), "pg")
	ctx, finish, _ := s.Begin(context.Background())
	done := make(chan struct{})
	go func() { <-ctx.Done(); finish(); close(done) }()
	m.Close(s.ID) // must cancel, wait for finish, then close the conn
	select {
	case <-done:
	case <-time.After(2 * time.Second):
		t.Fatal("running statement was not cancelled")
	}
}

// Dialect makes fakeConn a sqldialect.Provider.
func (*fakeConn) Dialect() sqldialect.Dialect { return sqldialect.Postgres }

type releasingOpener struct {
	fakeOpener
	order *[]string
}

func (o *releasingOpener) OpenReleasing(ctx context.Context, id string) (engine.Conn, engine.Descriptor, func(), error) {
	conn, desc, err := o.Open(ctx, id)
	if err != nil {
		return nil, desc, nil, err
	}
	return &orderedConn{Conn: conn, order: o.order}, desc, func() { *o.order = append(*o.order, "release") }, nil
}

type orderedConn struct {
	engine.Conn
	order *[]string
}

func (c *orderedConn) Close() error {
	*c.order = append(*c.order, "close")
	return c.Conn.Close()
}

func TestReleaseRunsAfterConnClose(t *testing.T) {
	var order []string
	m := newMgr(t, &releasingOpener{order: &order})
	s, err := m.Open(context.Background(), "pg")
	if err != nil {
		t.Fatal(err)
	}
	m.Close(s.ID)
	if len(order) != 2 || order[0] != "close" || order[1] != "release" {
		t.Fatalf("order = %v", order)
	}
}

func TestCloseAllKeepsManagerUsable(t *testing.T) {
	var hooked int
	o := &fakeOpener{}
	m := newMgr(t, o, WithOnClose(func(string) { hooked++ }))
	for range 2 {
		if _, err := m.Open(context.Background(), "pg"); err != nil {
			t.Fatal(err)
		}
	}
	m.CloseAll()
	if m.Len() != 0 || hooked != 2 || o.conns[0].closed != 1 || o.conns[1].closed != 1 {
		t.Fatalf("len=%d hooks=%d", m.Len(), hooked)
	}
	if _, err := m.Open(context.Background(), "pg"); err != nil {
		t.Fatalf("Open after CloseAll: %v", err)
	}
}

func TestBeginDoubleFinishDoesNotPanic(t *testing.T) {
	m := newMgr(t, &fakeOpener{})
	s, err := m.Open(context.Background(), "pg")
	if err != nil {
		t.Fatal(err)
	}
	_, finish, err := s.Begin(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	finish()
	finish()
}

func TestHoldWaitsOnShutdownAndNoopsAfterClose(t *testing.T) {
	var order []string
	var mu sync.Mutex
	record := func(step string) {
		mu.Lock()
		order = append(order, step)
		mu.Unlock()
	}
	o := &releasingOpener{order: &order}
	m := newMgr(t, o)
	s, err := m.Open(context.Background(), "pg")
	if err != nil {
		t.Fatal(err)
	}
	release := s.Hold()
	closed := make(chan struct{})
	go func() {
		m.Close(s.ID)
		close(closed)
	}()
	select {
	case <-closed:
		t.Fatal("Close returned while Hold was still active")
	case <-time.After(30 * time.Millisecond):
	}
	record("release-hold")
	release()
	release()
	select {
	case <-closed:
	case <-time.After(2 * time.Second):
		t.Fatal("Close did not finish after Hold released")
	}
	if len(order) != 3 || order[0] != "release-hold" || order[1] != "close" || order[2] != "release" {
		t.Fatalf("order = %v, want [release-hold close release]", order)
	}
	s.Hold()()
}

func TestBeginWithinWaitsForBackgroundWork(t *testing.T) {
	m := newMgr(t, &fakeOpener{})
	s, _ := m.Open(context.Background(), "pg")
	_, finish, err := s.Begin(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	time.AfterFunc(100*time.Millisecond, finish)
	_, finish2, err := s.BeginWithin(context.Background(), 2*time.Second)
	if err != nil {
		t.Fatalf("BeginWithin: %v", err)
	}
	finish2()
}

func TestBeginWithinGivesUpWhenStillBusy(t *testing.T) {
	m := newMgr(t, &fakeOpener{})
	s, _ := m.Open(context.Background(), "pg")
	_, finish, _ := s.Begin(context.Background())
	defer finish()
	if _, _, err := s.BeginWithin(context.Background(), 50*time.Millisecond); !errors.Is(err, ErrBusy) {
		t.Errorf("err = %v, want ErrBusy", err)
	}
}

type deadConn struct{ fakeConn }

func (*deadConn) Ping(context.Context) error { return errors.New("connection lost") }

type deadOpener struct{}

func (*deadOpener) Open(context.Context, string) (engine.Conn, engine.Descriptor, error) {
	return &deadConn{}, engine.Descriptor{Family: "mysql"}, nil
}

func TestDropDeadClosesSessionWithBrokenConnection(t *testing.T) {
	m := newMgr(t, &deadOpener{})
	s, _ := m.Open(context.Background(), "my")
	if n := m.DropDead(); n != 1 {
		t.Fatalf("dropped = %d", n)
	}
	if _, err := m.Get(s.ID); !errors.Is(err, ErrNotFound) {
		t.Errorf("Get after drop: %v", err)
	}
}

func TestDropDeadKeepsHealthyAndBusySessions(t *testing.T) {
	m := newMgr(t, &deadOpener{})
	busy, _ := m.Open(context.Background(), "my")
	_, finish, _ := busy.Begin(context.Background())
	defer finish()
	healthy := newMgr(t, &fakeOpener{})
	h, _ := healthy.Open(context.Background(), "pg")
	if m.DropDead() != 0 || healthy.DropDead() != 0 {
		t.Error("dropped a busy or healthy session")
	}
	if _, err := healthy.Get(h.ID); err != nil {
		t.Error(err)
	}
}
