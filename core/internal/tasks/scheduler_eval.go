package tasks

import (
	"context"
	"sort"
	"time"

	"google.golang.org/protobuf/proto"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks/schedule"
)

const (
	maxRecordedMisses  = 1000
	maxFireScan        = 100000
	stateFlushInterval = 5 * time.Minute
)

type missedFire struct {
	trigger BuiltTrigger
	at      time.Time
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
		if job.GetSync() != nil || !job.GetEnabled() || job.GetDefinitionError() != nil {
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
	if job.GetSync() != nil {
		s.evaluateContinuous(ctx, job)
		return
	}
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
