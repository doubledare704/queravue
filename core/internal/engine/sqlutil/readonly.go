package sqlutil

import (
	"context"
	"errors"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// ExecuteBetween runs the enter statements, stmt and leave on ex. Once the
// first enter statement succeeds, leave runs on a detached short-timeout
// context even when a later step fails or ctx is cancelled; a failed leave is
// returned, because the connection is left inside the context.
func ExecuteBetween(ctx context.Context, ex engine.Executor, enter []string, leave string, stmt engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	var sum engine.Summary
	_, err := ex.Execute(ctx, engine.Statement{SQL: enter[0]}, discardSink{})
	if err != nil {
		return sum, err
	}
	for _, sql := range enter[1:] {
		if _, err = ex.Execute(ctx, engine.Statement{SQL: sql}, discardSink{}); err != nil {
			break
		}
	}
	if err == nil {
		sum, err = ex.Execute(ctx, stmt, sink)
	}
	cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), txRollbackTimeout)
	defer cancel()
	if _, leaveErr := ex.Execute(cleanup, engine.Statement{SQL: leave}, discardSink{}); leaveErr != nil {
		return sum, errors.Join(err, leaveErr)
	}
	return sum, err
}
