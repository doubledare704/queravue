package dashboard

import (
	"fmt"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Error is a typed dashboard failure that maps onto queravuev1.DashboardError.
type Error struct {
	Kind        queravuev1.DashboardErrorKind
	Message     string
	Hint        string
	CurrentHash string
}

// Error implements error.
func (e *Error) Error() string { return "dashboard: " + e.Message }

// Proto converts e to its wire form.
func (e *Error) Proto() *queravuev1.DashboardError {
	return &queravuev1.DashboardError{Kind: e.Kind, Message: e.Message, Hint: e.Hint, CurrentHash: e.CurrentHash}
}

func newError(kind queravuev1.DashboardErrorKind, format string, args ...any) *Error {
	return &Error{Kind: kind, Message: fmt.Sprintf(format, args...)}
}

func invalid(format string, args ...any) *Error {
	return newError(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID, format, args...)
}
