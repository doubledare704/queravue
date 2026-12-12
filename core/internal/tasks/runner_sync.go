package tasks

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"sync"
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	"google.golang.org/protobuf/proto"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/syncmongo"
	"github.com/doubledare704/queravue/core/internal/syncpg"
)

type syncRunner struct {
	connections *connections.Service
	runs        *RunStore
	mu          sync.Mutex
	active      map[string]*syncProgress
}

func newSyncRunner(d RunnerDeps) *syncRunner {
	return &syncRunner{connections: d.Connections, active: make(map[string]*syncProgress)}
}
func (r *syncRunner) Kind() Kind { return KindSync }

func syncSpecHash(spec *v1.SyncSpec) string {
	payload, _ := (proto.MarshalOptions{Deterministic: true}).Marshal(spec)
	return HashText(string(payload))
}
func checkpointHash(spec *v1.SyncSpec) string {
	identity := proto.Clone(spec).(*v1.SyncSpec)
	identity.RetainedBytesLimit = 0
	identity.AllowUnboundedWal = false
	identity.LagLimitSeconds = 0
	return syncSpecHash(identity)
}

const (
	defaultSyncLagLimit = 30 * time.Minute
	minSyncLagLimit     = time.Minute
	maxSyncLagLimit     = 24 * time.Hour
)

func syncLagLimit(spec *v1.SyncSpec) time.Duration {
	if seconds := spec.GetLagLimitSeconds(); seconds > 0 {
		return time.Duration(seconds) * time.Second
	}
	return defaultSyncLagLimit
}

func validateSyncLagLimit(spec *v1.SyncSpec) error {
	if limit := syncLagLimit(spec); limit < minSyncLagLimit || limit > maxSyncLagLimit {
		return &RunError{Kind: ErrorMapping, Message: "set the lag limit between 1 minute and 24 hours"}
	}
	return nil
}

func (r *syncRunner) Validate(ctx context.Context, job Job) error {
	spec, _ := job.Spec.(*v1.SyncSpec)
	if spec.GetSourceConnectionId() == "" || spec.GetTargetConnectionId() == "" || spec.GetSourceConnectionId() == spec.GetTargetConnectionId() {
		return &RunError{Kind: ErrorMapping, Message: "choose distinct source and target connections"}
	}
	if len(spec.GetTables()) == 0 || len(spec.GetTables()) > 200 {
		return &RunError{Kind: ErrorMapping, Message: "select between 1 and 200 table pairs"}
	}
	if spec.GetSourceHandle() != "" {
		return &RunError{Kind: ErrorMapping, Message: "the replication handle belongs to core"}
	}
	if err := validateSyncLagLimit(spec); err != nil {
		return err
	}
	switch spec.GetInitialCopy() {
	case v1.InitialCopyMode_INITIAL_COPY_MODE_UNSPECIFIED, v1.InitialCopyMode_INITIAL_COPY_MODE_COPY, v1.InitialCopyMode_INITIAL_COPY_MODE_RECONCILE, v1.InitialCopyMode_INITIAL_COPY_MODE_SKIP:
	default:
		return &RunError{Kind: ErrorMapping, Message: "unknown initial copy mode"}
	}
	sources := make(map[[3]string]bool)
	targets := make(map[[3]string]bool)
	for _, p := range spec.GetTables() {
		src, dst := p.GetSource(), p.GetTarget()
		if dst.GetTable() == "" {
			dst = src
		}
		a, b := [3]string{src.GetDatabase(), src.GetSchema(), src.GetTable()}, [3]string{dst.GetDatabase(), dst.GetSchema(), dst.GetTable()}
		if src.GetTable() == "" || sources[a] || targets[b] {
			return &RunError{Kind: ErrorMapping, Message: "each pair needs a distinct source and target table"}
		}
		sources[a], targets[b] = true, true
	}
	_, _, err := r.endpoints(ctx, spec)
	return err
}

func (r *syncRunner) endpoints(ctx context.Context, spec *v1.SyncSpec) (connections.Connection, connections.Connection, error) {
	src, err := r.connections.Get(ctx, spec.GetSourceConnectionId())
	if err != nil {
		return src, connections.Connection{}, &RunError{Kind: ErrorMapping, Message: "source connection unavailable"}
	}
	dst, err := r.connections.Get(ctx, spec.GetTargetConnectionId())
	if err != nil {
		return src, dst, &RunError{Kind: ErrorMapping, Message: "target connection unavailable"}
	}
	if src.EngineID != dst.EngineID || (src.EngineID != "postgres" && src.EngineID != "mongodb") {
		return src, dst, &RunError{Kind: ErrorUnsupported, Message: "sync requires two PostgreSQL or two MongoDB connections"}
	}
	return src, dst, nil
}

func (r *syncRunner) Assess(ctx context.Context, job *v1.Job) (Assessment, error) {
	spec := job.GetSync()
	src, _, err := r.endpoints(ctx, spec)
	if err != nil {
		return Assessment{}, err
	}
	effects := []string{"open a MongoDB change stream", "apply changes to the target"}
	if src.EngineID == "postgres" {
		effects[0] = "create and retain a PostgreSQL publication and logical slot"
	}
	return Assessment{ContentHash: syncSpecHash(spec), NeedsConfirmation: true, Classes: []string{ClassWrite}, Effects: effects}, nil
}

func (r *syncRunner) Run(ctx context.Context, job Job, env *RunEnv) (result RunResult, err error) {
	if err = r.Validate(ctx, job); err != nil {
		return result, err
	}
	spec := job.Spec.(*v1.SyncSpec)
	src, _, err := r.endpoints(ctx, spec)
	if err != nil {
		return result, err
	}
	if job.Pin.GetContentHash() != syncSpecHash(spec) {
		return result, &RunError{Kind: ErrorConfirmationRequired, Message: "confirm the sync preflight and save or enable the job again"}
	}
	progress := &syncProgress{status: &v1.GetSyncStatusResponse{Phase: v1.SyncPhase_SYNC_PHASE_PREFLIGHT}}
	r.mu.Lock()
	r.active[job.ID] = progress
	r.mu.Unlock()
	defer func() {
		r.mu.Lock()
		delete(r.active, job.ID)
		r.mu.Unlock()
		result.Summary = RunSummary{Rows: progress.applied + progress.status.GetCopiedRows(), RowsSkipped: progress.status.GetSkippedDeletes()}
		env.Log.Log(LevelInfo, fmt.Sprintf("sync stopped with %d rows written and %d deletes skipped", result.Summary.Rows, result.Summary.RowsSkipped))
		if err != nil {
			err = syncRunError(ctx, err)
		}
	}()
	cp := r.runs.Checkpoints(job.ID, checkpointHash(spec))
	start, at, err := cp.Read(ctx)
	if err != nil {
		return result, err
	}
	if start != "" {
		progress.committed(start, at)
	}
	wal := spec.GetRetainedBytesLimit()
	if wal == 0 {
		wal = 1 << 30
	}
	if src.EngineID == "postgres" {
		retained, probeErr := r.probeOwnedSlot(ctx, job.ID)
		if probeErr != nil && (start != "" || !errors.Is(probeErr, changesource.ErrRecopyRequired)) {
			return result, probeErr
		}
		if err := progress.sample(time.Now(), retained, wal, 0); err != nil {
			return result, err
		}
	}
	connectCtx, stopConnect := context.WithTimeout(ctx, connections.DefaultTestTimeout)
	sess, sourceSpec, err := r.open(connectCtx, job.ID, src.EngineID, spec)
	stopConnect()
	if err != nil {
		return result, err
	}
	defer func() {
		cleanup, stop := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
		defer stop()
		_ = sess.Close(cleanup)
	}()
	report, err := sess.Preflight(ctx, sourceSpec)
	if err != nil {
		return result, err
	}
	for _, c := range report.Checks {
		if c.Failed {
			if c.Name == "reconcile_version" {
				return result, &AttentionError{Reason: c.Name, Message: c.Message + " " + c.Fix}
			}
			return result, &AttentionError{Message: "source preflight failed; run preflight for the required fix"}
		}
	}
	fresh := start == ""
	if fresh && src.EngineID == "postgres" && !spec.GetAllowUnboundedWal() && unboundedSlotWAL(report) {
		return result, &AttentionError{Reason: reasonUnboundedWAL, Message: "the source has no max_slot_wal_keep_size limit; set it on the source, or accept unlimited WAL in the job editor"}
	}
	var snapshot changesource.Snapshot
	if fresh {
		copyPosition, copyErr := cp.copyPosition(ctx)
		if copyErr != nil {
			return result, copyErr
		}
		if src.EngineID == "postgres" {
			if copyPosition != "" && spec.GetReplayDeletes() && spec.GetInitialCopy() != v1.InitialCopyMode_INITIAL_COPY_MODE_RECONCILE {
				return result, &AttentionError{Message: "the PostgreSQL initial copy was interrupted; drop the slot and re-copy in Reconcile mode"}
			}
			if err = r.runs.ClaimSyncSlot(ctx, job.ID, src.ID, sourceSpec.Handle); err != nil {
				return result, err
			}
		}
		if src.EngineID == "mongodb" {
			snapshot.Start = copyPosition
		}
		if snapshot.Start == "" {
			snapshot, err = sess.Snapshot(ctx, sourceSpec)
			if err != nil {
				return result, err
			}
			if copyPosition == "" && spec.GetInitialCopy() != v1.InitialCopyMode_INITIAL_COPY_MODE_SKIP {
				if err = cp.startCopy(ctx, snapshot.Start); err != nil {
					return result, err
				}
			}
		}
		start = snapshot.Start
	}
	copying := fresh && spec.GetInitialCopy() != v1.InitialCopyMode_INITIAL_COPY_MODE_SKIP
	if copying {
		progress.phase(v1.SyncPhase_SYNC_PHASE_COPYING)
	}
	pipe := syncPipeline{session: sess, spec: sourceSpec, store: cp, progress: progress, walLimit: wal, lagLimit: syncLagLimit(spec), guardInterval: time.Second}
	guarded, cancel := context.WithCancelCause(ctx)
	done := make(chan struct{})
	go pipe.monitor(guarded, cancel, done)
	defer func() {
		cause := context.Cause(guarded)
		cancel(nil)
		<-done
		if cause != nil {
			err = cause
		}
	}()
	if fresh {
		if copying {
			var copied uint64
			if pg, ok := sess.(*syncpg.Session); ok && spec.GetInitialCopy() == v1.InitialCopyMode_INITIAL_COPY_MODE_RECONCILE {
				copied, err = pg.Reconcile(guarded, snapshot, spec.GetReplayDeletes())
			} else {
				copied, err = sess.Copy(guarded, snapshot)
			}
			progress.mu.Lock()
			progress.status.CopiedRows = copied
			progress.mu.Unlock()
			if err != nil {
				return result, err
			}
		}
		now := time.Now()
		if err = cp.Save(guarded, start, now); err != nil {
			return result, err
		}
		progress.committed(start, now)
	}
	if err = sess.Acknowledge(guarded, sourceSpec, start); err != nil {
		return result, err
	}
	progress.phase(v1.SyncPhase_SYNC_PHASE_STREAMING)
	err = pipe.stream(guarded, start)
	if pg, ok := sess.(*syncpg.Session); ok {
		cleanup, stop := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
		seqErr := pg.AdvanceSequences(cleanup)
		stop()
		if seqErr != nil {
			env.Log.Log(LevelWarn, "target sequences could not be advanced")
		}
	}
	return result, err
}

func (r *syncRunner) probeOwnedSlot(ctx context.Context, jobID string) (uint64, error) {
	sourceID, handle, err := r.runs.syncSlot(ctx, jobID)
	if err != nil || handle == "" {
		return 0, err
	}
	probe, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	return r.retainedOf(probe, sourceID, handle)
}

func (r *syncRunner) retainedOf(ctx context.Context, sourceID, handle string) (uint64, error) {
	source, err := logical.Open(ctx, r.connections, sourceID, nil, nil)
	if err != nil {
		return 0, err
	}
	defer func() { _ = source.Close(context.WithoutCancel(ctx)) }()
	return source.RetainedBytes(ctx, changesource.Spec{Handle: handle})
}

func (r *syncRunner) open(ctx context.Context, jobID, engineID string, spec *v1.SyncSpec) (syncSession, changesource.Spec, error) {
	if engineID == "mongodb" {
		s, err := syncmongo.Open(ctx, r.connections, spec)
		if err != nil {
			return nil, changesource.Spec{}, err
		}
		return s, s.Spec, nil
	}
	ss := changesource.Spec{Handle: logical.SlotName(jobID)}
	pairs := make([]syncpg.TablePair, 0, len(spec.GetTables()))
	for _, p := range spec.GetTables() {
		table := changesource.Table{Schema: p.GetSource().GetSchema(), Name: p.GetSource().GetTable()}
		ss.Tables = append(ss.Tables, table)
		pairs = append(pairs, syncpg.TablePair{
			Source:               table,
			Target:               changesource.Table{Schema: p.GetTarget().GetSchema(), Name: p.GetTarget().GetTable()},
			SourceDatabase:       p.GetSource().GetDatabase(),
			TargetDatabase:       p.GetTarget().GetDatabase(),
			KeyColumns:           p.GetKeyColumns(),
			ColumnMap:            p.GetColumnMap(),
			IgnoredColumns:       p.GetIgnoredColumns(),
			IgnoredTargetColumns: p.GetIgnoredTargetColumns(),
		})
	}
	s, err := syncpg.OpenSession(ctx, r.connections, spec.GetSourceConnectionId(), spec.GetTargetConnectionId(), pairs, spec.GetReplayDeletes())
	return s, ss, err
}

const reasonUnboundedWAL = "unbounded_wal"

func unboundedSlotWAL(report changesource.Report) bool {
	for _, c := range report.Checks {
		if c.Name == "max_slot_wal_keep_size" && c.Warning {
			return true
		}
	}
	return false
}

func syncRunError(ctx context.Context, err error) error {
	var reason *AttentionError
	var pg *syncpg.NeedsAttentionError
	var mapping *syncpg.PreflightFailure
	var postgres *pgconn.PgError
	switch {
	case errors.As(err, &reason):
		return reason
	case errors.Is(err, changesource.ErrRecopyRequired):
		return &AttentionError{Reason: syncpg.CodeRecopyRequired, Message: "checkpoint unavailable or sync mapping changed; re-copy required"}
	case errors.Is(err, changesource.ErrSchemaDrift):
		return &AttentionError{Reason: syncpg.CodeSchemaDrift, Message: "source schema changed; run a schema diff and re-copy"}
	case errors.As(err, &pg) && pg.Code == syncpg.CodeUniqueViolationReplayOff:
		return &AttentionError{Reason: syncpg.CodeUniqueViolationReplayOff, Message: "unique constraint conflict; enable replay deletes or run a data diff with deletes"}
	case errors.As(err, &mapping), errors.As(err, &pg), errors.Is(err, logical.ErrTransactionTooLarge):
		return &AttentionError{Message: "sync mapping or transaction requires attention; run preflight"}
	case errors.As(err, &postgres) && strings.HasPrefix(postgres.Code, "23"):
		return &AttentionError{Message: "target constraint rejected a change; check the target schema and data"}
	}
	return classifyRunError(ctx, err, "sync")
}
