package secrets

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"
)

// DefaultReadDeadline bounds an unattended secret read (ADR 0029 §5).
const DefaultReadDeadline = 10 * time.Second

// ErrLocked means the store is locked, absent or did not answer in time. It is
// retryable; the caller must not prompt.
var ErrLocked = errors.New("secrets: store locked or unavailable")

// ContextGetter is a Store whose reads stop when ctx ends, by killing the
// child process behind them where there is one.
type ContextGetter interface {
	GetContext(ctx context.Context, ref string) (string, error)
}

type deadlineStore struct {
	Store
	limit time.Duration
}

// WithDeadline returns a Store whose Get gives up after limit with ErrLocked.
func WithDeadline(inner Store, limit time.Duration) Store {
	return deadlineStore{Store: inner, limit: limit}
}

func (d deadlineStore) Get(ref string) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), d.limit)
	defer cancel()
	secret, err := d.read(ctx, ref)
	switch {
	case err == nil, errors.Is(err, ErrNotFound):
		return secret, err
	case ctx.Err() != nil:
		return "", fmt.Errorf("%w: no answer within %s", ErrLocked, d.limit)
	case looksLocked(err):
		return "", fmt.Errorf("%w: %w", ErrLocked, err)
	}
	return "", err
}

func (d deadlineStore) read(ctx context.Context, ref string) (string, error) {
	if g, ok := d.Store.(ContextGetter); ok {
		return g.GetContext(ctx, ref)
	}
	type result struct {
		secret string
		err    error
	}
	done := make(chan result, 1)
	go func() {
		defer func() {
			if r := recover(); r != nil {
				done <- result{err: fmt.Errorf("secrets: read panic: %v", r)}
			}
		}()
		s, err := d.Store.Get(ref)
		done <- result{s, err}
	}()
	select {
	case r := <-done:
		return r.secret, r.err
	case <-ctx.Done():
		return "", fmt.Errorf("secrets: read: %w", ctx.Err())
	}
}

var lockedMarkers = []string{
	"unlock",
	"locked",
	"user interaction is not allowed",
	"org.freedesktop.secrets",
	"org.freedesktop.dbus",
	"dbus",
	"executable file not found",
}

func looksLocked(err error) bool {
	msg := strings.ToLower(err.Error())
	for _, m := range lockedMarkers {
		if strings.Contains(msg, m) {
			return true
		}
	}
	return false
}
