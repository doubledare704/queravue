package sqlutil

import (
	"database/sql"
	"fmt"
	"log/slog"
	"runtime/debug"
	"time"
)

// RollbackWithTimeout rolls back tx in a background goroutine and waits at most timeout.
func RollbackWithTimeout(tx *sql.Tx, timeout time.Duration) {
	done := make(chan struct{})
	go func() {
		defer close(done)
		defer func() {
			if r := recover(); r != nil {
				slog.Error("sqlutil: rollback panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			}
		}()
		_ = tx.Rollback()
	}()
	timer := time.NewTimer(timeout)
	defer timer.Stop()
	select {
	case <-done:
	case <-timer.C:
	}
}
