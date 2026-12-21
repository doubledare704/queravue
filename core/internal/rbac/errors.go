package rbac

import (
	"cmp"
	"context"
	"errors"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// ErrorKind classifies an RBAC failure.
type ErrorKind int

// RBAC error kinds.
const (
	ErrUnspecified ErrorKind = iota
	ErrUnsupported
	ErrPermissionDenied
	ErrPreviewStale
	ErrConfirmationRequired
	ErrSelfLockoutConfirmationRequired
	ErrBuiltIn
)

func (k ErrorKind) String() string {
	switch k {
	case ErrUnsupported:
		return "unsupported"
	case ErrPermissionDenied:
		return "permission_denied"
	case ErrPreviewStale:
		return "preview_stale"
	case ErrConfirmationRequired:
		return "confirmation_required"
	case ErrSelfLockoutConfirmationRequired:
		return "self_lockout_confirmation_required"
	case ErrBuiltIn:
		return "built_in"
	default:
		return "unspecified"
	}
}

// Error is a classified, password-free RBAC error.
type Error struct {
	Kind    ErrorKind
	Message string
	Hint    string
}

func (e *Error) Error() string { return e.Message }

// WarningKind classifies a preview warning.
type WarningKind int

// RBAC warning kinds.
const (
	WarnUnspecified WarningKind = iota
	WarnProduction
	WarnSelfLockout
	WarnBuiltIn
)

// Warning describes a condition the caller must show before applying a change.
type Warning struct {
	Kind    WarningKind
	Message string
}

func scrub(text string, secret engine.Secret) string {
	if secret.IsZero() || text == "" {
		return text
	}
	return engine.Redact(text, secret)
}

func invalidError(msg string, secret engine.Secret) *Error {
	return &Error{Kind: ErrUnspecified, Message: scrub(msg, secret)}
}

// MapError translates engine and domain errors into RBAC errors without ever
// reading driver cause chains or leaking secret values.
func MapError(err error, secret engine.Secret) *Error {
	if err == nil {
		return nil
	}
	var re *Error
	if errors.As(err, &re) {
		return &Error{
			Kind:    re.Kind,
			Message: scrub(re.Message, secret),
			Hint:    scrub(re.Hint, secret),
		}
	}
	if errors.Is(err, engine.ErrBuiltIn) {
		return &Error{
			Kind:    ErrBuiltIn,
			Message: scrub(cmp.Or(err.Error(), "built-in principal cannot be changed"), secret),
		}
	}
	var ee *engine.Error
	if errors.As(err, &ee) {
		switch ee.Kind {
		case engine.KindUnsupported:
			return &Error{
				Kind:    ErrUnsupported,
				Message: scrub(cmp.Or(ee.Msg, "this engine does not support this operation"), secret),
			}
		case engine.KindAuth:
			msg := scrub(cmp.Or(ee.Msg, "permission denied"), secret)
			return &Error{
				Kind:    ErrPermissionDenied,
				Message: msg,
				Hint:    scrub(permissionHint(msg), secret),
			}
		default:
			return &Error{
				Kind:    ErrUnspecified,
				Message: scrub(cmp.Or(ee.Msg, "RBAC operation failed"), secret),
			}
		}
	}
	if errors.Is(err, context.Canceled) {
		return &Error{Kind: ErrUnspecified, Message: "operation canceled"}
	}
	if errors.Is(err, context.DeadlineExceeded) {
		return &Error{Kind: ErrUnspecified, Message: "operation timed out"}
	}
	return &Error{Kind: ErrUnspecified, Message: "RBAC operation failed"}
}

func permissionHint(msg string) string {
	low := strings.ToLower(msg)
	const mysqlNeed = "you need (at least one of) the "
	if i := strings.Index(low, mysqlNeed); i >= 0 {
		rest := msg[i+len(mysqlNeed):]
		if end := strings.Index(strings.ToLower(rest), " privilege"); end > 0 {
			return strings.TrimSpace(rest[:end])
		}
	}
	if i := strings.Index(low, " command denied to user "); i > 0 {
		priv := strings.TrimSpace(msg[:i])
		if priv != "" && !strings.ContainsAny(priv, "\n\r") {
			return strings.ToUpper(priv)
		}
	}
	switch {
	case strings.Contains(low, "must be superuser"):
		return "SUPERUSER"
	case strings.Contains(low, "permission denied to create role"),
		strings.Contains(low, "permission denied to alter role"),
		strings.Contains(low, "permission denied to drop role"):
		return "CREATEROLE"
	case strings.Contains(low, "permission denied to create database"):
		return "CREATEDB"
	case strings.Contains(low, "must have admin option on role"):
		return "ADMIN OPTION"
	case strings.Contains(low, "must be able to set role"):
		return "SET"
	}
	return ""
}
