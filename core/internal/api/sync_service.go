package api

import (
	"context"
	"errors"
	"log/slog"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/syncpg"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

// CapabilitySyncPG is reported by Hello when SyncService supports PostgreSQL sync.
const CapabilitySyncPG = "sync_pg"

// SyncService implements queravuev1.SyncServiceServer.
type SyncService struct {
	queravuev1.UnimplementedSyncServiceServer
	conns *connections.Service
	tasks *tasks.Manager
	log   *slog.Logger
}

// NewSyncService constructs a SyncService.
func NewSyncService(conns *connections.Service, tasksMgr *tasks.Manager, log *slog.Logger) *SyncService {
	if log == nil {
		log = slog.Default()
	}
	return &SyncService{conns: conns, tasks: tasksMgr, log: log}
}

// Preflight checks source, target, and table mappings for a PostgreSQL sync job.
func (s *SyncService) Preflight(ctx context.Context, req *queravuev1.PreflightRequest) (*queravuev1.PreflightResponse, error) {
	if s.conns == nil {
		return nil, status.Error(codes.FailedPrecondition, "connection service is unavailable")
	}
	if req.GetSourceConnectionId() == "" || req.GetTargetConnectionId() == "" {
		return &queravuev1.PreflightResponse{
			Error: &queravuev1.CompareError{
				Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID,
				Message: "source_connection_id and target_connection_id are required",
			},
		}, nil
	}
	if len(req.GetTables()) == 0 && len(req.GetMapping()) == 0 {
		return &queravuev1.PreflightResponse{
			Error: &queravuev1.CompareError{
				Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID,
				Message: "at least one table is required",
			},
		}, nil
	}

	srcConn, err := s.conns.Get(ctx, req.GetSourceConnectionId())
	if err != nil {
		return &queravuev1.PreflightResponse{Error: compareErrFromConn(err, "source")}, nil
	}
	dstConn, err := s.conns.Get(ctx, req.GetTargetConnectionId())
	if err != nil {
		return &queravuev1.PreflightResponse{Error: compareErrFromConn(err, "target")}, nil
	}
	if srcConn.EngineID != "postgres" || dstConn.EngineID != "postgres" {
		return &queravuev1.PreflightResponse{
			Error: &queravuev1.CompareError{
				Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED,
				Message: "PostgreSQL real-time sync requires postgres source and target connections",
			},
		}, nil
	}

	tables := make([]changesource.Table, len(req.GetTables()))
	for i, t := range req.GetTables() {
		tables[i] = changesource.Table{Schema: t.GetSchema(), Name: t.GetTable()}
	}
	mapping := make([]syncpg.TablePair, len(req.GetMapping()))
	for i, m := range req.GetMapping() {
		mapping[i] = syncpg.TablePair{
			Source:         changesource.Table{Schema: m.GetSource().GetSchema(), Name: m.GetSource().GetTable()},
			Target:         changesource.Table{Schema: m.GetTarget().GetSchema(), Name: m.GetTarget().GetTable()},
			KeyColumns:     m.GetKeyColumns(),
			ColumnMap:      m.GetColumnMap(),
			IgnoredColumns: m.GetIgnoredColumns(),
		}
	}

	res, err := syncpg.Preflight(ctx, s.conns, syncpg.PreflightRequest{
		SourceConnID: req.GetSourceConnectionId(),
		TargetConnID: req.GetTargetConnectionId(),
		Tables:       tables,
		Mapping:      mapping,
		OwnedHandles: s.ownedSyncHandles(),
		JobID:        req.GetJobId(),
	}, s.log)
	if err != nil {
		return &queravuev1.PreflightResponse{Error: compareErrFromEngine(err)}, nil
	}

	out := &queravuev1.PreflightResponse{
		Checks:     make([]*queravuev1.PreflightCheck, len(res.Checks)),
		Orphans:    make([]*queravuev1.OrphanSlot, len(res.Orphans)),
		WillCreate: res.WillCreate,
	}
	for i, c := range res.Checks {
		sev := queravuev1.PreflightSeverity_PREFLIGHT_SEVERITY_OK
		switch {
		case c.Failed:
			sev = queravuev1.PreflightSeverity_PREFLIGHT_SEVERITY_FAILED
		case c.Warning:
			sev = queravuev1.PreflightSeverity_PREFLIGHT_SEVERITY_WARNING
		}
		out.Checks[i] = &queravuev1.PreflightCheck{
			Name:     c.Name,
			Severity: sev,
			Message:  c.Message,
			Fix:      c.Fix,
		}
	}
	for i, o := range res.Orphans {
		out.Orphans[i] = &queravuev1.OrphanSlot{
			Name:          o.Name,
			RetainedBytes: o.RetainedBytes,
		}
	}
	if res.Failure != nil {
		out.Error = &queravuev1.CompareError{
			Kind:    compareErrKind(res.Failure.Kind),
			Message: res.Failure.Message,
			Hint:    res.Failure.Hint,
		}
	}
	return out, nil
}

// GetSyncStatus is implemented with the SYNC runner in PR 7.
func (s *SyncService) GetSyncStatus(_ *queravuev1.GetSyncStatusRequest, _ queravuev1.SyncService_GetSyncStatusServer) error {
	return status.Error(codes.Unimplemented, "live sync status is not available yet")
}

// DropSlot drops the logical replication slot and publication of a sync job.
func (s *SyncService) DropSlot(ctx context.Context, req *queravuev1.DropSlotRequest) (*queravuev1.DropSlotResponse, error) {
	if s.conns == nil || s.tasks == nil {
		return nil, status.Error(codes.FailedPrecondition, "sync slot management requires connections and tasks")
	}
	if req.GetJobId() == "" {
		return &queravuev1.DropSlotResponse{
			Error: &queravuev1.CompareError{
				Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID,
				Message: "job_id is required",
			},
		}, nil
	}
	if !req.GetConfirmed() {
		return &queravuev1.DropSlotResponse{
			Error: &queravuev1.CompareError{
				Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED,
				Message: "dropping a replication slot requires confirmation",
				Hint:    "Confirm that you want to drop the slot and publication on the source.",
			},
		}, nil
	}

	job, ok := s.tasks.Jobs.Get(req.GetJobId())
	if !ok {
		return &queravuev1.DropSlotResponse{
			Error: &queravuev1.CompareError{
				Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID,
				Message: "job not found",
			},
		}, nil
	}
	spec := job.GetSync()
	if spec == nil || spec.GetSourceConnectionId() == "" {
		return &queravuev1.DropSlotResponse{
			Error: &queravuev1.CompareError{
				Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID,
				Message: "job is not a sync job",
			},
		}, nil
	}
	handle := spec.GetSourceHandle()
	if handle == "" {
		handle = logical.SlotName(job.GetId())
	}
	if err := syncpg.DropSlot(ctx, s.conns, spec.GetSourceConnectionId(), handle, s.log); err != nil {
		return &queravuev1.DropSlotResponse{Error: compareErrFromEngine(err)}, nil
	}
	return &queravuev1.DropSlotResponse{Dropped: true}, nil
}

func (s *SyncService) ownedSyncHandles() []string {
	if s.tasks == nil || s.tasks.Jobs == nil {
		return nil
	}
	jobs := s.tasks.Jobs.List()
	var handles []string
	for _, j := range jobs {
		spec := j.GetSync()
		if spec == nil {
			continue
		}
		if h := spec.GetSourceHandle(); h != "" {
			handles = append(handles, h)
		} else if j.GetId() != "" {
			handles = append(handles, logical.SlotName(j.GetId()))
		}
	}
	return handles
}

func compareErrKind(k syncpg.PreflightErrorKind) queravuev1.CompareErrorKind {
	switch k {
	case syncpg.ErrKindInvalid:
		return queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID
	case syncpg.ErrKindUnsupported:
		return queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED
	case syncpg.ErrKindKeyMissing:
		return queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_KEY_MISSING
	case syncpg.ErrKindTypesNotComparable:
		return queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_TYPES_NOT_COMPARABLE
	case syncpg.ErrKindUnmappedColumns:
		return queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_UNMAPPED_COLUMNS
	default:
		return queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_PREFLIGHT_FAILED
	}
}

func compareErrFromConn(err error, side string) *queravuev1.CompareError {
	if errors.Is(err, connections.ErrNotFound) {
		return &queravuev1.CompareError{
			Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID,
			Message: side + " connection was not found",
		}
	}
	return compareErrFromEngine(err)
}

func compareErrFromEngine(err error) *queravuev1.CompareError {
	var ee *engine.Error
	if errors.As(err, &ee) {
		return &queravuev1.CompareError{
			Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_PREFLIGHT_FAILED,
			Message: ee.Msg,
		}
	}
	return &queravuev1.CompareError{
		Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_PREFLIGHT_FAILED,
		Message: err.Error(),
	}
}
