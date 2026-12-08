package api

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"google.golang.org/protobuf/proto"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/syncmongo"
	"github.com/doubledare704/queravue/core/internal/syncpg"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

// CapabilitySyncPG is reported by Hello when SyncService supports PostgreSQL sync.
const CapabilitySyncPG = "sync_pg"

// CapabilitySyncMongo gates MongoDB replication in clients.
const CapabilitySyncMongo = "sync_mongo"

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
func (s *SyncService) preflight(ctx context.Context, req *queravuev1.PreflightRequest) (*queravuev1.PreflightResponse, error) {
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
	if srcConn.EngineID == "mongodb" && dstConn.EngineID == "mongodb" {
		return s.mongoPreflight(ctx, req), nil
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
			Source:               changesource.Table{Schema: m.GetSource().GetSchema(), Name: m.GetSource().GetTable()},
			Target:               changesource.Table{Schema: m.GetTarget().GetSchema(), Name: m.GetTarget().GetTable()},
			SourceDatabase:       m.GetSource().GetDatabase(),
			TargetDatabase:       m.GetTarget().GetDatabase(),
			KeyColumns:           m.GetKeyColumns(),
			ColumnMap:            m.GetColumnMap(),
			IgnoredColumns:       m.GetIgnoredColumns(),
			IgnoredTargetColumns: m.GetIgnoredTargetColumns(),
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

func (s *SyncService) mongoPreflight(ctx context.Context, req *queravuev1.PreflightRequest) *queravuev1.PreflightResponse {
	spec := &queravuev1.SyncSpec{SourceConnectionId: req.GetSourceConnectionId(), TargetConnectionId: req.GetTargetConnectionId(), Tables: req.GetMapping()}
	if len(spec.Tables) == 0 {
		for _, table := range req.GetTables() {
			spec.Tables = append(spec.Tables, &queravuev1.TablePair{Source: table, Target: table})
		}
	}
	session, err := syncmongo.Open(ctx, s.conns, spec)
	if err != nil {
		return mongoPreflightError()
	}
	defer func() {
		cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
		defer cancel()
		_ = session.Close(cleanup)
	}()
	report, err := session.Preflight(ctx, session.Spec)
	if err != nil {
		return mongoPreflightError()
	}
	out := &queravuev1.PreflightResponse{WillCreate: report.WillCreate}
	for _, check := range report.Checks {
		severity := queravuev1.PreflightSeverity_PREFLIGHT_SEVERITY_OK
		switch {
		case check.Failed:
			severity = queravuev1.PreflightSeverity_PREFLIGHT_SEVERITY_FAILED
			out.Error = &queravuev1.CompareError{Kind: queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_PREFLIGHT_FAILED, Message: check.Message, Hint: check.Fix}
		case check.Warning:
			severity = queravuev1.PreflightSeverity_PREFLIGHT_SEVERITY_WARNING
		}
		out.Checks = append(out.Checks, &queravuev1.PreflightCheck{Name: check.Name, Severity: severity, Message: check.Message, Fix: check.Fix})
	}
	return out
}

func mongoPreflightError() *queravuev1.PreflightResponse {
	return &queravuev1.PreflightResponse{Error: &queravuev1.CompareError{Kind: queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_PREFLIGHT_FAILED, Message: "MongoDB preflight could not complete. Check the connections and collection mappings."}}
}

// GetSyncStatus streams changes in job status independently of task run logs.
func (s *SyncService) GetSyncStatus(req *queravuev1.GetSyncStatusRequest, stream queravuev1.SyncService_GetSyncStatusServer) error {
	if s.tasks == nil {
		return status.Error(codes.FailedPrecondition, "tasks unavailable")
	}
	ctx := stream.Context()
	ticker := time.NewTicker(time.Second)
	defer ticker.Stop()
	var last *queravuev1.GetSyncStatusResponse
	for {
		current, err := s.tasks.SyncStatus(ctx, req.GetJobId())
		if errors.Is(err, tasks.ErrJobNotFound) {
			return status.Error(codes.NotFound, "sync job not found")
		}
		if err != nil {
			return status.Error(codes.Internal, "could not read sync status")
		}
		if !proto.Equal(current, last) {
			if err = stream.Send(current); err != nil {
				return status.Convert(err).Err()
			}
			last = current
		}
		select {
		case <-ctx.Done():
			return status.FromContextError(ctx.Err()).Err()
		case <-ticker.C:
		}
	}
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

	if err := s.tasks.DropSyncSlot(ctx, req.GetJobId()); err != nil {
		switch {
		case errors.Is(err, tasks.ErrJobNotFound), errors.Is(err, tasks.ErrJobInvalid):
			return &queravuev1.DropSlotResponse{Error: &queravuev1.CompareError{
				Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID,
				Message: "job was not found or is not a sync job",
			}}, nil
		case errors.Is(err, tasks.ErrSlotCleanup):
			return &queravuev1.DropSlotResponse{Error: &queravuev1.CompareError{
				Kind:    queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_PREFLIGHT_FAILED,
				Message: "Could not confirm removal of the source slot and publication.",
				Hint:    "Retry cleanup or delete the job anyway. A leftover slot can retain WAL.",
			}}, nil
		default:
			return nil, status.Error(codes.FailedPrecondition, "could not stop the sync job and reset its checkpoint")
		}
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
