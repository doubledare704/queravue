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
