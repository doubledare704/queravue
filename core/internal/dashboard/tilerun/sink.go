package tilerun

import (
	"math"
	"time"

	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/results"
)

// cappedSink keeps rows until a cap; the row past it stops the statement.
type cappedSink struct {
	bounds Bounds
	bytes  int
	data   queravuev1.ChartData
}

func newCappedSink(b Bounds) *cappedSink { return &cappedSink{bounds: b} }

func (s *cappedSink) Columns(cols []engine.Column) error {
	s.data.Columns = results.ColumnsToProto(cols)
	return nil
}

// Batch converts row by row, so rows past a cap are never converted.
func (s *cappedSink) Batch(rows [][]engine.Value) error {
	for i := range rows {
		if !s.add(rows[i : i+1]) {
			return engine.ErrStop
		}
	}
	return nil
}

func (s *cappedSink) add(one [][]engine.Value) bool {
	s.data.RowCountSeen++
	if len(s.data.Rows) == s.bounds.Rows {
		s.data.Truncated = true
		return false
	}
	row := results.RowsToProto(one)[0]
	size := proto.Size(row)
	if s.bytes+size > s.bounds.Bytes {
		s.data.Truncated = true
		return false
	}
	s.bytes += size
	s.data.Rows = append(s.data.Rows, row)
	return true
}

func (s *cappedSink) finish(started time.Time) *queravuev1.ChartData {
	s.data.ElapsedMs = uint32(min(time.Since(started).Milliseconds(), math.MaxUint32)) //nolint:gosec // clamped to the uint32 range
	s.data.ExecutedAt = timestamppb.New(started)
	return &s.data
}
