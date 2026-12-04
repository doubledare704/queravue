package mockdata

import (
	"context"
	"errors"
	"io"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

type slowFirstBatchLoader struct {
	delay   time.Duration
	batches int
}

func (l *slowFirstBatchLoader) LoadRows(ctx context.Context, _ engine.LoadTarget, _ []string, src engine.RowBatchSource) (engine.LoadStats, error) {
	var stats engine.LoadStats
	for {
		batch, err := src.Next(ctx)
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return stats, err
		}
		l.batches++
		stats.Batches++
		stats.Rows += uint64(len(batch))
		if l.batches == 1 {
			time.Sleep(l.delay)
		}
	}
	return stats, nil
}

func TestRunAbortsImmediatelyOnEmitError(t *testing.T) {
	spec := Spec{
		Seed: 1,
		Targets: []TargetSpec{
			{
				Target: TargetRef{Database: "app", Schema: "public", Name: "items"},
				Rows:   defaultBatchRows * 5,
				Rules: []ColumnRule{
					{ColumnOrPath: "id", Kind: RuleSequence, Sequence: SequenceRule{Start: 1, Step: 1}},
				},
			},
		},
	}

	loader := &slowFirstBatchLoader{delay: progressInterval + 10*time.Millisecond}
	emitErr := errors.New("stream closed")
	summary, err := Run(context.Background(), spec, loader, nil, nil, func(RunEvent) error {
		return emitErr
	})
	if !errors.Is(err, emitErr) {
		t.Fatalf("got err %v, want %v", err, emitErr)
	}
	if loader.batches != 1 {
		t.Fatalf("loaded %d batches after emit error, want 1", loader.batches)
	}
	if summary.Rows != defaultBatchRows {
		t.Fatalf("summary.Rows = %d, want %d", summary.Rows, defaultBatchRows)
	}
}
