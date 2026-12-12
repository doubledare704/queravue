package tasks

import (
	"context"
	"fmt"
	"log/slog"
	"path/filepath"
	"time"
)

// ManagerConfig locates the stores and tunes the scheduler.
type ManagerConfig struct {
	ConfigDir string
	StateDir  string
	Clock     Clock
	Runners   []Runner
	Sink      RunSink
	Logger    *slog.Logger
	Scheduler SchedulerConfig
	// OutputRoots defaults to a list stored in ConfigDir.
	OutputRoots  *OutputRoots
	DropSyncSlot func(context.Context, string, string) error
	// ReadSyncSlot returns the WAL a slot retains; it defaults to the sync runner's reader.
	ReadSyncSlot func(ctx context.Context, sourceID, handle string) (uint64, error)
	// SlotWatchInterval defaults to five minutes.
	SlotWatchInterval time.Duration
}

// Manager is the scheduler with its stores: what TaskService talks to.
type Manager struct {
	Jobs         *Jobs
	Runs         *RunStore
	Logs         *Logs
	Events       *Events
	Registry     Registry
	Scheduler    *Scheduler
	Clock        Clock
	OutputRoots  *OutputRoots
	dropSyncSlot func(context.Context, string, string) error

	readSyncSlot      func(context.Context, string, string) (uint64, error)
	sink              RunSink
	slots             slotReadings
	slotWatchInterval time.Duration
	stopSlotWatch     func()
}

// NewManager opens jobs/ under ConfigDir and tasks.db under StateDir.
func NewManager(cfg ManagerConfig) (*Manager, error) {
	if cfg.Clock == nil {
		cfg.Clock = SystemClock{}
	}
	events := NewEvents()
	registry := NewRegistry()
	for _, r := range cfg.Runners {
		if err := registry.Register(r); err != nil {
			return nil, err
		}
	}
	jobs, err := OpenJobs(filepath.Join(cfg.ConfigDir, "jobs"), cfg.Clock, events, cfg.Logger)
	if err != nil {
		return nil, err
	}
	runs, err := OpenRunStore(filepath.Join(cfg.StateDir, "tasks.db"), cfg.Logger)
	if err != nil {
		return nil, fmt.Errorf("open task store: %w", err)
	}
	if cfg.OutputRoots == nil {
		cfg.OutputRoots = NewOutputRoots(cfg.ConfigDir, "")
	}
	logs := NewLogs(runs, cfg.Clock, cfg.Logger)
	if runner, ok := registry.Runner(KindSync); ok {
		if sync, ok := runner.(*syncRunner); ok {
			sync.runs = runs
			if cfg.ReadSyncSlot == nil {
				cfg.ReadSyncSlot = sync.retainedOf
			}
		}
	}
	if cfg.SlotWatchInterval <= 0 {
		cfg.SlotWatchInterval = slotWatchInterval
	}
	sc := cfg.Scheduler
	sc.Jobs, sc.Runs, sc.Registry, sc.Logs, sc.Events, sc.Clock, sc.Sink, sc.Logger = jobs, runs, registry, logs, events, cfg.Clock, cfg.Sink, cfg.Logger
	return &Manager{
		Jobs: jobs, Runs: runs, Logs: logs, Events: events, Registry: registry, Clock: cfg.Clock, OutputRoots: cfg.OutputRoots,
		Scheduler: NewScheduler(sc), dropSyncSlot: cfg.DropSyncSlot,
		readSyncSlot: cfg.ReadSyncSlot, sink: cfg.Sink, slotWatchInterval: cfg.SlotWatchInterval,
	}, nil
}

// Start recovers interrupted runs, begins scheduling and watches the slots of stopped sync jobs.
func (m *Manager) Start(ctx context.Context) error {
	if err := m.Scheduler.Start(ctx); err != nil {
		return err
	}
	if m.stopSlotWatch == nil {
		m.startSlotWatch(ctx)
	}
	return nil
}

// Shutdown stops scheduling and closes the stores.
func (m *Manager) Shutdown(drain bool, wait time.Duration) {
	if m.stopSlotWatch != nil {
		m.stopSlotWatch()
	}
	m.Scheduler.Stop(drain, wait)
	_ = m.Runs.Close()
}

// DeleteJob cancels the job's active runs and removes its definition.
func (m *Manager) DeleteJob(ctx context.Context, id string) error {
	job, ok := m.Jobs.Get(id)
	if !ok {
		return ErrJobNotFound
	}
	if job.GetSync() != nil {
		return m.cleanupSync(ctx, id, true)
	}
	m.Scheduler.CancelJob(ctx, id)
	return m.Jobs.Delete(id)
}
