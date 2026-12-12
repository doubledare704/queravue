package engine

import "context"

// ReadOnlyExecutor is implemented by Conns whose server can enforce that a
// statement changes nothing (ADR 0038 §3). The read-only context ends before
// ExecuteReadOnly returns; it refuses to start inside an open transaction.
type ReadOnlyExecutor interface {
	ExecuteReadOnly(ctx context.Context, stmt Statement, sink RowSink) (Summary, error)
}

// ReadOnlyAccountVerifier is implemented by Conns that can read the effective
// permissions of the session's account. An error means not verified.
type ReadOnlyAccountVerifier interface {
	AccountIsReadOnly(ctx context.Context) (bool, error)
}
