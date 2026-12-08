package datacompare

import (
	"context"
	"fmt"
	"time"
)

// DefaultProductionRowsPerSecond limits reads per side when the request names no rate.
const DefaultProductionRowsPerSecond = 20000

// Throttle caps the rows per second one side reads.
type Throttle struct {
	rowsPerSecond float64
	sleep         func(context.Context, time.Duration) error
}

// NewThrottle returns nil (no limit) when rowsPerSecond is 0.
func NewThrottle(rowsPerSecond uint32) *Throttle {
	if rowsPerSecond == 0 {
		return nil
	}
	return &Throttle{rowsPerSecond: float64(rowsPerSecond), sleep: sleepContext}
}

// Wait pauses long enough that rows more rows stay within the rate.
func (t *Throttle) Wait(ctx context.Context, rows int) error {
	if t == nil || rows <= 0 {
		return nil
	}
	return t.sleep(ctx, time.Duration(float64(rows)/t.rowsPerSecond*float64(time.Second)))
}

func sleepContext(ctx context.Context, d time.Duration) error {
	timer := time.NewTimer(d)
	defer timer.Stop()
	select {
	case <-ctx.Done():
		return fmt.Errorf("data diff: throttle wait: %w", ctx.Err())
	case <-timer.C:
		return nil
	}
}
