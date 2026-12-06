package syncpg

import (
	"errors"
	"fmt"
)

// Attention codes returned in NeedsAttentionError.
const (
	CodeUniqueViolationReplayOff = "unique_violation_replay_off"
	CodeSchemaDrift              = "schema_drift"
	CodeRecopyRequired           = "recopy_required"
	CodeTransactionTooLarge      = "transaction_too_large"
)

// NeedsAttentionError stops the sync until the user resolves the condition.
// Message and Hint never contain row values.
type NeedsAttentionError struct {
	Code    string
	Message string
	Hint    string
	Cause   error
}

// Error implements error.
func (e *NeedsAttentionError) Error() string {
	if e.Hint != "" {
		return fmt.Sprintf("%s: %s (%s)", e.Code, e.Message, e.Hint)
	}
	return fmt.Sprintf("%s: %s", e.Code, e.Message)
}

// Unwrap returns the underlying cause.
func (e *NeedsAttentionError) Unwrap() error { return e.Cause }

// PreflightErrorKind classifies a mapping/preflight failure for SyncService.
type PreflightErrorKind int

// Preflight error kinds.
const (
	ErrKindNone PreflightErrorKind = iota
	ErrKindInvalid
	ErrKindUnsupported
	ErrKindKeyMissing
	ErrKindTypesNotComparable
	ErrKindUnmappedColumns
	ErrKindPreflightFailed
)

// PreflightFailure describes a structured preflight error without row data.
type PreflightFailure struct {
	Kind    PreflightErrorKind
	Message string
	Hint    string
}

func (e *PreflightFailure) Error() string { return e.Message }

// AsPreflightFailure extracts a *PreflightFailure from err if present.
func AsPreflightFailure(err error) (*PreflightFailure, bool) {
	var pf *PreflightFailure
	if errors.As(err, &pf) {
		return pf, true
	}
	return nil, false
}
