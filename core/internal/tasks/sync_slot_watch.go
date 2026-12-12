package tasks

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"sync"
	"time"

	"github.com/google/uuid"

	"github.com/doubledare704/queravue/core/internal/changesource"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const (
	slotWatchInterval   = 5 * time.Minute
	slotReadingTTL      = 30 * time.Second
	slotProbeTimeout    = 3 * time.Second
	slotReminderMinGap  = time.Hour
	slotReminderMaxGap  = 24 * time.Hour
	defaultRetainedWAL  = uint64(1 << 30)
	reasonRetainedLimit = "retained_wal_limit"
)

// slotReading is what a stopped job's PostgreSQL slot holds on the source.
type slotReading struct {
	holds    bool
	known    bool
	retained uint64
	readAt   time.Time
}

type slotReminder struct {
	at    time.Time
	bytes uint64
}

type slotReadings struct {
	mu   sync.Mutex
	byID map[string]slotReading
}

func (c *slotReadings) get(jobID string, now time.Time) (slotReading, bool) {
	c.mu.Lock()
	defer c.mu.Unlock()
	r, ok := c.byID[jobID]
	if !ok || now.Sub(r.readAt) >= slotReadingTTL || now.Before(r.readAt) {
		return slotReading{}, false
	}
	return r, true
}

func (c *slotReadings) put(jobID string, r slotReading) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.byID == nil {
		c.byID = make(map[string]slotReading)
	}
	c.byID[jobID] = r
}

func (c *slotReadings) forget(jobID string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	delete(c.byID, jobID)
}

func retainedLimitOf(spec *queravuev1.SyncSpec) uint64 {
	if limit := spec.GetRetainedBytesLimit(); limit > 0 {
		return limit
	}
	return defaultRetainedWAL
}

// slotReminderDue sends the first notice above the limit, then one each time the
// slot grows by another limit or a day passes, never more than once an hour.
func slotReminderDue(last slotReminder, now time.Time, retained, limit uint64) bool {
	if retained <= limit {
		return false
	}
	if last.at.IsZero() {
		return true
	}
	since := now.Sub(last.at)
	if since < slotReminderMinGap {
		return false
	}
	return since >= slotReminderMaxGap || retained >= last.bytes+limit
}

func (m *Manager) syncRunning(jobID string) bool {
	runner, _ := m.Registry.Runner(KindSync)
	r, ok := runner.(*syncRunner)
	if !ok {
		return false
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.active[jobID] != nil
}

// stoppedSlot reads the slot of a job that is not running; cached readings are
// reused unless fresh is set, so the 1 s status stream does not hit the source.
func (m *Manager) stoppedSlot(ctx context.Context, jobID string, fresh bool) (slotReading, error) {
	sourceID, handle, err := m.Runs.syncSlot(ctx, jobID)
	if err != nil || handle == "" {
		return slotReading{known: true}, err
	}
	now := m.Clock.Now()
	if !fresh {
		if cached, ok := m.slots.get(jobID, now); ok {
			return cached, nil
		}
	}
	reading := slotReading{holds: true, readAt: now}
	if m.readSyncSlot != nil {
		probe, cancel := context.WithTimeout(ctx, slotProbeTimeout)
		retained, err := m.readSyncSlot(probe, sourceID, handle)
		cancel()
		switch {
		case errors.Is(err, changesource.ErrRecopyRequired):
			reading.holds, reading.known = false, true
		case err == nil:
			reading.known, reading.retained = true, retained
		default:
			m.Runs.log.Debug("tasks: read stopped sync slot", "job", jobID, "err", err)
		}
	}
	m.slots.put(jobID, reading)
	return reading, nil
}

func (m *Manager) startSlotWatch(ctx context.Context) {
	ctx, cancel := context.WithCancel(ctx)
	done := make(chan struct{})
	m.stopSlotWatch = func() { cancel(); <-done }
	go func() {
		defer close(done)
		defer func() {
			if r := recover(); r != nil {
				slog.Error("tasks: stopped sync slot watch failed", "panic", r)
			}
		}()
		ticker := time.NewTicker(m.slotWatchInterval)
		defer ticker.Stop()
		for {
			m.RemindStoppedSlots(ctx)
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
			}
		}
	}()
}

// RemindStoppedSlots notifies about stopped PostgreSQL sync jobs whose slot
// keeps WAL above the job's limit.
func (m *Manager) RemindStoppedSlots(ctx context.Context) {
	for _, job := range m.Jobs.List() {
		if ctx.Err() != nil {
			return
		}
		spec := job.GetSync()
		if spec == nil || job.GetEnabled() || m.syncRunning(job.GetId()) {
			continue
		}
		if err := m.remindStoppedSlot(ctx, job, retainedLimitOf(spec)); err != nil {
			m.Runs.log.Warn("tasks: stopped sync slot reminder", "job", job.GetId(), "err", err)
		}
	}
}

func (m *Manager) remindStoppedSlot(ctx context.Context, job *queravuev1.Job, limit uint64) error {
	reading, err := m.stoppedSlot(ctx, job.GetId(), true)
	if err != nil || !reading.holds || !reading.known {
		return err
	}
	last, err := m.Runs.slotReminder(ctx, job.GetId(), job.GetVersion())
	if err != nil {
		return err
	}
	if last.at.IsZero() {
		if last, err = m.guardNotice(ctx, job.GetId(), limit); err != nil {
			return err
		}
	}
	now := m.Clock.Now()
	if !slotReminderDue(last, now, reading.retained, limit) {
		return nil
	}
	m.emitSlotReminder(ctx, job, reading.retained, now)
	return m.Runs.saveSlotReminder(ctx, job.GetId(), job.GetVersion(), now, reading.retained)
}

// guardNotice treats the guard's own stop notification as the first notice.
func (m *Manager) guardNotice(ctx context.Context, jobID string, limit uint64) (slotReminder, error) {
	runs, _, err := m.Runs.ListRuns(ctx, RunFilter{JobID: jobID, Limit: 1})
	if err != nil || len(runs) == 0 {
		return slotReminder{}, err
	}
	if runs[0].Status != StatusNeedsAttention || runs[0].Reason != reasonRetainedLimit {
		return slotReminder{}, nil
	}
	return slotReminder{at: runs[0].FinishedAt, bytes: limit}, nil
}

func (m *Manager) emitSlotReminder(ctx context.Context, job *queravuev1.Job, retained uint64, now time.Time) {
	if m.sink == nil {
		return
	}
	m.sink.Emit(ctx, job, Notification{
		DeliveryID: uuid.NewString(), Event: EventFailure, JobID: job.GetId(), JobName: job.GetName(), JobKind: KindSync,
		Status: StatusNeedsAttention, ErrorKind: ErrorConstraint, FinishedAt: now,
		Title:  job.GetName() + ": slot still holds WAL",
		Detail: fmt.Sprintf("The stopped sync keeps %s of WAL on the source; drop the slot or resume the job", walSize(retained)),
	})
}

func walSize(b uint64) string {
	const mib = 1 << 20
	if b >= 1<<30 {
		return fmt.Sprintf("%.1f GiB", float64(b)/(1<<30))
	}
	return fmt.Sprintf("%.1f MiB", float64(b)/mib)
}
