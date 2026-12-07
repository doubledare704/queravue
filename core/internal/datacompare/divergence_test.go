package datacompare

import (
	"context"
	"fmt"
	"math/rand/v2"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

type divergence struct {
	want datadiff.Counts
	// sourceRows and targetRows hold the generated tables as (id, name, qty).
	sourceRows, targetRows [][3]string
}

// generateDivergence seeds two tables and records the counts its mutations produced.
// Source ids are even, so target-only rows (odd ids) interleave with every chunk.
func generateDivergence(seed uint64, rows int) divergence {
	rng := rand.New(rand.NewPCG(seed, 7))
	var d divergence
	for i := 1; i <= rows; i++ {
		id := fmt.Sprint(i * 2)
		row := [3]string{id, "name" + id, fmt.Sprint(i % 97)}
		d.sourceRows = append(d.sourceRows, row)
		switch roll := rng.IntN(100); {
		case roll < 3:
			d.want.OnlySource++
		case roll < 7:
			changed := row
			changed[2] = fmt.Sprint(1000 + i)
			d.targetRows = append(d.targetRows, changed)
			d.want.Changed++
		default:
			d.targetRows = append(d.targetRows, row)
			d.want.Same++
		}
		if rng.IntN(100) < 4 {
			odd := fmt.Sprint(i*2 + 1)
			d.targetRows = append(d.targetRows, [3]string{odd, "extra" + odd, "1"})
			d.want.OnlyTarget++
		}
	}
	return d
}

func (d divergence) insertStatements(table string, rows [][3]string) []string {
	var statements []string
	for start := 0; start < len(rows); start += 400 {
		var values []string
		for _, row := range rows[start:min(start+400, len(rows))] {
			values = append(values, fmt.Sprintf("(%s, '%s', %s)", row[0], row[1], row[2]))
		}
		statements = append(statements, "INSERT INTO "+table+" (id, name, qty) VALUES "+strings.Join(values, ", "))
	}
	return statements
}

func mustExec(t testing.TB, conn engine.Conn, statements ...string) {
	t.Helper()
	executor, ok := engine.As[engine.Executor](conn)
	if !ok {
		t.Fatal("connection cannot execute")
	}
	for _, statement := range statements {
		if _, err := executor.Execute(t.Context(), engine.Statement{SQL: statement}, nullSink{}); err != nil {
			t.Fatalf("%.60s: %v", statement, err)
		}
	}
}

type nullSink struct{}

func (nullSink) Columns([]engine.Column) error { return nil }
func (nullSink) Batch([][]engine.Value) error  { return nil }

func endpoint(t testing.TB, engineID string, conn engine.Conn, table *pb.TableRef) Endpoint {
	t.Helper()
	dialect, _ := sqldialect.Of(conn)
	return Endpoint{
		EngineID: engineID, Conn: conn, Dialect: dialect, Table: table,
		Begin: func(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil },
	}
}

func runPair(t testing.TB, source, target Endpoint, spec *pb.TablePair) (datadiff.Counts, error) {
	t.Helper()
	pair, err := NewPair(t.Context(), spec, source, target)
	if err != nil {
		return datadiff.Counts{}, err
	}
	store, err := datadiff.CreateStore(t.Context(), t.TempDir(), 0)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	return Run(t.Context(), store, 0, pair, func(uint64, uint64) error { return nil })
}
