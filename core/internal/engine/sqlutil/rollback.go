package sqlutil

import (
	"context"
	"database/sql"
	"fmt"
	"log/slog"
	"runtime/debug"
	"time"

	"github.com/doubledare704/queravue/core/internal/crashreport"
)

// RollbackWithTimeout rolls back tx in a background goroutine and waits at most timeout.
func RollbackWithTimeout(tx *sql.Tx, timeout time.Duration) {
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	_ = RollbackContext(ctx, tx)
}

// RollbackContext returns the rollback's error, or ctx's error when ctx ends
// first; database/sql's Tx.Rollback takes no context, so it runs in a goroutine.
func RollbackContext(ctx context.Context, tx *sql.Tx) error {
	done := make(chan error, 1)
	go func() {
		defer func() {
			if r := recover(); r != nil {
				slog.Error("sqlutil: rollback panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
				crashreport.Record("sqlutil: rollback panic", r)
				done <- fmt.Errorf("sqlutil: rollback panic: %v", r)
			}
		}()
		done <- tx.Rollback()
	}()
	select {
	case err := <-done:
		return err
	case <-ctx.Done():
		return fmt.Errorf("sqlutil: rollback: %w", ctx.Err())
	}
}
