package api

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/datasync"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func syncError(log *slog.Logger, err error) *pb.CompareError {
	var e *datasync.Error
	if errors.As(err, &e) {
		switch {
		case errors.Is(e.Kind, datasync.ErrUnsupported):
			return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, e.Msg, e.Hint)
		case errors.Is(e.Kind, datasync.ErrConfirmationRequired):
			return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED, e.Msg, e.Hint)
		case errors.Is(e.Kind, datasync.ErrConflict):
			return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFLICT, e.Msg, e.Hint)
		default:
			return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, e.Msg, e.Hint)
		}
	}
	log.Warn("data sync failed")
	return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "data sync failed", "check the connections and constraints")
}

// BuildSyncScript implements the RPC.
func (s *CompareService) BuildSyncScript(ctx context.Context, req *pb.BuildSyncScriptRequest) (*pb.BuildSyncScriptResponse, error) {
	d, err := s.dataDiff(req.GetDiffId())
	if err != nil {
		return nil, err
	}
	d.touch()

	res, err := datasync.BuildScript(ctx, d.store, d.pairs, req.GetSelections(), datasync.DirectionFromProto(req.GetDirection()), req.GetIncludeDeletes())
	if err != nil {
		return &pb.BuildSyncScriptResponse{Error: syncError(s.log, err)}, nil
	}
	return &pb.BuildSyncScriptResponse{
		Script: res.Script,
		ReadAt: timestamppb.New(res.ReadAt),
		Counts: &pb.PairCounts{
			OnlySource: res.Inserted,
			Changed:    res.Updated,
			OnlyTarget: res.Deleted,
			Warnings:   res.Warnings,
		},
	}, nil
}

// ApplySync implements the RPC.
func (s *CompareService) ApplySync(req *pb.ApplySyncRequest, stream pb.CompareService_ApplySyncServer) error {
	d, err := s.dataDiff(req.GetDiffId())
	if err != nil {
		return err
	}
	d.touch()

	ctx := stream.Context()
	dir := datasync.DirectionFromProto(req.GetDirection())
	opts := datasync.ApplyOptions{
		Direction:      dir,
		DryRun:         req.GetDryRun(),
		IncludeDeletes: req.GetIncludeDeletes(),
		Confirmed:      req.GetConfirmed(),
		BatchSize:      req.GetBatchSize(),
	}

	started := time.Now()
	res, applyErr := datasync.Apply(ctx, d.store, d.pairs, req.GetSelections(), opts, func(committed, total uint64) error {
		return stream.Send(&pb.ApplySyncResponse{Event: &pb.ApplySyncResponse_Progress{
			Progress: &pb.ApplySyncProgress{Committed: committed, Total: total},
		}})
	})

	if !req.GetDryRun() {
		writerConnID := d.sessions[dir.ToSide()].ConnectionID
		summary := fmt.Sprintf("APPLY SYNC ins=%d upd=%d del=%d conflicts=%d", res.Inserted, res.Updated, res.Deleted, res.Conflicts)
		var histErr error
		if applyErr != nil {
			histErr = errors.New("failed")
		}
		recordHistory(s.history, writerConnID, summary, started, res.Inserted+res.Updated+res.Deleted, histErr)
	}

	pbResult := &pb.ApplySyncResult{
		Inserted:  res.Inserted,
		Updated:   res.Updated,
		Deleted:   res.Deleted,
		Conflicts: res.Conflicts,
	}
	for _, k := range res.ConflictKeys {
		pbResult.ConflictKeys = append(pbResult.ConflictKeys, &pb.KeyValues{Values: k})
	}

	if applyErr != nil {
		if ctx.Err() != nil {
			return status.FromContextError(ctx.Err()).Err()
		}
		if res.Inserted+res.Updated+res.Deleted+res.Conflicts > 0 {
			if err := stream.Send(&pb.ApplySyncResponse{Event: &pb.ApplySyncResponse_Result{Result: pbResult}}); err != nil {
				return fmt.Errorf("send apply sync result: %w", err)
			}
		}
		if err := stream.Send(&pb.ApplySyncResponse{Event: &pb.ApplySyncResponse_Error{Error: syncError(s.log, applyErr)}}); err != nil {
			return fmt.Errorf("send apply sync error: %w", err)
		}
		return nil
	}

	if err := stream.Send(&pb.ApplySyncResponse{Event: &pb.ApplySyncResponse_Result{Result: pbResult}}); err != nil {
		return fmt.Errorf("send apply sync result: %w", err)
	}
	return nil
}
