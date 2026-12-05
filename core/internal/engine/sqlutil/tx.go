package sqlutil

import (
	"context"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const txRollbackTimeout = 5 * time.Second

// TxPhase identifies which stage of RunTransaction failed.
type TxPhase int

// Transaction phases reported in TxError.
const (
	TxBegin TxPhase = iota
	TxBody
	TxCommit
)

// TxError wraps a failure from RunTransaction with the failing phase and whether rollback ran.
type TxError struct {
	Phase      TxPhase
	RolledBack bool
	Err        error
}

func (e *TxError) Error() string { return e.Err.Error() }

// Unwrap returns the underlying execution error.
func (e *TxError) Unwrap() error { return e.Err }

type discardSink struct{}

func (discardSink) Columns([]engine.Column) error { return nil }
func (discardSink) Batch([][]engine.Value) error  { return nil }

// RunTransaction executes fn inside a SQL transaction opened with beginSQL and committed with
// "COMMIT;". If fn or COMMIT fails, it runs "ROLLBACK;" on a detached 5-second context.
// If BEGIN fails, rollback is skipped.
func RunTransaction(ctx context.Context, ex engine.Executor, beginSQL string, fn func(context.Context) error) error {
	if _, err := ex.Execute(ctx, engine.Statement{SQL: beginSQL}, discardSink{}); err != nil {
		return &TxError{Phase: TxBegin, Err: err}
	}
	rollback := func() {
		rbCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), txRollbackTimeout)
		defer cancel()
		_, _ = ex.Execute(rbCtx, engine.Statement{SQL: "ROLLBACK;"}, discardSink{})
	}
	if err := fn(ctx); err != nil {
		rollback()
		return &TxError{Phase: TxBody, RolledBack: true, Err: err}
	}
	if _, err := ex.Execute(ctx, engine.Statement{SQL: "COMMIT;"}, discardSink{}); err != nil {
		rollback()
		return &TxError{Phase: TxCommit, RolledBack: true, Err: err}
	}
	return nil
}
