package api

import (
	"context"

	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
)

// ProposeTablePairs implements the RPC: matching tables with a key each, and the matches StartDataDiff would refuse.
func (s *CompareService) ProposeTablePairs(ctx context.Context, req *pb.ProposeTablePairsRequest) (*pb.ProposeTablePairsResponse, error) {
	fail := func(e *pb.CompareError) (*pb.ProposeTablePairsResponse, error) {
		return &pb.ProposeTablePairsResponse{Error: e}, nil
	}
	sides := []*pb.CompareSide{req.GetSource(), req.GetTarget()}
	var opened []*session.Session
	defer func() {
		for _, sess := range opened {
			s.sessions.Close(sess.ID)
		}
	}()
	var proposeSides [2]datacompare.Side
	for i, side := range sides {
		sess, cerr := s.openDataSide(ctx, side)
		if cerr != nil {
			return fail(cerr)
		}
		opened = append(opened, sess)
		proposeSides[i] = datacompare.Side{
			Endpoint: s.endpoint(ctx, sess, side, &pb.TableRef{}, 0),
			Database: side.GetDatabase(), Schema: side.GetSchema(),
		}
	}
	proposal, err := datacompare.Propose(ctx, proposeSides[0], proposeSides[1], maxDataDiffPairs)
	if err != nil {
		if ctx.Err() != nil {
			return nil, status.FromContextError(ctx.Err()).Err()
		}
		return fail(dataError(s.log, err))
	}
	resp := &pb.ProposeTablePairsResponse{Pairs: proposal.Pairs}
	for _, refusal := range proposal.Refused {
		cerr := dataError(s.log, refusal.Err)
		if refusal.Table != "" {
			cerr.Message = refusal.Table + ": " + cerr.Message
		}
		resp.Refused = append(resp.Refused, cerr)
	}
	return resp, nil
}
