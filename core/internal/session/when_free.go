package session

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"
)

const busyRetryDelay = 25 * time.Millisecond

// RunWhenFree runs f while holding the statement slot, waiting for a running
// statement to finish. Waiting stops when ctx ends.
func (s *Session) RunWhenFree(ctx context.Context, f func(context.Context) error) error {
	var ticker *time.Ticker
	for {
		err := s.runInSlot(ctx, f)
		if err == nil || !isBusy(err) {
			return err
		}
		if ticker == nil {
			ticker = time.NewTicker(busyRetryDelay)
			defer ticker.Stop()
		}
		select {
		case <-ticker.C:
		case <-ctx.Done():
			return fmt.Errorf("session: wait until free: %w", ctx.Err())
		}
	}
}

// BeginWithin is Begin that waits up to wait for a running statement to end,
// so a short background read does not fail a statement the user just started.
func (s *Session) BeginWithin(ctx context.Context, wait time.Duration) (context.Context, func(), error) {
	deadline := time.NewTimer(wait)
	defer deadline.Stop()
	ticker := time.NewTicker(busyRetryDelay)
	defer ticker.Stop()
	for {
		runCtx, finish, err := s.Begin(ctx)
		if !errors.Is(err, ErrBusy) {
			return runCtx, finish, err
		}
		select {
		case <-ticker.C:
		case <-deadline.C:
			return nil, nil, ErrBusy
		case <-ctx.Done():
			return nil, nil, fmt.Errorf("session: wait until free: %w", ctx.Err())
		}
	}
}

func (s *Session) runInSlot(ctx context.Context, f func(context.Context) error) error {
	runCtx, finish, err := s.Begin(ctx)
	if err != nil {
		return err
	}
	defer finish()
	return f(runCtx)
}

// A driver connection that serves another request answers "conn busy"; the
// some callers still reach the connection without the statement slot.
func isBusy(err error) bool {
	return errors.Is(err, ErrBusy) || strings.Contains(err.Error(), "conn busy")
}
