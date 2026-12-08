package api

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"strings"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
)

// CapabilityCompareData is reported by Hello when CompareService can diff table rows.
const CapabilityCompareData = "compare_data"

const maxDataDiffPairs = 200

type dataDiff struct {
	store    *datadiff.Store
	pairs    []datacompare.Pair
	sessions []*session.Session
	closeAll func()
}

func (d *dataDiff) touch() {
	for _, sess := range d.sessions {
		sess.Touch()
	}
}

func (d *dataDiff) Close() error {
	var err error
	if d.store != nil {
		err = d.store.Close()
	}
	d.closeAll()
	return err
}

func (s *CompareService) dataDiff(id string) (*dataDiff, error) {
	h, err := s.diffs.get(id)
	if err != nil {
		return nil, err
	}
	d, ok := h.(*dataDiff)
	if !ok {
		return nil, status.Error(codes.InvalidArgument, "diff is not a data diff")
	}
	return d, nil
}

func dataError(log *slog.Logger, err error) *pb.CompareError {
	kinds := []struct {
		target error
		kind   pb.CompareErrorKind
	}{
		{datadiff.ErrKeyMissing, pb.CompareErrorKind_COMPARE_ERROR_KIND_KEY_MISSING},
		{datadiff.ErrTypesNotComparable, pb.CompareErrorKind_COMPARE_ERROR_KIND_TYPES_NOT_COMPARABLE},
		{datadiff.ErrUnmappedColumns, pb.CompareErrorKind_COMPARE_ERROR_KIND_UNMAPPED_COLUMNS},
		{datadiff.ErrInvalid, pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID},
	}
	for _, k := range kinds {
		if errors.Is(err, k.target) {
			return compareError(k.kind, strings.TrimPrefix(err.Error(), k.target.Error()+": "), "")
		}
	}
	switch {
	case errors.Is(err, datadiff.ErrTooLarge):
		return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_TOO_LARGE, "the diff file would exceed its disk cap", "raise the disk cap or compare fewer tables at a time")
	case datacompare.IsUnsupported(err):
		return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, err.Error(), "")
	}
	// Driver messages can quote key values, so only the classification is logged and returned.
	var ee *engine.Error
	if errors.As(err, &ee) {
		log.Warn("data diff failed", "engine", ee.Engine, "op", ee.Op, "kind", ee.Kind)
	} else {
		log.Warn("data diff failed")
	}
	return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "the comparison failed while reading the tables", "check the connections and that the tables still exist")
}

func (s *CompareService) openDataSide(ctx context.Context, side *pb.CompareSide) (*session.Session, *pb.CompareError) {
	if side.GetConnectionId() == "" {
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "a side needs a connection", "")
	}
	sess, err := s.sessions.Open(ctx, side.GetConnectionId())
	if err != nil {
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "cannot connect", "check the connection and try again")
	}
	_, isDocs := engine.As[engine.DocumentStore](sess.Conn)
	if sess.Dialect == nil && !isDocs {
		s.sessions.Close(sess.ID)
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, sess.Desc.DisplayName+" has no rows to compare", "")
	}
	return sess, nil
}

func (s *CompareService) endpoint(ctx context.Context, sess *session.Session, side *pb.CompareSide, ref *pb.TableRef, rate uint32) datacompare.Endpoint {
	table := proto.Clone(ref).(*pb.TableRef)
	if table.Schema == "" {
		table.Schema = side.GetSchema()
	}
	if table.Database == "" {
		table.Database = side.GetDatabase()
	}
	production := isProduction(ctx, s.connections, side.GetConnectionId())
	endpoint := datacompare.Endpoint{
		EngineID: sess.Desc.ID, Conn: sess.Conn, Dialect: sess.Dialect, Table: table, Production: production,
		Begin: func(ctx context.Context) (context.Context, func(), error) { return beginSession(ctx, sess) },
	}
	if production {
		endpoint.Throttle = datacompare.NewThrottle(cmpOr(rate, datacompare.DefaultProductionRowsPerSecond))
	}
	return endpoint
}

func cmpOr(value, fallback uint32) uint32 {
	if value == 0 {
		return fallback
	}
	return value
}

// StartDataDiff implements the RPC.
func (s *CompareService) StartDataDiff(req *pb.StartDataDiffRequest, stream pb.CompareService_StartDataDiffServer) error {
	send := func(ev *pb.StartDataDiffResponse) error { return stream.Send(ev) }
	ctx := stream.Context()
	fail := func(e *pb.CompareError) error {
		return send(&pb.StartDataDiffResponse{Event: &pb.StartDataDiffResponse_Error{Error: e}})
	}
	if n := len(req.GetPairs()); n == 0 || n > maxDataDiffPairs {
		return fail(compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "a data diff takes 1 to 200 table pairs", ""))
	}
	started := time.Now()
	diff := &dataDiff{closeAll: func() {}}
	keep := false
	defer func() {
		if !keep {
			_ = diff.Close()
		}
	}()
	for _, spec := range req.GetPairs() {
		if spec.GetSource().GetTable() == "" || spec.GetTarget().GetTable() == "" {
			return fail(invalidData("every table pair needs a source and a target table"))
		}
	}
	if s.stateDir == "" {
		return fail(compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, "data compare has no place to keep its diff file", ""))
	}
	sides := []*pb.CompareSide{req.GetSource(), req.GetTarget()}
	diff.closeAll = func() {
		for _, sess := range diff.sessions {
			s.sessions.Close(sess.ID)
		}
	}
	for _, side := range sides {
		sess, cerr := s.openDataSide(ctx, side)
		if cerr != nil {
			return fail(cerr)
		}
		diff.sessions = append(diff.sessions, sess)
	}
	rate := req.GetOptions().GetThrottleRowsPerSecond()
	for _, spec := range req.GetPairs() {
		source := s.endpoint(ctx, diff.sessions[datadiff.Source], sides[datadiff.Source], spec.GetSource(), rate)
		target := s.endpoint(ctx, diff.sessions[datadiff.Target], sides[datadiff.Target], spec.GetTarget(), rate)
		pair, err := datacompare.NewPair(ctx, spec, source, target)
		if err != nil {
			return s.failRun(ctx, fail, err)
		}
		diff.pairs = append(diff.pairs, pair)
	}
	store, err := datadiff.CreateStore(ctx, s.stateDir, req.GetOptions().GetDiskCapBytes())
	if err != nil {
		return s.failRun(ctx, fail, err)
	}
	diff.store = store
	var totalDiffering uint64
	for i, pair := range diff.pairs {
		index := uint32(i)
		counts, err := datacompare.Run(ctx, store, index, pair, func(sourceRows, targetRows uint64) error {
			return send(&pb.StartDataDiffResponse{Event: &pb.StartDataDiffResponse_Progress{
				Progress: &pb.DataDiffProgress{Pair: index, SourceRows: sourceRows, TargetRows: targetRows},
			}})
		})
		if err != nil {
			recordHistory(s.history, req.GetTarget().GetConnectionId(), dataHistoryText(req), started, totalDiffering, errors.New("failed"))
			return s.failRun(ctx, fail, err)
		}
		totalDiffering += counts.OnlySource + counts.OnlyTarget + counts.Changed
		coverage := pair.Coverage()
		if err := send(&pb.StartDataDiffResponse{Event: &pb.StartDataDiffResponse_PairDone{PairDone: &pb.PairCounts{
			Pair: index, OnlySource: counts.OnlySource, OnlyTarget: counts.OnlyTarget, Changed: counts.Changed, Same: counts.Same,
			ColumnsCompared: coverage.ColumnsCompared, ColumnsTotal: coverage.ColumnsTotal, Warnings: coverage.Warnings,
		}}}); err != nil {
			return err
		}
	}
	recordHistory(s.history, req.GetTarget().GetConnectionId(), dataHistoryText(req), started, totalDiffering, nil)
	if !store.Retain() {
		return status.FromContextError(ctx.Err()).Err()
	}
	keep = true
	id := s.diffs.register(diff)
	if err := send(&pb.StartDataDiffResponse{Event: &pb.StartDataDiffResponse_Done{Done: &pb.DataDiffDone{
		DiffId: id, ReadAt: timestamppb.Now(),
	}}}); err != nil {
		s.diffs.close(id)
		return err
	}
	return nil
}

func (s *CompareService) failRun(ctx context.Context, fail func(*pb.CompareError) error, err error) error {
	if ctx.Err() != nil {
		return status.FromContextError(ctx.Err()).Err()
	}
	return fail(dataError(s.log, err))
}

func dataHistoryText(req *pb.StartDataDiffRequest) string {
	return fmt.Sprintf("COMPARE DATA %d table pair(s)", len(req.GetPairs()))
}
