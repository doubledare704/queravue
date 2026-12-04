package tasks

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"math/rand/v2"
	"sort"
	"sync"
	"time"

	"github.com/google/uuid"
	"google.golang.org/protobuf/proto"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/redact"
	"github.com/doubledare704/queravue/core/internal/tasks/schedule"
)

// Scheduler errors.
var (
	ErrRunNotFound = errors.New("tasks: run not found")
	ErrJobBusy     = errors.New("tasks: the job already has an active run")
	ErrJobInvalid  = errors.New("tasks: the job definition is invalid")
)

const (
	maxRecordedMisses  = 1000
	maxFireScan        = 100000
	stateFlushInterval = 5 * time.Minute
	pruneMinInterval   = time.Minute
	pruneEveryRuns     = 25
	minSleep           = 10 * time.Millisecond
)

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

	Slice         time.Duration
	MaxConcurrent int
	QueueWait     time.Duration
	AbandonAfter  time.Duration
	Retention     Retention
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
		running:  map[string]*activeRun{}, connBusy: map[string]string{},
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
		if due.IsZero() {
			due = q.enqueuedAt.Add(s.cfg.QueueWait)
		}
		wait = min(wait, due.Sub(now))
	}
	s.mu.Unlock()
	return max(wait, minSleep)
}

func (s *Scheduler) triggersFor(job *queravuev1.Job) ([]BuiltTrigger, error) {
	id := job.GetId()
	defs := job.GetTriggers()
	s.triggerMu.Lock()
	if c, ok := s.triggers[id]; ok && triggersMatch(c.defs, defs) {
		built, err := c.built, c.err
		s.triggerMu.Unlock()
		return built, err
	}
	s.triggerMu.Unlock()

	built, err := BuildTriggers(defs)

	s.triggerMu.Lock()
	s.triggers[id] = cachedTriggers{defs: defs, built: built, err: err}
	s.triggerMu.Unlock()
	return built, err
}

func triggersMatch(a, b []*queravuev1.Trigger) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if !proto.Equal(a[i], b[i]) {
			return false
		}
	}
	return true
}

// NextFire is the earliest upcoming fire of an enabled job.
func (s *Scheduler) NextFire() (time.Time, bool) {
	now := s.now()
	var best time.Time
	for _, job := range s.cfg.Jobs.List() {
		if !job.GetEnabled() || job.GetDefinitionError() != nil {
			continue
		}
		built, err := s.triggersFor(job)
		if err != nil {
			continue
		}
		for _, t := range built {
			if !t.Def.GetEnabled() {
				continue
			}
			if next, ok := t.Schedule.Next(now); ok && (best.IsZero() || next.Before(best)) {
				best = next
			}
		}
	}
	return best, !best.IsZero()
}

// ActiveRuns counts queued and running runs.
func (s *Scheduler) ActiveRuns() uint32 {
	s.mu.Lock()
	defer s.mu.Unlock()
	return uint32(len(s.queue) + len(s.running)) //nolint:gosec // bounded by the queue cap
}

// Tick evaluates every job against the wall clock once: it fires or records
// missed fires, expires waiting runs and starts what the limits allow. The
// loop calls it at least every slice; tests call it directly.
func (s *Scheduler) Tick(ctx context.Context) {
	s.tickMu.Lock()
	defer s.tickMu.Unlock()
	now := s.now()
	catchUp := s.lastTick.IsZero() || schedule.ClockJumped(s.lastTick, now, s.cfg.Slice)
	s.lastTick = now
	if err := s.cfg.Jobs.Refresh(); err != nil {
		s.cfg.Logger.Warn("tasks: refresh jobs", "err", err)
	}
	jobs := s.cfg.Jobs.List()
	known := map[string]bool{}
	for _, job := range jobs {
		known[job.GetId()] = true
		s.evaluateJob(ctx, job, now, catchUp)
	}
	s.forgetDeleted(ctx, known)
	s.expireQueue(ctx, now)
	s.dispatch(ctx)
}

type missedFire struct {
	trigger BuiltTrigger
	at      time.Time
}

func (s *Scheduler) stateOf(ctx context.Context, job *queravuev1.Job, now time.Time) (*JobState, bool) {
	jobID := job.GetId()
	if st, ok := s.states[jobID]; ok {
		return st, true
	}
	stored, seen, err := s.cfg.Runs.State(ctx, jobID)
	if err != nil {
		s.cfg.Logger.Warn("tasks: read scheduler state", "job", jobID, "err", err)
	}
	if !seen {
		stored = JobState{LastEvaluated: now}
		if created := job.GetCreatedAt(); created != nil && created.AsTime().Before(now) {
			stored.LastEvaluated = created.AsTime()
		}
	}
	s.states[jobID] = &stored
	return &stored, seen
}

func (s *Scheduler) persistState(ctx context.Context, jobID string, st *JobState, now time.Time, force bool) {
	if !force && now.Sub(s.flushed[jobID]) < stateFlushInterval {
		return
	}
	if err := s.cfg.Runs.SaveState(ctx, jobID, *st); err != nil {
		s.cfg.Logger.Warn("tasks: save scheduler state", "job", jobID, "err", err)
		return
	}
	s.flushed[jobID] = now
}

func (s *Scheduler) forgetDeleted(ctx context.Context, known map[string]bool) {
	for id := range s.states {
		if !known[id] {
			delete(s.states, id)
			delete(s.flushed, id)
			_ = s.cfg.Runs.DeleteState(ctx, id)
		}
	}
	s.triggerMu.Lock()
	for id := range s.triggers {
		if !known[id] {
			delete(s.triggers, id)
		}
	}
	s.triggerMu.Unlock()
}

func (s *Scheduler) evaluateJob(ctx context.Context, job *queravuev1.Job, now time.Time, catchUp bool) {
	st, seen := s.stateOf(ctx, job, now)
	if !seen {
		s.persistState(ctx, job.GetId(), st, now, true)
	}
	from := st.LastEvaluated
	st.LastEvaluated = now
	defer func() { s.persistState(ctx, job.GetId(), st, now, false) }()
	if !job.GetEnabled() || job.GetDefinitionError() != nil {
		return
	}
	built, err := s.triggersFor(job)
	if err != nil {
		return
	}
	var due []missedFire
	for _, t := range built {
		if !t.Def.GetEnabled() {
			continue
		}
		for _, at := range s.firesIn(t, from, now) {
			due = append(due, missedFire{trigger: t, at: at})
		}
	}
	if len(due) == 0 {
		return
	}
	sort.SliceStable(due, func(i, j int) bool { return due[i].at.Before(due[j].at) })
	if catchUp {
		s.catchUp(ctx, job, due, now)
	} else {
		for _, f := range due {
			s.fire(ctx, job, f.trigger, f.at, RunTriggerKindOf(f.trigger.Schedule), now)
		}
	}
	s.persistState(ctx, job.GetId(), st, now, true)
	s.retireOnceTriggers(job, due)
}

// firesIn returns the latest fires in (from, to], at most maxRecordedMisses.
func (s *Scheduler) firesIn(t BuiltTrigger, from, to time.Time) []time.Time {
	var fires []time.Time
	cursor := from
	if every := time.Duration(t.Def.GetInterval().GetEverySeconds()) * time.Second; every > 0 {
		if span := to.Sub(cursor); span > 0 && every <= span/(maxRecordedMisses+1) {
			cursor = to.Add(-(maxRecordedMisses + 1) * every)
		}
	}
	for range maxFireScan {
		next, ok := t.Schedule.Next(cursor)
		if !ok || next.After(to) {
			break
		}
		fires = append(fires, next)
		if len(fires) > maxRecordedMisses {
			fires = fires[1:]
		}
		cursor = next
	}
	return fires
}

func (s *Scheduler) catchUp(ctx context.Context, job *queravuev1.Job, due []missedFire, now time.Time) {
	policy := PolicyOf(job.GetPolicy())
	latest := len(due) - 1
	runLatest := policy.CatchUp == queravuev1.CatchUpPolicy_CATCH_UP_POLICY_RUN_ONCE && now.Sub(due[latest].at) <= policy.CatchUpWindow
	for i, f := range due {
		if i == latest && runLatest {
			s.fire(ctx, job, f.trigger, f.at, queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_CATCH_UP, now)
			continue
		}
		s.recordMissed(ctx, job, f, now)
	}
}

func (s *Scheduler) retireOnceTriggers(job *queravuev1.Job, due []missedFire) {
	fired := map[string]bool{}
	for _, f := range due {
		if f.trigger.Schedule.Kind() == schedule.KindOnce {
			fired[f.trigger.Def.GetId()] = true
		}
	}
	if len(fired) == 0 {
		return
	}
	_, err := s.cfg.Jobs.Mutate(job.GetId(), func(j *queravuev1.Job) error {
		for _, t := range j.GetTriggers() {
			if fired[t.GetId()] {
				t.Enabled = false
			}
		}
		return nil
	})
	if err != nil {
		s.cfg.Logger.Warn("tasks: disable once trigger", "job", job.GetId(), "err", err)
	}
}

func (s *Scheduler) newRun(job *queravuev1.Job, trigger queravuev1.RunTriggerKind, scheduled time.Time) Run {
	return Run{
		ID: uuid.NewString(), JobID: job.GetId(), JobName: job.GetName(), Kind: KindOf(job.GetKind()),
		Status: StatusQueued, Trigger: trigger, ScheduledAt: scheduled,
	}
}

func (s *Scheduler) recordMissed(ctx context.Context, job *queravuev1.Job, f missedFire, now time.Time) {
	run := s.newRun(job, RunTriggerKindOf(f.trigger.Schedule), f.at)
	run.Status, run.FinishedAt = StatusMissed, now
	run.Reason = "Queravue was not running or the computer was asleep at this time"
	run.FireKey = FireKey(job.GetId(), f.trigger.Def.GetId(), f.at)
	inserted, err := s.cfg.Runs.InsertRun(ctx, run)
	if err != nil || !inserted {
		return
	}
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	s.notify(ctx, run)
}

func (s *Scheduler) fire(ctx context.Context, job *queravuev1.Job, t BuiltTrigger, at time.Time, kind queravuev1.RunTriggerKind, now time.Time) {
	run := s.newRun(job, kind, at)
	run.FireKey = FireKey(job.GetId(), t.Def.GetId(), at)
	s.mu.Lock()
	skip := s.admitLocked(job)
	if skip != "" {
		s.mu.Unlock()
		run.Status, run.FinishedAt, run.Reason = StatusSkipped, now, skip
		inserted, err := s.cfg.Runs.InsertRun(ctx, run)
		if err != nil {
			s.cfg.Logger.Warn("tasks: record fire", "job", job.GetId(), "err", err)
			return
		}
		if inserted {
			s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
		}
		return
	}
	inserted, err := s.cfg.Runs.InsertRun(ctx, run)
	if err != nil {
		s.cfg.Logger.Warn("tasks: record fire", "job", job.GetId(), "err", err)
	}
	if err == nil && inserted {
		s.queue = append(s.queue, &queuedRun{run: run, enqueuedAt: now})
	}
	s.mu.Unlock()
	if err == nil && inserted {
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	}
}

// admitLocked applies the overlap policy and the queue cap; it returns the
// reason a fire is SKIPPED, or "" when it may queue.
func (s *Scheduler) admitLocked(job *queravuev1.Job) string {
	policy := PolicyOf(job.GetPolicy())
	busy, waiting := false, false
	if _, ok := s.runningOfJobLocked(job.GetId()); ok {
		busy = true
	}
	for _, q := range s.queue {
		if q.run.JobID != job.GetId() {
			continue
		}
		busy = true
		waiting = waiting || q.notBefore.IsZero()
	}
	switch {
	case busy && policy.Overlap != queravuev1.OverlapPolicy_OVERLAP_POLICY_QUEUE:
		return "a previous run of this job is still active"
	case waiting:
		return "a run of this job is already waiting"
	case len(s.queue) >= QueueCap:
		return "the run queue is full"
	}
	return ""
}

func (s *Scheduler) runningOfJobLocked(jobID string) (*activeRun, bool) {
	for _, ar := range s.running {
		if ar.run.JobID == jobID {
			return ar, true
		}
	}
	return nil, false
}

// RunNow queues a manual run of a job.
func (s *Scheduler) RunNow(ctx context.Context, jobID string) (string, error) {
	job, ok := s.cfg.Jobs.Get(jobID)
	if !ok {
		return "", ErrJobNotFound
	}
	if job.GetDefinitionError() != nil {
		return "", ErrJobInvalid
	}
	now := s.now()
	run := s.newRun(job, queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_MANUAL, now)
	s.mu.Lock()
	if skip := s.admitLocked(job); skip != "" {
		s.mu.Unlock()
		return "", ErrJobBusy
	}
	if _, err := s.cfg.Runs.InsertRun(ctx, run); err != nil {
		s.mu.Unlock()
		return "", err
	}
	s.queue = append(s.queue, &queuedRun{run: run, enqueuedAt: now})
	s.mu.Unlock()
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	s.dispatch(s.baseCtx)
	return run.ID, nil
}

func (s *Scheduler) expireQueue(ctx context.Context, now time.Time) {
	var expired []Run
	s.mu.Lock()
	kept := s.queue[:0]
	for _, q := range s.queue {
		if q.notBefore.IsZero() && now.Sub(q.enqueuedAt) > s.cfg.QueueWait {
			q.run.Status, q.run.FinishedAt = StatusSkipped, now
			q.run.Reason = fmt.Sprintf("waited %s for a free slot", s.cfg.QueueWait)
			expired = append(expired, q.run)
			continue
		}
		kept = append(kept, q)
	}
	s.queue = kept
	s.mu.Unlock()
	for _, run := range expired {
		_ = s.cfg.Runs.UpdateRun(ctx, run)
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	}
}

type startedRun struct {
	ar  *activeRun
	job *queravuev1.Job
}

// dispatch starts queued runs while the global and per-connection limits allow.
func (s *Scheduler) dispatch(ctx context.Context) {
	if s.baseCtx.Err() != nil {
		return
	}
	now := s.now()
	var canceled []Run
	var started []startedRun
	s.mu.Lock()
	for i := 0; i < len(s.queue) && len(s.running) < s.cfg.MaxConcurrent; {
		q := s.queue[i]
		if !q.notBefore.IsZero() && now.Before(q.notBefore) {
			i++
			continue
		}
		job, ok := s.cfg.Jobs.Get(q.run.JobID)
		if !ok {
			s.queue = append(s.queue[:i], s.queue[i+1:]...)
			run := q.run
			run.Status, run.FinishedAt, run.Reason = StatusCanceled, now, "the job was deleted"
			canceled = append(canceled, run)
			continue
		}
		if _, busy := s.runningOfJobLocked(q.run.JobID); busy || s.connectionBusyLocked(job) || s.queuedAheadLocked(i) {
			i++
			continue
		}
		s.queue = append(s.queue[:i], s.queue[i+1:]...)
		started = append(started, startedRun{ar: s.claimLocked(job, q.run, now), job: job})
	}
	s.mu.Unlock()
	for _, run := range canceled {
		_ = s.cfg.Runs.UpdateRun(ctx, run)
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
		if logger, ok := s.cfg.Logs.Active(run.ID); ok {
			logger.Close()
		}
	}
	for _, st := range started {
		s.launch(ctx, st.ar, st.job)
	}
}

func (s *Scheduler) queuedAheadLocked(index int) bool {
	for _, earlier := range s.queue[:index] {
		if earlier.run.JobID == s.queue[index].run.JobID {
			return true
		}
	}
	return false
}

func (s *Scheduler) connectionBusyLocked(job *queravuev1.Job) bool {
	if job.GetConnectionId() == "" {
		return false
	}
	_, busy := s.connBusy[job.GetConnectionId()]
	return busy
}

func (s *Scheduler) claimLocked(job *queravuev1.Job, run Run, now time.Time) *activeRun {
	runCtx, cancel := context.WithCancel(s.baseCtx)
	run.Status, run.Reason = StatusRunning, ""
	run.Attempt++
	if run.StartedAt.IsZero() {
		run.StartedAt = now
	}
	ar := &activeRun{run: run, ctx: runCtx, cancel: cancel}
	s.running[run.ID] = ar
	if job.GetConnectionId() != "" {
		s.connBusy[job.GetConnectionId()] = run.ID
	}
	s.wg.Add(1)
	return ar
}

func (s *Scheduler) launch(ctx context.Context, ar *activeRun, job *queravuev1.Job) {
	if err := s.cfg.Runs.UpdateRun(ctx, ar.run); err != nil {
		s.cfg.Logger.Warn("tasks: mark run running", "run", ar.run.ID, "err", err)
	}
	s.cfg.Events.publish(Change{RunChanged: RunProto(ar.run)})
	go func() {
		defer s.wg.Done()
		defer func() {
			if r := recover(); r != nil {
				s.cfg.Logger.Error("tasks: execute panicked", "run", ar.run.ID, "job", ar.run.JobID, "panic", fmt.Sprint(r))
				s.release(ar)
				if logger, ok := s.cfg.Logs.Active(ar.run.ID); ok {
					logger.Close()
				}
				s.Kick()
			}
		}()
		s.execute(ar, job)
	}()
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
			s.mu.Unlock()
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

type outcome struct {
	result RunResult
	err    error
}

func (s *Scheduler) execute(ar *activeRun, job *queravuev1.Job) {
	logger := s.cfg.Logs.Open(ar.run.ID)
	logger.Log(LevelInfo, fmt.Sprintf("attempt %d started", ar.run.Attempt))
	out, abandoned := s.runAttempt(ar, job, logger)
	s.finishAttempt(ar, job, logger, out, abandoned)
}

func (s *Scheduler) runAttempt(ar *activeRun, job *queravuev1.Job, logger *RunLogger) (outcome, bool) {
	runner, ok := s.cfg.Registry.Runner(KindOf(job.GetKind()))
	if !ok {
		return outcome{err: &RunError{Kind: ErrorUnsupportedKind, Message: "this Queravue cannot run " + string(KindOf(job.GetKind())) + " jobs"}}, false
	}
	done := make(chan outcome, 1)
	env := &RunEnv{RunID: ar.run.ID, Attempt: ar.run.Attempt, Log: logger, Clock: s.cfg.Clock, Outputs: runOutputs{s.cfg.Runs}}
	go func() {
		defer func() {
			if r := recover(); r != nil {
				s.cfg.Logger.Error("tasks: runner panicked", "run", ar.run.ID, "kind", string(ar.run.Kind), "panic", fmt.Sprint(r))
				done <- outcome{err: &RunError{Kind: ErrorInternal, Message: "the runner failed unexpectedly"}}
			}
		}()
		result, err := runner.Run(ar.ctx, RunnerJob(job), env)
		done <- outcome{result: result, err: err}
	}()
	timeout := s.cfg.Clock.NewTimer(PolicyOf(job.GetPolicy()).Timeout)
	defer timeout.Stop()
	select {
	case out := <-done:
		return out, false
	case <-timeout.C():
		s.mu.Lock()
		ar.timedOut = true
		s.mu.Unlock()
		ar.cancel()
	case <-ar.ctx.Done():
	}
	abandon := s.cfg.Clock.NewTimer(s.cfg.AbandonAfter)
	defer abandon.Stop()
	select {
	case out := <-done:
		return out, false
	case <-abandon.C():
		s.markAbandoned(ar, logger)
		return <-done, true
	}
}

func (s *Scheduler) markAbandoned(ar *activeRun, logger *RunLogger) {
	logger.Log(LevelError, fmt.Sprintf("the run did not stop %s after cancel or timeout; it is abandoned and its slot stays held", s.cfg.AbandonAfter))
	s.cfg.Logger.Error("tasks: run abandoned", "run", ar.run.ID, "job", ar.run.JobID)
	s.mu.Lock()
	ar.abandoned = true
	ar.run.Status, ar.run.FinishedAt = StatusAbandoned, s.now()
	ar.run.ErrorKind, ar.run.ErrorMessage = ErrorInternal, "the runner did not stop after cancel or timeout"
	run := ar.run
	s.mu.Unlock()
	_ = s.cfg.Runs.UpdateRun(context.Background(), run)
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	s.notify(context.Background(), run)
}

type verdict struct {
	status  Status
	kind    ErrorKind
	message string
	reason  string
	retry   bool
}

func (s *Scheduler) classify(ar *activeRun, out outcome) verdict {
	var runErr *RunError
	switch {
	case out.err == nil && out.result.SkipReason != "":
		return verdict{status: StatusSkipped, reason: out.result.SkipReason}
	case out.err == nil:
		return verdict{status: StatusSucceeded}
	case ar.shutdown:
		return verdict{status: StatusInterrupted, reason: "the core stopped while this run was running"}
	case ar.cancelReq:
		return verdict{status: StatusCanceled, kind: ErrorCanceled, message: "the run was canceled"}
	case ar.timedOut:
		return verdict{status: StatusTimedOut, kind: ErrorTimeout, message: "the run exceeded its timeout"}
	case !errors.As(out.err, &runErr):
		return verdict{status: StatusFailed, kind: ErrorInternal, message: "the runner returned an unclassified error"}
	case runErr.Kind == ErrorCanceled:
		return verdict{status: StatusCanceled, kind: ErrorCanceled, message: redact.Secrets(runErr.Message)}
	}
	return verdict{status: StatusFailed, kind: runErr.Kind, message: redact.Secrets(runErr.Message), retry: Retryable(runErr.Kind)}
}

func (s *Scheduler) finishAttempt(ar *activeRun, job *queravuev1.Job, logger *RunLogger, out outcome, abandoned bool) {
	if abandoned {
		s.release(ar)
		logger.Close()
		s.dispatch(s.baseCtx)
		return
	}
	s.mu.Lock()
	v := s.classify(ar, out)
	policy := PolicyOf(job.GetPolicy())
	now := s.now()
	if v.retry && ar.run.Attempt < policy.MaxAttempts {
		run := ar.run
		s.mu.Unlock()
		s.scheduleRetry(ar, run, v, policy, now, logger)
		return
	}
	run := ar.run
	run.Status, run.FinishedAt, run.ErrorKind, run.ErrorMessage, run.Reason = v.status, now, v.kind, v.message, v.reason
	if v.status == StatusSucceeded || out.result.Summary != (RunSummary{}) {
		run.Summary = out.result.Summary
	}
	s.mu.Unlock()
	run.Reason = s.recordAuthOutcome(job, run)
	if v.message != "" {
		logger.Log(LevelError, fmt.Sprintf("run ended %s: %s", v.status, v.message))
	} else {
		logger.Log(LevelInfo, "run ended "+string(v.status))
	}
	logger.Close()
	if err := s.cfg.Runs.UpdateRun(context.Background(), run); err != nil {
		s.cfg.Logger.Warn("tasks: store run result", "run", run.ID, "err", err)
	}
	s.release(ar)
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	s.notify(context.Background(), run)
	if s.shouldPrune(now) {
		if _, err := s.cfg.Runs.Prune(context.Background(), s.cfg.Retention, now); err != nil {
			s.cfg.Logger.Warn("tasks: prune runs", "err", err)
		}
	}
	s.dispatch(s.baseCtx)
}

func (s *Scheduler) scheduleRetry(ar *activeRun, run Run, v verdict, policy EffectivePolicy, now time.Time, logger *RunLogger) {
	delay := policy.RetryDelay(run.Attempt+1, s.cfg.Jitter())
	run.Status, run.ErrorKind, run.ErrorMessage = StatusQueued, v.kind, v.message
	run.Reason = fmt.Sprintf("attempt %d failed (%s); retrying in %s", run.Attempt, v.kind, delay.Round(time.Second))
	logger.Log(LevelWarn, run.Reason)
	_ = s.cfg.Runs.UpdateRun(context.Background(), run)

	s.mu.Lock()
	shutdown, canceled := ar.shutdown, ar.cancelReq
	delete(s.running, ar.run.ID)
	s.releaseConnectionLocked(ar.run)
	if !shutdown && !canceled {
		s.queue = append(s.queue, &queuedRun{run: run, enqueuedAt: now, notBefore: now.Add(delay)})
	}
	s.mu.Unlock()
	ar.cancel()

	if shutdown || canceled {
		logger.Close()
		if shutdown {
			run.Status, run.FinishedAt, run.Reason = StatusInterrupted, s.now(), "the core stopped while this run waited to retry"
			run.ErrorKind, run.ErrorMessage = "", ""
		} else {
			run.Status, run.FinishedAt, run.Reason = StatusCanceled, s.now(), "canceled before it started"
			run.ErrorKind, run.ErrorMessage = ErrorCanceled, "the run was canceled"
		}
		_ = s.cfg.Runs.UpdateRun(context.Background(), run)
		s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
		if shutdown {
			s.notify(context.Background(), run)
		}
		return
	}
	s.cfg.Events.publish(Change{RunChanged: RunProto(run)})
	s.dispatch(s.baseCtx)
}

func (s *Scheduler) shouldPrune(now time.Time) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.runsSincePrune++
	if !s.lastPrune.IsZero() && now.Sub(s.lastPrune) < pruneMinInterval && s.runsSincePrune < pruneEveryRuns {
		return false
	}
	s.lastPrune = now
	s.runsSincePrune = 0
	return true
}

func (s *Scheduler) release(ar *activeRun) {
	ar.cancel()
	s.mu.Lock()
	defer s.mu.Unlock()
	delete(s.running, ar.run.ID)
	s.releaseConnectionLocked(ar.run)
}

func (s *Scheduler) releaseConnectionLocked(run Run) {
	for conn, id := range s.connBusy {
		if id == run.ID {
			delete(s.connBusy, conn)
		}
	}
}

// recordAuthOutcome counts consecutive AUTH failures and pauses the job at the
// threshold; it returns the run's reason.
func (s *Scheduler) recordAuthOutcome(job *queravuev1.Job, run Run) string {
	s.tickMu.Lock()
	defer s.tickMu.Unlock()
	ctx := context.Background()
	st, _ := s.stateOf(ctx, job, s.now())
	switch {
	case run.ErrorKind == ErrorAuth:
		st.AuthFailures++
	case run.Status == StatusCanceled || run.Status == StatusInterrupted:
		return run.Reason
	default:
		st.AuthFailures = 0
	}
	paused := st.AuthFailures >= AuthPauseThreshold
	if paused {
		st.AuthFailures = 0
		_, err := s.cfg.Jobs.Mutate(job.GetId(), func(j *queravuev1.Job) error { j.Enabled = false; return nil })
		if err != nil {
			s.cfg.Logger.Warn("tasks: pause job", "job", job.GetId(), "err", err)
		}
	}
	s.persistState(ctx, job.GetId(), st, s.now(), true)
	if paused {
		return fmt.Sprintf("the job was paused after %d consecutive authentication failures", AuthPauseThreshold)
	}
	return run.Reason
}

func (s *Scheduler) notify(ctx context.Context, run Run) {
	if s.cfg.Sink == nil {
		return
	}
	event, ok := notificationEvent(run.Status)
	if !ok {
		return
	}
	job, found := s.cfg.Jobs.Get(run.JobID)
	if !found {
		return
	}
	n := Notification{
		DeliveryID: uuid.NewString(), Event: event, JobID: run.JobID, JobName: run.JobName, JobKind: run.Kind,
		RunID: run.ID, Status: run.Status, Attempt: run.Attempt, ErrorKind: run.ErrorKind, Summary: run.Summary,
		ErrorMessage: run.ErrorMessage, Trigger: run.Trigger, ScheduledAt: run.ScheduledAt, StartedAt: run.StartedAt, FinishedAt: run.FinishedAt,
	}
	if !run.StartedAt.IsZero() && !run.FinishedAt.IsZero() {
		n.Duration = run.FinishedAt.Sub(run.StartedAt)
	}
	s.cfg.Sink.Emit(ctx, job, n)
}

func notificationEvent(status Status) (Event, bool) {
	switch status {
	case StatusSucceeded:
		return EventSuccess, true
	case StatusFailed, StatusTimedOut, StatusInterrupted, StatusAbandoned:
		return EventFailure, true
	case StatusMissed:
		return EventMissed, true
	}
	return "", false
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
	s.mu.Unlock()
	s.baseCancel()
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
