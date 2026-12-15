package readonly

import (
	"context"
	"errors"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// ExecuteFunc runs one statement into sink.
type ExecuteFunc func(context.Context, engine.Statement, engine.RowSink) (engine.Summary, error)

// ErrUnavailable refuses a production connection whose engine cannot hold a
// read-only context and whose account is not verified read-only.
var ErrUnavailable = errors.New("readonly: no enforced read-only context and the account is not verified read-only")

// ErrNoSQL refuses a connection that has no SQL executor.
var ErrNoSQL = errors.New("readonly: the connection cannot run SQL")

// Engines whose read-only context code can escape, so production queries also
// need a verified read-only account (ADR 0038 §3).
var contextEscapable = map[string]bool{"oracle": true}

// ExecutorFor picks the engine's read-only executor when it has one, and
// falls back to a plain executor only outside production or on a verified
// read-only account.
func ExecutorFor(ctx context.Context, c engine.Conn, dialectID string, production bool) (ExecuteFunc, error) {
	readOnly, enforced := engine.As[engine.ReadOnlyExecutor](c)
	if production && (!enforced || contextEscapable[dialectID]) && !accountVerified(ctx, c) {
		return nil, ErrUnavailable
	}
	if enforced {
		return readOnly.ExecuteReadOnly, nil
	}
	ex, ok := engine.As[engine.Executor](c)
	if !ok {
		return nil, ErrNoSQL
	}
	return ex.Execute, nil
}

func accountVerified(ctx context.Context, c engine.Conn) bool {
	v, ok := engine.As[engine.ReadOnlyAccountVerifier](c)
	if !ok {
		return false
	}
	readOnly, err := v.AccountIsReadOnly(ctx)
	return err == nil && readOnly
}
