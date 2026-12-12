package api

import (
	"context"
	"errors"
	"slices"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/connections"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/syncpg"
)

// Preflight checks readiness and includes slots recorded while the source was unreachable.
func (s *SyncService) Preflight(ctx context.Context, req *queravuev1.PreflightRequest) (*queravuev1.PreflightResponse, error) {
	if s.tasks == nil || req.GetSourceConnectionId() == "" {
		return s.preflight(ctx, req)
	}
	sourceID := req.GetSourceConnectionId()
	recorded, err := s.tasks.Runs.ListOrphans(ctx, sourceID)
	if err != nil {
		return nil, status.Error(codes.Internal, "could not read recorded replication slots")
	}
	response, err := s.preflight(ctx, req)
	if err != nil {
		return nil, err
	}
	// A saved connection ID can now point at a different PostgreSQL database or host.
	for _, name := range recorded {
		if slices.ContainsFunc(response.GetOrphans(), func(slot *queravuev1.OrphanSlot) bool { return slot.GetName() == name }) {
			continue
		}
		response.Orphans = append(response.Orphans, &queravuev1.OrphanSlot{Name: name})
	}
	return response, nil
}

// DropOrphan drops a queravue_* slot and publication that no job owns, after confirmation.
func (s *SyncService) DropOrphan(ctx context.Context, req *queravuev1.DropOrphanRequest) (*queravuev1.DropOrphanResponse, error) {
	if s.conns == nil || s.tasks == nil {
		return nil, status.Error(codes.FailedPrecondition, "sync slot management requires connections and tasks")
	}
	if req.GetSourceConnectionId() == "" || req.GetName() == "" {
		return &queravuev1.DropOrphanResponse{Error: &queravuev1.CompareError{
			Kind: queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, Message: "source_connection_id and name are required"}}, nil
	}
	result, err := syncpg.DropOrphan(ctx, s.conns, syncpg.OrphanDrop{
		SourceConnID: req.GetSourceConnectionId(), Name: req.GetName(), Owned: s.ownedSyncHandles(),
		Confirmed: req.GetConfirmed(), ProductionConfirmed: req.GetProductionConfirmed(),
		SourceRevision: req.GetSourceRevision(), ForgetMissing: req.GetForgetMissing(),
	}, s.log)
	out := &queravuev1.DropOrphanResponse{RetainedBytes: result.State.RetainedBytes, Production: result.Production,
		SourceRevision: result.SourceRevision, Missing: result.Missing}
	if err != nil {
		out.Error = orphanDropError(err)
		return out, nil
	}
	switch {
	case result.Missing && !result.Forget:
		return out, nil
	case result.NeedsConfirmation:
		out.Error = &queravuev1.CompareError{Kind: queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED,
			Message: "dropping an orphan slot requires confirmation",
			Hint:    "No job here owns this slot. If another Queravue uses the same source, the slot may be its own."}
		return out, nil
	case result.SourceChanged:
		out.Error = &queravuev1.CompareError{Kind: queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_CONFLICT,
			Message: "the source connection changed after the confirmation",
			Hint:    "Nothing was dropped. Start again to confirm for the connection as it is now."}
		return out, nil
	case result.NeedsProductionConfirmation:
		out.Error = &queravuev1.CompareError{Kind: queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED,
			Message: "the source connection is flagged production",
			Hint:    "Confirm again to drop the slot and publication on the production source."}
		return out, nil
	}
	if err := s.tasks.Runs.ForgetOrphan(ctx, req.GetSourceConnectionId(), req.GetName()); err != nil {
		s.log.Warn("sync: orphan stays recorded", "name", req.GetName(), "err", err)
	}
	out.Dropped = result.Dropped
	out.Forgotten = result.Forget
	return out, nil
}

func orphanDropError(err error) *queravuev1.CompareError {
	invalid := queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID
	switch {
	case errors.Is(err, syncpg.ErrOrphanName):
		return &queravuev1.CompareError{Kind: invalid, Message: "only slots and publications named queravue_* can be dropped here"}
	case errors.Is(err, syncpg.ErrOrphanOwned):
		return &queravuev1.CompareError{Kind: invalid, Message: "a sync job owns this slot", Hint: "Use Drop slot on the job instead."}
	case errors.Is(err, syncpg.ErrOrphanUnsupported):
		return &queravuev1.CompareError{Kind: queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, Message: "orphan slots exist only on PostgreSQL sources"}
	case errors.Is(err, syncpg.ErrOrphanActive):
		return &queravuev1.CompareError{Kind: queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_CONFLICT,
			Message: "the slot is in use by another connection",
			Hint:    "Stop whatever reads it, for example another Queravue, then try again."}
	case errors.Is(err, syncpg.ErrOrphanOtherDatabase):
		return &queravuev1.CompareError{Kind: invalid, Message: "the slot belongs to another database on this server", Hint: "Run the preflight with a connection to that database."}
	case errors.Is(err, connections.ErrNotFound):
		return &queravuev1.CompareError{Kind: invalid, Message: "source connection was not found"}
	default:
		return compareErrFromEngine(err)
	}
}
