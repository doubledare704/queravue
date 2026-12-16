package tasks

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"math/rand/v2"
	"sync"
	"time"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks/schedule"
)

// Scheduler errors.
var (
	ErrRunNotFound = errors.New("tasks: run not found")
	ErrJobBusy     = errors.New("tasks: the job already has an active run")
	ErrJobInvalid  = errors.New("tasks: the job definition is invalid")
)

const minSleep = 10 * time.Millisecond

// RunSink receives the outcome of finished runs so notifications can be
// matched to the job's rules (PR 8). A nil sink drops them.
type RunSink interface {
	Emit(ctx context.Context, job *queravuev1.Job, n Notification)
}

// SchedulerConfig wires a Scheduler. Zero numeric fields take ADR 0030 defaults.
type SchedulerConfig struct {
	Jobs     *Jobs
	Runs     *RunStore
	Registry Registry
	Logs     *Logs
	Events   *Events
	Clock    Clock
	Sink     RunSink
	Logger   *slog.Logger

	Slice             time.Duration
	MaxConcurrent     int
	MaxConcurrentSync int
	QueueWait         time.Duration
	AbandonAfter      time.Duration
	Retention         Retention
	// Jitter returns a value in [0,1) placing the retry jitter; nil is random.
	Jitter func() float64
}

type queuedRun struct {
	run        Run
	enqueuedAt time.Time
	notBefore  time.Time
}

type activeRun struct {
	run       Run
	ctx       context.Context
	cancel    context.CancelFunc
	cancelReq bool
	timedOut  bool
	shutdown  bool
	abandoned bool
	done      chan struct{}
	version   uint64
}

type cachedTriggers struct {
	defs  []*queravuev1.Trigger
	built []BuiltTrigger
	err   error
}

// Scheduler fires jobs on their triggers and runs them (ADR 0030).
type Scheduler struct {
	cfg SchedulerConfig

	baseCtx    context.Context
	baseCancel context.CancelFunc
	kick       chan struct{}
	wg         sync.WaitGroup

	tickMu   sync.Mutex
	lastTick time.Time
	states   map[string]*JobState
	flushed  map[string]time.Time

	triggerMu sync.Mutex
	triggers  map[string]cachedTriggers

	mu             sync.Mutex
	queue          []*queuedRun
	running        map[string]*activeRun
	connBusy       map[string]string
	quiescing      map[string]bool
	admitting      map[string]chan struct{}
	lastPrune      time.Time
	runsSincePrune int
}

// NewScheduler returns a stopped scheduler.
func NewScheduler(cfg SchedulerConfig) *Scheduler {
	cfg.Slice = orDuration(cfg.Slice, SliceLength)
	cfg.QueueWait = orDuration(cfg.QueueWait, QueueWaitLimit)
	cfg.AbandonAfter = orDuration(cfg.AbandonAfter, AbandonAfter)
	if cfg.MaxConcurrent <= 0 {
		cfg.MaxConcurrent = DefaultConcurrency
	}
	if cfg.MaxConcurrentSync <= 0 {
		cfg.MaxConcurrentSync = DefaultConcurrency
	}
	if cfg.Retention == (Retention{}) {
		cfg.Retention = DefaultRetention
	}
	if cfg.Jitter == nil {
		cfg.Jitter = rand.Float64
	}
	if cfg.Logger == nil {
		cfg.Logger = slog.Default()
	}
	ctx, cancel := context.WithCancel(context.Background())
	return &Scheduler{
		cfg: cfg, baseCtx: ctx, baseCancel: cancel, kick: make(chan struct{}, 1),
		states: map[string]*JobState{}, flushed: map[string]time.Time{},
		triggers: map[string]cachedTriggers{},
		running:  map[string]*activeRun{}, connBusy: map[string]string{}, quiescing: map[string]bool{}, admitting: map[string]chan struct{}{},
	}
}

func orDuration(d, def time.Duration) time.Duration {
	if d <= 0 {
		return def
	}
	return d
}

func (s *Scheduler) now() time.Time { return schedule.WallClock(s.cfg.Clock.Now()) }

// Start recovers runs a dead core left behind, then evaluates triggers until
// ctx ends or Stop is called.
func (s *Scheduler) Start(ctx context.Context) error {
	if err := s.Recover(ctx); err != nil {
		return err
	}
	s.wg.Add(1)
	go func() {
		defer s.wg.Done()
		defer func() {
			if r := recover(); r != nil {
				crashreport.Record("tasks: scheduler loop", r)
				s.cfg.Logger.Error("tasks: scheduler loop panicked", "panic", fmt.Sprint(r))
			}
		}()
		s.loop(ctx)
	}()
	return nil
}

// Recover marks runs found queued or running as INTERRUPTED (ADR 0030 §12).
func (s *Scheduler) Recover(ctx context.Context) error {
	stale, err := s.cfg.Runs.MarkInterrupted(ctx, s.now())
	if err != nil {
		return err
	}
	for _, run := range stale {
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
		s.notify(ctx, run)
	}
	return nil
}

// Kick asks the loop to re-evaluate now, after a job changed.
func (s *Scheduler) Kick() {
	select {
	case s.kick <- struct{}{}:
	default:
	}
}

func (s *Scheduler) loop(ctx context.Context) {
	for {
		s.Tick(ctx)
		timer := s.cfg.Clock.NewTimer(s.sleepFor())
		select {
		case <-ctx.Done():
			timer.Stop()
			return
		case <-s.baseCtx.Done():
			timer.Stop()
			return
		case <-timer.C():
		case <-s.kick:
			timer.Stop()
		}
	}
}

func (s *Scheduler) sleepFor() time.Duration {
	now := s.now()
	wait := s.cfg.Slice
	if next, ok := s.NextFire(); ok {
		wait = min(wait, next.Sub(now))
	}
	s.mu.Lock()
	for _, q := range s.queue {
		due := q.notBefore
		if due.IsZero() && q.run.Kind == KindSync {
			continue
		}
		if due.IsZero() {
			due = q.enqueuedAt.Add(s.cfg.QueueWait)
		}
		wait = min(wait, due.Sub(now))
	}
	s.mu.Unlock()
	return max(wait, minSleep)
}

// ActiveRuns counts queued and running runs.
func (s *Scheduler) ActiveRuns() uint32 {
	s.mu.Lock()
	defer s.mu.Unlock()
	return uint32(len(s.queue) + len(s.running)) //nolint:gosec // bounded by the queue cap
}

// CancelRun cancels a running or waiting run; a finished run is left alone.
func (s *Scheduler) CancelRun(ctx context.Context, runID string) error {
	s.mu.Lock()
	if ar, ok := s.running[runID]; ok {
		ar.cancelReq = true
		ar.cancel()
		s.mu.Unlock()
		return nil
	}
	for i, q := range s.queue {
		if q.run.ID == runID {
			s.queue = append(s.queue[:i], s.queue[i+1:]...)
			q.run.Status, q.run.FinishedAt, q.run.Reason = StatusCanceled, s.now(), "canceled before it started"
			q.run.ErrorKind, q.run.ErrorMessage = ErrorCanceled, "the run was canceled"
			pause := q.run.Kind == KindSync && !s.quiescing[q.run.JobID]
			s.mu.Unlock()
			if pause {
				if job, ok := s.cfg.Jobs.Get(q.run.JobID); ok {
					s.pauseContinuous(job)
				}
			}
			_ = s.cfg.Runs.UpdateRun(ctx, q.run)
			s.cfg.Events.publish(Change{RunChanged: RunProto(q.run)})
			if logger, ok := s.cfg.Logs.Active(runID); ok {
				logger.Close()
			}
			return nil
		}
	}
	s.mu.Unlock()
	_, found, err := s.cfg.Runs.GetRun(ctx, runID)
	if err != nil {
		return err
	}
	if !found {
		return ErrRunNotFound
	}
	return nil
}

// Stop ends the loop. With drain it first lets active runs finish for up to
// wait; runs still active are then canceled and recorded INTERRUPTED.
func (s *Scheduler) Stop(drain bool, wait time.Duration) {
	if drain && wait > 0 {
		timer := s.cfg.Clock.NewTimer(wait)
		ticker := time.NewTicker(50 * time.Millisecond)
		for s.ActiveRuns() > 0 {
			select {
			case <-timer.C():
			case <-ticker.C:
				continue
			}
			break
		}
		ticker.Stop()
		timer.Stop()
	}
	s.mu.Lock()
	for _, ar := range s.running {
		ar.shutdown = true
		ar.cancel()
	}
	abandoned := s.queue
	s.queue = nil
	s.baseCancel()
	s.mu.Unlock()
	s.interruptQueued(abandoned)
	done := make(chan struct{})
	go func() { s.wg.Wait(); close(done) }()
	stopTimer := time.NewTimer(s.cfg.AbandonAfter + 5*time.Second)
	defer stopTimer.Stop()
	select {
	case <-done:
	case <-stopTimer.C:
	}
	s.flushStates()
}

func (s *Scheduler) interruptQueued(queued []*queuedRun) {
	now := s.now()
	for _, q := range queued {
		run := q.run
		run.Status, run.FinishedAt, run.Reason = StatusInterrupted, now, "the core stopped before this run started"
		if !run.StartedAt.IsZero() {
			run.Reason = "the core stopped while this run waited to retry"
		}
		if logger, ok := s.cfg.Logs.Active(run.ID); ok {
			logger.Close()
		}
		if err := s.cfg.Runs.UpdateRun(context.Background(), run); err != nil {
			s.cfg.Logger.Warn("tasks: interrupt queued run", "run", run.ID, "err", err)
		}
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
		s.notify(context.Background(), run)
	}
}

func (s *Scheduler) flushStates() {
	s.tickMu.Lock()
	defer s.tickMu.Unlock()
	for id, st := range s.states {
		_ = s.cfg.Runs.SaveState(context.Background(), id, *st)
	}
}

// CancelJob cancels the running run of a job and drops its waiting runs.
func (s *Scheduler) CancelJob(ctx context.Context, jobID string) {
	s.mu.Lock()
	var ids []string
	for _, ar := range s.running {
		if ar.run.JobID == jobID {
			ar.cancelReq = true
			ar.cancel()
		}
	}
	for _, q := range s.queue {
		if q.run.JobID == jobID {
			ids = append(ids, q.run.ID)
		}
	}
	s.mu.Unlock()
	for _, id := range ids {
		_ = s.CancelRun(ctx, id)
	}
}
