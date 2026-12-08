package datacompare

import (
	"context"
	"errors"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func openSQLite(t testing.TB) engine.Conn {
	t.Helper()
	conn, err := sqlite.New().Connect(t.Context(), engine.Config{EngineID: sqlite.ID, Params: map[string]string{
		sqlite.ParamPath: filepath.Join(t.TempDir(), "data.db"), sqlite.ParamCreateIfMissing: "true",
	}}, engine.Secret{})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	return conn
}

const itemsDDL = "CREATE TABLE items (id BIGINT PRIMARY KEY, name VARCHAR(40), qty INT)"

func seedSQLite(t testing.TB, d divergence) (source, target engine.Conn) {
	t.Helper()
	source, target = openSQLite(t), openSQLite(t)
	mustExec(t, source, append([]string{itemsDDL}, d.insertStatements("items", d.sourceRows)...)...)
	mustExec(t, target, append([]string{itemsDDL}, d.insertStatements("items", d.targetRows)...)...)
	return source, target
}

func itemsPair() *pb.TablePair {
	return &pb.TablePair{Source: &pb.TableRef{Table: "items"}, Target: &pb.TableRef{Table: "items"}}
}

func TestSQLiteCountsMatchGeneratedDivergence(t *testing.T) {
	d := generateDivergence(1, 25000)
	source, target := seedSQLite(t, d)
	got, err := runPair(t, endpoint(t, sqlite.ID, source, itemsPair().Source), endpoint(t, sqlite.ID, target, itemsPair().Target), itemsPair())
	if err != nil {
		t.Fatal(err)
	}
	if got != d.want {
		t.Fatalf("counts %+v, generated %+v", got, d.want)
	}
}

func TestSQLiteRefusals(t *testing.T) {
	source, target := openSQLite(t), openSQLite(t)
	mustExec(t, source, itemsDDL)
	mustExec(t, target, "CREATE TABLE items (id BIGINT PRIMARY KEY, name VARCHAR(40), qty INT, extra TEXT)")
	_, err := runPair(t, endpoint(t, sqlite.ID, source, itemsPair().Source), endpoint(t, sqlite.ID, target, itemsPair().Target), itemsPair())
	if !errors.Is(err, datadiff.ErrUnmappedColumns) {
		t.Fatalf("want UNMAPPED_COLUMNS, got %v", err)
	}
	spec := itemsPair()
	spec.IgnoredTargetColumns = []string{"extra"}
	if _, err := runPair(t, endpoint(t, sqlite.ID, source, spec.Source), endpoint(t, sqlite.ID, target, spec.Target), spec); err != nil {
		t.Fatalf("ignored column: %v", err)
	}
	mustExec(t, source, "CREATE TABLE slugs (slug VARCHAR(20) PRIMARY KEY, qty INT)")
	mustExec(t, target, "CREATE TABLE slugs (slug VARCHAR(20) PRIMARY KEY, qty INT)")
	slugs := &pb.TablePair{Source: &pb.TableRef{Table: "slugs"}, Target: &pb.TableRef{Table: "slugs"}}
	if _, err := runPair(t, endpoint(t, sqlite.ID, source, slugs.Source), endpoint(t, "postgres", target, slugs.Target), slugs); !errors.Is(err, datadiff.ErrTypesNotComparable) {
		t.Fatalf("want text-key refusal, got %v", err)
	}
}

func TestSQLiteToleranceReclassifiesChanged(t *testing.T) {
	source, target := openSQLite(t), openSQLite(t)
	ddl := "CREATE TABLE readings (id BIGINT PRIMARY KEY, level DOUBLE)"
	mustExec(t, source, ddl, "INSERT INTO readings VALUES (1, 1.0), (2, 2.0), (3, 3.0)")
	mustExec(t, target, ddl, "INSERT INTO readings VALUES (1, 1.0004), (2, 2.5), (3, 3.0)")
	spec := &pb.TablePair{
		Source: &pb.TableRef{Table: "readings"}, Target: &pb.TableRef{Table: "readings"}, Tolerances: map[string]float64{"level": 0.001},
	}
	got, err := runPair(t, endpoint(t, sqlite.ID, source, spec.Source), endpoint(t, sqlite.ID, target, spec.Target), spec)
	if err != nil {
		t.Fatal(err)
	}
	if want := (datadiff.Counts{Changed: 1, Same: 2}); got != want {
		t.Fatalf("counts %+v, want %+v", got, want)
	}
}

func TestThrottleWaitsForRowsRead(t *testing.T) {
	throttle := NewThrottle(1000)
	start := time.Now()
	if err := throttle.Wait(t.Context(), 50); err != nil {
		t.Fatal(err)
	}
	if elapsed := time.Since(start); elapsed < 40*time.Millisecond {
		t.Fatalf("50 rows at 1000/s waited only %v", elapsed)
	}
	if err := NewThrottle(0).Wait(t.Context(), 1e9); err != nil {
		t.Fatal(err)
	}
}

type recordingExecutor struct{ statements []string }

func (r *recordingExecutor) Execute(_ context.Context, stmt engine.Statement, _ engine.RowSink) (engine.Summary, error) {
	r.statements = append(r.statements, stmt.SQL)
	return engine.Summary{}, nil
}

func TestProductionOpensReadOnlyTransactionAndRollsBack(t *testing.T) {
	for _, tc := range []struct {
		dialect    sqldialect.Dialect
		production bool
		want       []string
	}{
		{sqldialect.For(sqlsplit.Postgres), true, []string{"BEGIN READ ONLY", "ROLLBACK"}},
		{sqldialect.For(sqlsplit.MySQL), true, []string{"START TRANSACTION READ ONLY", "ROLLBACK"}},
		{sqldialect.For(sqlsplit.Postgres), false, nil},
	} {
		recorder := &recordingExecutor{}
		side := sqlSide{
			Endpoint: Endpoint{Dialect: tc.dialect, Production: tc.production, Begin: noBegin},
			executor: recorder,
		}
		end, err := side.beginReadOnly(t.Context())
		if err != nil {
			t.Fatal(err)
		}
		end()
		if !slices.Equal(recorder.statements, tc.want) {
			t.Errorf("%s production=%v ran %v, want %v", tc.dialect.ID(), tc.production, recorder.statements, tc.want)
		}
	}
}

func noBegin(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil }

func TestProductionSideWaitsAfterEveryBatch(t *testing.T) {
	d := generateDivergence(2, 1200)
	source, target := seedSQLite(t, d)
	var waits []int
	var total time.Duration
	src := endpoint(t, sqlite.ID, source, itemsPair().Source)
	src.Production = true
	src.Throttle = &Throttle{rowsPerSecond: 1000, sleep: func(_ context.Context, wait time.Duration) error {
		waits = append(waits, 1)
		total += wait
		return nil
	}}
	got, err := runPair(t, src, endpoint(t, sqlite.ID, target, itemsPair().Target), itemsPair())
	if err != nil || got != d.want {
		t.Fatalf("counts %+v err %v, generated %+v", got, err, d.want)
	}
	if want := time.Duration(len(d.sourceRows)) * time.Millisecond; total != want {
		t.Fatalf("throttled %v for %d rows, want %v", total, len(d.sourceRows), want)
	}
	if len(waits) < 3 {
		t.Fatalf("only %d waits, expected one per batch", len(waits))
	}
}

func TestCancelLeavesNoSpillFile(t *testing.T) {
	d := generateDivergence(3, 25000)
	source, target := seedSQLite(t, d)
	pair, err := NewPair(t.Context(), itemsPair(), endpoint(t, sqlite.ID, source, itemsPair().Source), endpoint(t, sqlite.ID, target, itemsPair().Target))
	if err != nil {
		t.Fatal(err)
	}
	stateDir := t.TempDir()
	ctx, cancel := context.WithCancel(t.Context())
	store, err := datadiff.CreateStore(ctx, stateDir, 0)
	if err != nil {
		t.Fatal(err)
	}
	_, err = Run(ctx, store, 0, pair, func(uint64, uint64) error { cancel(); return ctx.Err() })
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("want cancellation, got %v", err)
	}
	deadline := time.Now().Add(3 * time.Second)
	for {
		files, _ := filepath.Glob(filepath.Join(stateDir, "data-diff", "*"))
		if len(files) == 0 {
			return
		}
		if time.Now().After(deadline) {
			t.Fatalf("spill files left: %v", files)
		}
		time.Sleep(20 * time.Millisecond)
	}
}

func TestRowValuesStayOutOfErrors(t *testing.T) {
	const canary = "CANARY-7f3a91"
	source, target := openSQLite(t), openSQLite(t)
	mustExec(t, source, "CREATE TABLE items (id BIGINT PRIMARY KEY, qty INT)", "INSERT INTO items VALUES (1, '"+canary+"')")
	mustExec(t, target, "CREATE TABLE items (id BIGINT PRIMARY KEY, qty INT)")
	_, err := runPair(t, endpoint(t, sqlite.ID, source, itemsPair().Source), endpoint(t, sqlite.ID, target, itemsPair().Target), itemsPair())
	if err == nil {
		t.Fatal("expected the unencodable value to fail the run")
	}
	if strings.Contains(err.Error(), canary) {
		t.Fatalf("error carries a row value: %v", err)
	}
}

func TestCharKeysKeepTrailingSpacesOnSQLite(t *testing.T) {
	source, target := openSQLite(t), openSQLite(t)
	ddl := "CREATE TABLE codes (code CHAR(4) PRIMARY KEY, qty INT)"
	mustExec(t, source, ddl, "INSERT INTO codes VALUES ('a', 1), ('a ', 2)")
	mustExec(t, target, ddl, "INSERT INTO codes VALUES ('a', 1), ('a ', 3)")
	spec := &pb.TablePair{Source: &pb.TableRef{Table: "codes"}, Target: &pb.TableRef{Table: "codes"}}
	got, err := runPair(t, endpoint(t, sqlite.ID, source, spec.Source), endpoint(t, sqlite.ID, target, spec.Target), spec)
	if err != nil {
		t.Fatal(err)
	}
	if want := (datadiff.Counts{Changed: 1, Same: 1}); got != want {
		t.Fatalf("counts %+v, want %+v", got, want)
	}
}

func TestMongoRowsRejectBadKeys(t *testing.T) {
	pair := &mongoPair{}
	if _, err := pair.Rows(t.Context(), datadiff.Source, [][]string{{}}); !errors.Is(err, datadiff.ErrKeyMissing) {
		t.Fatalf("empty key: %v", err)
	}
	if _, err := pair.Rows(t.Context(), datadiff.Source, [][]string{{`1]}},{"x":{"$in":[2`}}); !errors.Is(err, datadiff.ErrInvalid) {
		t.Fatalf("injected key: %v", err)
	}
}

func TestParseKeyValueRejectsBadText(t *testing.T) {
	for kind, text := range map[engine.ValueKind]string{engine.VInt: "abc", engine.VBool: "yes", engine.VUUID: "nope"} {
		if _, err := datadiff.ParseKeyValue(text, kind); err == nil {
			t.Errorf("kind %d accepted %q", kind, text)
		}
	}
}
