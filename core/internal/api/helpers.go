package api

import (
	"context"
	"errors"
	"fmt"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/results"
	"github.com/doubledare704/queravue/core/internal/session"
)

func isProduction(ctx context.Context, conns *connections.Service, connID string) bool {
	if conns == nil || connID == "" {
		return false
	}
	c, err := conns.Get(ctx, connID)
	return err == nil && c.Production
}

func recordHistory(store *history.Store, connID, text string, started time.Time, rows uint64, err error) {
	var errText string
	if err != nil {
		errText = "failed"
		var ee *engine.Error
		if errors.As(err, &ee) {
			errText = ee.Msg
		}
	}
	recordHistoryWithSource(store, connID, "", text, started, rows, errText)
}

func recordHistoryWithSource(store *history.Store, connID, source, text string, started time.Time, rows uint64, errText string) {
	if store == nil || text == "" {
		return
	}
	_, _ = store.Append(context.Background(), history.Entry{
		ConnectionID: connID,
		QueryText:    text,
		StartedAt:    started,
		Duration:     time.Since(started),
		RowsAffected: rows,
		Error:        errText,
		Source:       source,
	})
}

func getSession(sessions *session.Manager, id string) (*session.Session, error) {
	sess, err := sessions.Get(id)
	if err != nil {
		return nil, status.Error(codes.NotFound, "session not found")
	}
	return sess, nil
}

func getCapability[T any](sessions *session.Manager, id string, touch bool, unsupportedMsg string) (*session.Session, T, error) {
	var zero T
	sess, err := getSession(sessions, id)
	if err != nil {
		return nil, zero, err
	}
	target, ok := engine.As[T](sess.Conn)
	if !ok {
		return nil, zero, status.Error(codes.FailedPrecondition, unsupportedMsg)
	}
	if touch {
		sess.Touch()
	}
	return sess, target, nil
}

const statementSlotWait = 5 * time.Second

func beginSession(ctx context.Context, sess *session.Session) (context.Context, func(), error) {
	runCtx, finish, err := sess.BeginWithin(ctx, statementSlotWait)
	switch {
	case errors.Is(err, session.ErrBusy):
		return nil, nil, status.Error(codes.FailedPrecondition, "session is busy running another statement")
	case err != nil:
		return nil, nil, status.Error(codes.NotFound, "session not found")
	}
	return runCtx, finish, nil
}

type discardSink struct{}

func (discardSink) Columns([]engine.Column) error { return nil }
func (discardSink) Batch([][]engine.Value) error  { return nil }

type spoolStreamSink struct {
	idx          uint32
	spool        *results.Spool
	sendFn       func(*queravuev1.ExecuteResponse) error
	firstSent    bool
	lastProgress time.Time
	sendErr      error
}

func newSpoolStreamSink(idx uint32, spool *results.Spool, sendFn func(*queravuev1.ExecuteResponse) error) *spoolStreamSink {
	return &spoolStreamSink{
		idx:          idx,
		spool:        spool,
		sendFn:       sendFn,
		lastProgress: time.Now(),
	}
}

func (s *spoolStreamSink) send(ev *queravuev1.ExecuteResponse) error {
	if err := s.sendFn(ev); err != nil {
		wrapped := fmt.Errorf("send event: %w", err)
		s.sendErr = wrapped
		return wrapped
	}
	return nil
}

func (s *spoolStreamSink) Columns(cols []engine.Column) error {
	pc := results.ColumnsToProto(cols)
	s.spool.SetColumns(pc)
	return s.send(&queravuev1.ExecuteResponse{Event: &queravuev1.ExecuteResponse_Columns{
		Columns: &queravuev1.Columns{StatementIndex: s.idx, Columns: pc},
	}})
}

func (s *spoolStreamSink) Batch(batch [][]engine.Value) error {
	rows := results.RowsToProto(batch)
	appendErr := s.spool.Append(rows)
	if appendErr != nil && !errors.Is(appendErr, results.ErrFull) {
		return appendErr
	}
	if !s.firstSent {
		s.firstSent = true
		if err := s.send(&queravuev1.ExecuteResponse{Event: &queravuev1.ExecuteResponse_Rows{
			Rows: &queravuev1.RowsWindow{StatementIndex: s.idx, Offset: 0, Rows: rows},
		}}); err != nil {
			return err
		}
		s.lastProgress = time.Now()
	} else if time.Since(s.lastProgress) >= progressEvery {
		s.lastProgress = time.Now()
		if err := s.send(&queravuev1.ExecuteResponse{Event: &queravuev1.ExecuteResponse_Progress{
			Progress: &queravuev1.Progress{StatementIndex: s.idx, RowsSpooled: s.spool.Total()},
		}}); err != nil {
			return err
		}
	}
	if appendErr != nil {
		return engine.ErrStop
	}
	return nil
}
