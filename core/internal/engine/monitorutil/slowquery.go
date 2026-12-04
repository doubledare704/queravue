package monitorutil

import (
	"context"
	"errors"
	"fmt"
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// UnavailableError reports a source that exists but is off; Hint is the setting or command that turns it on.
type UnavailableError struct {
	Message, Hint string
}

func (e *UnavailableError) Error() string { return e.Message }

// SourceProbe checks one slow query source; a nil Check result means it can be read.
type SourceProbe struct {
	Kind  engine.SlowQuerySourceKind
	Name  string
	Check func(ctx context.Context) error
}

// ProbeSources reports every source, stopping on a network or context error.
func ProbeSources(ctx context.Context, probes ...SourceProbe) ([]engine.SlowQuerySource, error) {
	sources := make([]engine.SlowQuerySource, 0, len(probes))
	for _, p := range probes {
		if err := ctx.Err(); err != nil {
			return nil, fmt.Errorf("probe slow query sources: %w", err)
		}
		err := p.Check(ctx)
		if IsNetwork(err) {
			return nil, err
		}
		if err := contextFailure(ctx, err); err != nil {
			return nil, err
		}
		sources = append(sources, engine.SlowQuerySource{Kind: p.Kind, Name: p.Name, Available: err == nil, Reason: err})
	}
	return sources, nil
}

// SlowQueryReader reads the rows of one source.
type SlowQueryReader struct {
	Kind engine.SlowQuerySourceKind
	Read func(ctx context.Context) ([]engine.SlowQuery, error)
}

// ReadSlowQueries reads the requested sources and fails only when none could be read.
func ReadSlowQueries(ctx context.Context, req engine.SlowQueryRequest, readers ...SlowQueryReader) ([]engine.SlowQuery, error) {
	var queries []engine.SlowQuery
	var failures []error
	read := 0
	for _, r := range readers {
		if err := ctx.Err(); err != nil {
			return nil, fmt.Errorf("read slow queries: %w", err)
		}
		if len(req.Sources) > 0 && !slices.Contains(req.Sources, r.Kind) {
			continue
		}
		rows, err := r.Read(ctx)
		if IsNetwork(err) {
			return nil, err
		}
		if err := contextFailure(ctx, err); err != nil {
			return nil, err
		}
		if err != nil {
			failures = append(failures, err)
			continue
		}
		read++
		queries = append(queries, rows...)
	}
	if read == 0 && len(failures) > 0 {
		return nil, errors.Join(failures...)
	}
	return queries, nil
}

func contextFailure(ctx context.Context, err error) error {
	if errors.Is(err, context.Canceled) || errors.Is(err, context.DeadlineExceeded) {
		return err
	}
	if ctxErr := ctx.Err(); ctxErr != nil {
		return fmt.Errorf("monitorutil: %w", ctxErr)
	}
	return nil
}
