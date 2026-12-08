// Package datasync plans, scripts, and applies one-time data reconciliation from a completed datadiff.
package datasync

import (
	"errors"
	"fmt"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// Typed data-sync error sentinels.
var (
	ErrInvalid              = errors.New("INVALID")
	ErrUnsupported          = errors.New("UNSUPPORTED")
	ErrConfirmationRequired = errors.New("CONFIRMATION_REQUIRED")
	ErrConflict             = errors.New("CONFLICT")
)

// Error is a typed, redacted data-sync failure; Message and Hint never contain row or key values.
type Error struct {
	Kind error
	Msg  string
	Hint string
	Err  error
}

func (e *Error) Error() string {
	if e.Msg != "" {
		return e.Msg
	}
	if e.Err != nil {
		return e.Err.Error()
	}
	return e.Kind.Error()
}

func (e *Error) Unwrap() error {
	if e.Kind != nil {
		return e.Kind
	}
	return e.Err
}

func newError(kind error, msg, hint string) *Error {
	return &Error{Kind: kind, Msg: msg, Hint: hint}
}

func redactEngineErr(op string, err error) *Error {
	var u *sqldialect.UnsupportedError
	if errors.As(err, &u) {
		return newError(ErrUnsupported, u.Reason, "")
	}
	var ee *engine.Error
	if errors.As(err, &ee) {
		switch ee.Kind {
		case engine.KindConflict:
			return newError(ErrConflict, fmt.Sprintf("%s: target row changed since the diff", op), "run the diff again")
		case engine.KindUnsupported:
			return newError(ErrUnsupported, fmt.Sprintf("%s: operation is not supported by %s", op, ee.Engine), "")
		default:
			return newError(ErrInvalid, fmt.Sprintf("%s failed on %s (%s)", op, ee.Engine, ee.Kind), "check constraints and permissions")
		}
	}
	return newError(ErrInvalid, fmt.Sprintf("%s failed", op), "check constraints and permissions")
}
