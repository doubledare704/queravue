package tasks

import (
	"context"
	"fmt"
	"log/slog"
	"strings"
	"sync"
	"time"
	"unicode/utf8"
)

// Log pipeline limits (ADR 0033 §2, §3).
const (
	MaxLineBytes  = 2 << 10
	HeadLines     = 500
	TailLines     = 4500
	MaxLogBytes   = 512 << 10
	FlushLines    = 50
	FlushInterval = 250 * time.Millisecond
	liveBuffer    = 256
	replayPage    = 500
)

// LogItem is one element of a log stream: a line, or a gap of omitted lines.
type LogItem struct {
	Line LogLine
	Gap  uint64
}

// Logs owns the log pipelines of active runs.
type Logs struct {
	store *RunStore
	clock Clock
	log   *slog.Logger

	mu     sync.Mutex
	active map[string]*RunLogger
}

// NewLogs returns the pipeline registry.
func NewLogs(store *RunStore, clock Clock, log *slog.Logger) *Logs {
	if log == nil {
		log = slog.Default()
	}
	return &Logs{store: store, clock: clock, log: log, active: map[string]*RunLogger{}}
}

// Open starts the pipeline of a run; attempts of one run share it.
func (l *Logs) Open(runID string) *RunLogger {
	l.mu.Lock()
	defer l.mu.Unlock()
	if r, ok := l.active[runID]; ok {
		return r
	}
	r := &RunLogger{
		logs: l, runID: runID, nextSeq: 1,
		kick: make(chan struct{}, 1), full: make(chan struct{}, 1), done: make(chan struct{}), stopped: make(chan struct{}),
	}
	l.active[runID] = r
	go r.loop()
	return r
}

// Active returns the pipeline of a run that has not ended.
func (l *Logs) Active(runID string) (*RunLogger, bool) {
	l.mu.Lock()
	defer l.mu.Unlock()
	r, ok := l.active[runID]
	return r, ok
}

type sizedLine struct {
	seq  uint64
	size int
}

// RunLogger implements RunLog for one run: it caps lines, batches them into
// tasks.db and fans them out to live subscribers without blocking the runner.
type RunLogger struct {
	logs  *Logs
	runID string

	mu             sync.Mutex
	nextSeq        uint64
	pending        []LogLine
	inflight       []LogLine
	headEnd        uint64
	headBytes      int
	tail           []sizedLine
	tailHead       int
	tailCount      int
	tailBytes      int
	evictedThrough uint64
	closed         bool
	subs           map[*LogSub]struct{}

	flushMu        sync.Mutex
	trimmedThrough uint64

	kick, full, done, stopped chan struct{}
}

// Log records one line.
func (r *RunLogger) Log(level Level, message string) {
	message = capLine(message)
	line := LogLine{Time: r.logs.clock.Now(), Level: level, Message: message}
	r.mu.Lock()
	if r.closed {
		r.mu.Unlock()
		return
	}
	line.Seq = r.nextSeq
	r.nextSeq++
	r.pending = append(r.pending, line)
	r.account(line.Seq, len(message))
	for sub := range r.subs {
		sub.queue.Push(LogItem{Line: line})
	}
	count := len(r.pending)
	r.mu.Unlock()
	switch {
	case count >= FlushLines:
		signal(r.full)
	case count == 1:
		signal(r.kick)
	}
}

func (r *RunLogger) account(seq uint64, size int) {
	if seq == r.headEnd+1 && seq <= HeadLines && r.headBytes < MaxLogBytes/4 {
		r.headEnd, r.headBytes = seq, r.headBytes+size
		return
	}
	if r.tail == nil {
		r.tail = make([]sizedLine, TailLines)
	}
	if r.tailCount == len(r.tail) {
		oldest := r.tail[r.tailHead]
		r.evictedThrough = oldest.seq
		r.tailBytes -= oldest.size
		r.tail[r.tailHead] = sizedLine{seq, size}
		r.tailHead = (r.tailHead + 1) % len(r.tail)
	} else {
		r.tail[(r.tailHead+r.tailCount)%len(r.tail)] = sizedLine{seq, size}
		r.tailCount++
	}
	r.tailBytes += size
	for r.tailCount > 1 && r.headBytes+r.tailBytes > MaxLogBytes {
		oldest := r.tail[r.tailHead]
		r.evictedThrough = oldest.seq
		r.tailBytes -= oldest.size
		r.tail[r.tailHead] = sizedLine{}
		r.tailHead = (r.tailHead + 1) % len(r.tail)
		r.tailCount--
	}
}

func signal(ch chan struct{}) {
	select {
	case ch <- struct{}{}:
	default:
	}
}

func capLine(message string) string {
	if len(message) <= MaxLineBytes {
		return strings.ToValidUTF8(message, "?")
	}
	cut := MaxLineBytes - len("…")
	for cut > 0 && !utf8.RuneStart(message[cut]) {
		cut--
	}
	return strings.ToValidUTF8(message[:cut], "?") + "…"
}

func (r *RunLogger) loop() {
	defer close(r.stopped)
	defer func() {
		if rec := recover(); rec != nil {
			r.logs.log.Error("tasks: run log loop panicked", "run", r.runID, "panic", fmt.Sprint(rec))
		}
	}()
	for {
		select {
		case <-r.kick:
		case <-r.done:
			return
		}
		timer := r.logs.clock.NewTimer(FlushInterval)
		select {
		case <-timer.C():
		case <-r.full:
			timer.Stop()
		case <-r.done:
			timer.Stop()
			return
		}
		r.flush()
	}
}

func (r *RunLogger) flush() {
	r.flushMu.Lock()
	defer r.flushMu.Unlock()
	r.mu.Lock()
	batch, headEnd, evicted := r.pending, r.headEnd, r.evictedThrough
	r.pending, r.inflight = nil, batch
	r.mu.Unlock()
	defer func() {
		r.mu.Lock()
		r.inflight = nil
		r.mu.Unlock()
	}()
	keep := batch[:0:0]
	for _, line := range batch {
		if line.Seq <= headEnd || line.Seq > evicted {
			keep = append(keep, line)
		}
	}
	ctx := context.Background()
	if err := r.logs.store.AppendLines(ctx, r.runID, keep); err != nil {
		r.logs.log.Warn("tasks: store run log", "run", r.runID, "err", err)
	}
	if evicted > r.trimmedThrough {
		if err := r.logs.store.DeleteLines(ctx, r.runID, headEnd, evicted); err != nil {
			r.logs.log.Warn("tasks: trim run log", "run", r.runID, "err", err)
			return
		}
		r.trimmedThrough = evicted
	}
}

// Close flushes the rest, ends live streams and retires the pipeline.
func (r *RunLogger) Close() {
	r.mu.Lock()
	if r.closed {
		r.mu.Unlock()
		return
	}
	r.closed = true
	r.mu.Unlock()
	close(r.done)
	<-r.stopped
	r.flush()
	r.mu.Lock()
	for sub := range r.subs {
		sub.queue.Close()
	}
	r.mu.Unlock()
	r.logs.mu.Lock()
	delete(r.logs.active, r.runID)
	r.logs.mu.Unlock()
}

// LogSub is a live follower of a run's log.
type LogSub struct {
	logger  *RunLogger
	queue   *dropQueue[LogItem]
	Pending []LogLine
}

// Subscribe snapshots the lines not yet stored and follows new ones.
func (r *RunLogger) Subscribe() *LogSub {
	r.mu.Lock()
	defer r.mu.Unlock()
	sub := &LogSub{logger: r, queue: newDropQueue[LogItem](liveBuffer), Pending: append(append([]LogLine(nil), r.inflight...), r.pending...)}
	if r.closed {
		sub.queue.Close()
		return sub
	}
	if r.subs == nil {
		r.subs = map[*LogSub]struct{}{}
	}
	r.subs[sub] = struct{}{}
	return sub
}

// Close detaches the follower.
func (s *LogSub) Close() {
	s.logger.mu.Lock()
	delete(s.logger.subs, s)
	s.logger.mu.Unlock()
	s.queue.Close()
}

// Stream replays the stored lines from seq from, then follows the run while it
// is active. Omitted lines are reported as a gap item.
func (l *Logs) Stream(ctx context.Context, runID string, from uint64, send func(LogItem) error) error {
	from = max(from, 1)
	var sub *LogSub
	if logger, ok := l.Active(runID); ok {
		sub = logger.Subscribe()
		defer sub.Close()
	}
	expected := from
	emit := func(line LogLine, afterGap bool) error {
		if line.Seq < expected {
			return nil
		}
		if line.Seq > expected && !afterGap {
			if err := send(LogItem{Gap: line.Seq - expected}); err != nil {
				return err
			}
		}
		expected = line.Seq + 1
		return send(LogItem{Line: line})
	}
	for cursor := from; ; {
		lines, err := l.store.Lines(ctx, runID, cursor, replayPage)
		if err != nil {
			return err
		}
		for _, line := range lines {
			if err := emit(line, false); err != nil {
				return err
			}
		}
		if len(lines) < replayPage {
			break
		}
		cursor = lines[len(lines)-1].Seq + 1
	}
	if sub == nil {
		return nil
	}
	for _, line := range sub.Pending {
		if err := emit(line, false); err != nil {
			return err
		}
	}
	afterGap := false
	for {
		item, dropped, ok := sub.queue.Pop(ctx)
		if !ok {
			return nil
		}
		if dropped > 0 {
			afterGap = true
			if err := send(LogItem{Gap: uint64(dropped)}); err != nil {
				return err
			}
			continue
		}
		if err := emit(item.Line, afterGap); err != nil {
			return err
		}
		afterGap = false
	}
}
