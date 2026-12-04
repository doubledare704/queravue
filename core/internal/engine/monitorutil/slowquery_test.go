package monitorutil

import (
	"context"
	"errors"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func reader(kind engine.SlowQuerySourceKind, fingerprint string, err error) SlowQueryReader {
	return SlowQueryReader{Kind: kind, Read: func(context.Context) ([]engine.SlowQuery, error) {
		if err != nil {
			return nil, err
		}
		return []engine.SlowQuery{{Fingerprint: fingerprint}}, nil
	}}
}

func TestReadSlowQueriesKeepsRowsWhenOneSourceFails(t *testing.T) {
	grant := &GrantError{Hint: "pg_read_all_stats"}
	got, err := ReadSlowQueries(t.Context(), engine.SlowQueryRequest{},
		reader(engine.SlowQueryStatementSummary, "", &UnavailableError{Message: "off", Hint: "turn on"}),
		reader(engine.SlowQueryRunning, "r1", nil), reader(engine.SlowQueryProfiler, "", grant))
	if err != nil || len(got) != 1 || got[0].Fingerprint != "r1" {
		t.Fatalf("rows = %v, err = %v", got, err)
	}
}

func TestReadSlowQueriesFailsWhenNoSourceReads(t *testing.T) {
	grant := &GrantError{Hint: "pg_read_all_stats"}
	_, err := ReadSlowQueries(t.Context(), engine.SlowQueryRequest{},
		reader(engine.SlowQueryStatementSummary, "", &UnavailableError{Message: "off"}), reader(engine.SlowQueryRunning, "", grant))
	var unavailable *UnavailableError
	var gotGrant *GrantError
	if !errors.As(err, &unavailable) || !errors.As(err, &gotGrant) {
		t.Fatalf("err = %v", err)
	}
}

func TestReadSlowQueriesSkipsUnrequestedSources(t *testing.T) {
	got, err := ReadSlowQueries(t.Context(), engine.SlowQueryRequest{Sources: []engine.SlowQuerySourceKind{engine.SlowQueryRunning}},
		reader(engine.SlowQueryStatementSummary, "", errors.New("must not run")), reader(engine.SlowQueryRunning, "r1", nil))
	if err != nil || len(got) != 1 {
		t.Fatalf("rows = %v, err = %v", got, err)
	}
}

func TestReadSlowQueriesStopsOnNetworkFailure(t *testing.T) {
	network := &engine.Error{Kind: engine.KindNetwork, Msg: "down"}
	_, err := ReadSlowQueries(t.Context(), engine.SlowQueryRequest{},
		reader(engine.SlowQueryStatementSummary, "", network), reader(engine.SlowQueryRunning, "r1", nil))
	if !IsNetwork(err) {
		t.Fatalf("err = %v", err)
	}
}

func TestProbeSourcesReportsReasons(t *testing.T) {
	check := func(err error) func(context.Context) error { return func(context.Context) error { return err } }
	got, err := ProbeSources(t.Context(),
		SourceProbe{Kind: engine.SlowQuerySlowlog, Name: "ok", Check: check(nil)},
		SourceProbe{Kind: engine.SlowQueryProfiler, Name: "off", Check: check(&UnavailableError{Message: "off"})})
	if err != nil || len(got) != 2 || !got[0].Available || got[1].Available || got[1].Reason == nil {
		t.Fatalf("sources = %+v, err = %v", got, err)
	}
	if _, err := ProbeSources(t.Context(), SourceProbe{Name: "down", Check: check(&engine.Error{Kind: engine.KindNetwork})}); !IsNetwork(err) {
		t.Fatalf("network err = %v", err)
	}
}

func TestProbeSourcesStopsOnContextError(t *testing.T) {
	tests := []struct {
		name string
		err  error
	}{
		{"canceled", context.Canceled},
		{"deadline", context.DeadlineExceeded},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			secondCalled := false
			_, err := ProbeSources(t.Context(),
				SourceProbe{Kind: engine.SlowQuerySlowlog, Name: "first", Check: func(context.Context) error { return tt.err }},
				SourceProbe{Kind: engine.SlowQueryProfiler, Name: "second", Check: func(context.Context) error {
					secondCalled = true
					return nil
				}},
			)
			if !errors.Is(err, tt.err) {
				t.Fatalf("err = %v, want %v", err, tt.err)
			}
			if secondCalled {
				t.Fatal("second probe should not run after context error")
			}
		})
	}

	t.Run("precanceled ctx", func(t *testing.T) {
		ctx, cancel := context.WithCancel(t.Context())
		cancel()
		called := false
		_, err := ProbeSources(ctx, SourceProbe{Kind: engine.SlowQuerySlowlog, Name: "first", Check: func(context.Context) error {
			called = true
			return nil
		}})
		if !errors.Is(err, context.Canceled) {
			t.Fatalf("err = %v, want context.Canceled", err)
		}
		if called {
			t.Fatal("probe should not run when context is already canceled")
		}
	})
}

func TestReadSlowQueriesStopsOnContextError(t *testing.T) {
	tests := []struct {
		name string
		err  error
	}{
		{"canceled", context.Canceled},
		{"deadline", context.DeadlineExceeded},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			secondCalled := false
			_, err := ReadSlowQueries(t.Context(), engine.SlowQueryRequest{},
				reader(engine.SlowQueryStatementSummary, "", tt.err),
				SlowQueryReader{Kind: engine.SlowQueryRunning, Read: func(context.Context) ([]engine.SlowQuery, error) {
					secondCalled = true
					return []engine.SlowQuery{{Fingerprint: "r1"}}, nil
				}},
			)
			if !errors.Is(err, tt.err) {
				t.Fatalf("err = %v, want %v", err, tt.err)
			}
			if secondCalled {
				t.Fatal("second reader should not run after context error")
			}
		})
	}

	t.Run("precanceled ctx", func(t *testing.T) {
		ctx, cancel := context.WithCancel(t.Context())
		cancel()
		called := false
		_, err := ReadSlowQueries(ctx, engine.SlowQueryRequest{},
			SlowQueryReader{Kind: engine.SlowQueryRunning, Read: func(context.Context) ([]engine.SlowQuery, error) {
				called = true
				return nil, nil
			}},
		)
		if !errors.Is(err, context.Canceled) {
			t.Fatalf("err = %v, want context.Canceled", err)
		}
		if called {
			t.Fatal("reader should not run when context is already canceled")
		}
	})
}
