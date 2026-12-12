package tilerun

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/dashboard"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

type fakeConn struct {
	rows  [][]engine.Value
	err   error
	block bool
	ran   []string
}

func (*fakeConn) Ping(context.Context) error { return nil }
func (*fakeConn) ServerInfo(context.Context) (engine.ServerInfo, error) {
	return engine.ServerInfo{}, nil
}
func (*fakeConn) Close() error { return nil }

func (f *fakeConn) Execute(ctx context.Context, _ engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	f.ran = append(f.ran, "plain")
	return f.stream(ctx, sink)
}

func (f *fakeConn) stream(ctx context.Context, sink engine.RowSink) (engine.Summary, error) {
	if f.block {
		<-ctx.Done()
		return engine.Summary{}, &engine.Error{Kind: engine.KindCanceled, Msg: "canceled"}
	}
	if f.err != nil {
		return engine.Summary{}, f.err
	}
	if err := sink.Columns([]engine.Column{{Name: "n", Kind: engine.VText}}); err != nil {
		return engine.Summary{}, err
	}
	for start := 0; start < len(f.rows); start += engine.MaxBatchRows {
		err := sink.Batch(f.rows[start:min(start+engine.MaxBatchRows, len(f.rows))])
		if errors.Is(err, engine.ErrStop) {
			return engine.Summary{HasRows: true}, nil
		}
		if err != nil {
			return engine.Summary{}, err
		}
	}
	return engine.Summary{HasRows: true}, nil
}

type readOnlyConn struct{ *fakeConn }

func (c readOnlyConn) ExecuteReadOnly(ctx context.Context, _ engine.Statement, sink engine.RowSink) (engine.Summary, error) {
	c.ran = append(c.ran, "read-only")
	return c.stream(ctx, sink)
}

type verifier struct {
	readOnly bool
	err      error
}

func (v verifier) AccountIsReadOnly(context.Context) (bool, error) { return v.readOnly, v.err }

type verifiedConn struct {
	*fakeConn
	verifier
}

type verifiedReadOnlyConn struct {
	readOnlyConn
	verifier
}

func textRows(n int, cell string) [][]engine.Value {
	rows := make([][]engine.Value, n)
	for i := range rows {
		rows[i] = []engine.Value{engine.Text(cell)}
	}
	return rows
}

func generous() Bounds {
	return Bounds{Rows: dashboard.MaxRows, Bytes: dashboard.MaxResultBytes, Timeout: time.Second}
}

func TestBoundsForLowersButNeverRaises(t *testing.T) {
	for _, tc := range []struct {
		name               string
		limitRows, timeout uint32
		production         bool
		want               Bounds
	}{
		{"defaults", 0, 0, false, Bounds{dashboard.MaxRows, dashboard.MaxResultBytes, 30 * time.Second}},
		{"production default", 0, 0, true, Bounds{dashboard.MaxRows, dashboard.MaxResultBytes, 10 * time.Second}},
		{"lower rows", 100, 0, false, Bounds{100, dashboard.MaxResultBytes, 30 * time.Second}},
		{"rows above cap", 9000, 0, false, Bounds{dashboard.MaxRows, dashboard.MaxResultBytes, 30 * time.Second}},
		{"lower timeout", 0, 5000, false, Bounds{dashboard.MaxRows, dashboard.MaxResultBytes, 5 * time.Second}},
		{"timeout floor", 0, 10, false, Bounds{dashboard.MaxRows, dashboard.MaxResultBytes, time.Second}},
		{"timeout above default", 0, 60000, false, Bounds{dashboard.MaxRows, dashboard.MaxResultBytes, 30 * time.Second}},
		{"timeout above production cap", 0, 20000, true, Bounds{dashboard.MaxRows, dashboard.MaxResultBytes, 10 * time.Second}},
	} {
		if got := BoundsFor(tc.limitRows, tc.timeout, tc.production); got != tc.want {
			t.Errorf("%s: got %+v, want %+v", tc.name, got, tc.want)
		}
	}
}

func TestRunSQLChoosesTheEnforcedContextOrFailsClosed(t *testing.T) {
	const unavailable = queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE
	for _, tc := range []struct {
		name       string
		conn       func(*fakeConn) engine.Conn
		dialectID  string
		production bool
		wantPath   string
		wantErr    queravuev1.DashboardErrorKind
	}{
		{"enforced", func(f *fakeConn) engine.Conn { return readOnlyConn{f} }, "postgres", false, "read-only", 0},
		{"enforced on production", func(f *fakeConn) engine.Conn { return readOnlyConn{f} }, "postgres", true, "read-only", 0},
		{"no context", func(f *fakeConn) engine.Conn { return f }, "mssql", false, "plain", 0},
		{"no context on production", func(f *fakeConn) engine.Conn { return f }, "duckdb", true, "", unavailable},
		{"verified account on production", func(f *fakeConn) engine.Conn { return verifiedConn{f, verifier{readOnly: true}} }, "mssql", true, "plain", 0},
		{"writer account on production", func(f *fakeConn) engine.Conn { return verifiedConn{f, verifier{}} }, "mssql", true, "", unavailable},
		{"account check fails on production", func(f *fakeConn) engine.Conn { return verifiedConn{f, verifier{err: errors.New("denied")}} }, "mssql", true, "", unavailable},
		{"escapable context on production", func(f *fakeConn) engine.Conn { return readOnlyConn{f} }, "oracle", true, "", unavailable},
		{"escapable context with verified account", func(f *fakeConn) engine.Conn {
			return verifiedReadOnlyConn{readOnlyConn{f}, verifier{readOnly: true}}
		}, "oracle", true, "read-only", 0},
		{"escapable context off production", func(f *fakeConn) engine.Conn { return readOnlyConn{f} }, "oracle", false, "read-only", 0},
	} {
		f := &fakeConn{rows: textRows(3, "x")}
		target := Target{Conn: tc.conn(f), Lexer: sqlsplit.Postgres, DialectID: tc.dialectID, Production: tc.production}
		data, failure := RunSQL(context.Background(), target, "SELECT n FROM t", generous())
		if failure.GetKind() != tc.wantErr {
			t.Errorf("%s: error kind = %v, want %v", tc.name, failure.GetKind(), tc.wantErr)
		}
		if tc.wantPath == "" {
			if len(f.ran) != 0 {
				t.Errorf("%s: ran %v, want nothing", tc.name, f.ran)
			}
			continue
		}
		if len(f.ran) != 1 || f.ran[0] != tc.wantPath || len(data.GetRows()) != 3 {
			t.Errorf("%s: ran %v with %d rows, want %s with 3", tc.name, f.ran, len(data.GetRows()), tc.wantPath)
		}
	}
}

func TestRunSQLRefusesBeforeRunning(t *testing.T) {
	f := &fakeConn{}
	_, failure := RunSQL(context.Background(), Target{Conn: readOnlyConn{f}, Lexer: sqlsplit.Postgres}, "DELETE FROM orders", generous())
	if failure.GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_READ_ONLY || len(f.ran) != 0 {
		t.Fatalf("kind %v, ran %v", failure.GetKind(), f.ran)
	}
}

func TestRunSQLCapsRowsAndBytes(t *testing.T) {
	for _, tc := range []struct {
		name          string
		rows          [][]engine.Value
		bounds        Bounds
		wantRows      int
		wantSeen      uint64
		wantTruncated bool
	}{
		{"under the row cap", textRows(10, "x"), Bounds{Rows: 10, Bytes: 1 << 20, Timeout: time.Second}, 10, 10, false},
		{"over the row cap", textRows(12, "x"), Bounds{Rows: 10, Bytes: 1 << 20, Timeout: time.Second}, 10, 11, true},
		{"over the row cap across batches", textRows(1200, "x"), Bounds{Rows: 600, Bytes: 1 << 20, Timeout: time.Second}, 600, 601, true},
		{"over the byte cap", textRows(10, strings.Repeat("x", 1000)), Bounds{Rows: 100, Bytes: 3000, Timeout: time.Second}, 2, 3, true},
		{"default caps", textRows(dashboard.MaxRows+1, "x"), generous(), dashboard.MaxRows, dashboard.MaxRows + 1, true},
	} {
		f := &fakeConn{rows: tc.rows}
		data, failure := RunSQL(context.Background(), Target{Conn: readOnlyConn{f}, Lexer: sqlsplit.Postgres}, "SELECT n FROM t", tc.bounds)
		if failure != nil {
			t.Fatalf("%s: %v", tc.name, failure)
		}
		if len(data.GetRows()) != tc.wantRows || data.GetRowCountSeen() != tc.wantSeen || data.GetTruncated() != tc.wantTruncated {
			t.Errorf("%s: rows %d seen %d truncated %v, want %d %d %v", tc.name, len(data.GetRows()), data.GetRowCountSeen(), data.GetTruncated(),
				tc.wantRows, tc.wantSeen, tc.wantTruncated)
		}
		if len(data.GetColumns()) != 1 || data.GetExecutedAt() == nil {
			t.Errorf("%s: columns %v executed_at %v", tc.name, data.GetColumns(), data.GetExecutedAt())
		}
	}
}

func TestRunSQLReportsTimeoutCancelAndQueryErrors(t *testing.T) {
	target := func(f *fakeConn) Target { return Target{Conn: readOnlyConn{f}, Lexer: sqlsplit.Postgres} }
	short := Bounds{Rows: 10, Bytes: 1 << 20, Timeout: 20 * time.Millisecond}

	_, failure := RunSQL(context.Background(), target(&fakeConn{block: true}), "SELECT 1", short)
	if failure.GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TIMEOUT {
		t.Errorf("timeout: kind %v", failure.GetKind())
	}

	ctx, cancel := context.WithCancel(context.Background())
	time.AfterFunc(10*time.Millisecond, cancel)
	_, failure = RunSQL(ctx, target(&fakeConn{block: true}), "SELECT 1", generous())
	if failure.GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_QUERY_FAILED {
		t.Errorf("caller cancel: kind %v", failure.GetKind())
	}

	_, failure = RunSQL(context.Background(), target(&fakeConn{err: &engine.Error{Kind: engine.KindSQL, Msg: `relation "nope" does not exist`}}), "SELECT 1", generous())
	if failure.GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_QUERY_FAILED || failure.GetMessage() != `relation "nope" does not exist` {
		t.Errorf("query error: %v", failure)
	}
}
