package enginetest

import (
	"context"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// ReadOnlyFixture describes the ADR 0038 §3 check for one engine.
type ReadOnlyFixture struct {
	Setup, Teardown []string
	// Read returns at least one row inside the read-only context.
	Read string
	// Writes must each fail inside the read-only context, including a
	// SELECT that calls a function which writes.
	Writes []string
	// Count returns one integer: the rows in the fixture table.
	Count string
	// WantCount is Count after the refused writes.
	WantCount int64
	// AfterWrite must succeed once the context has ended.
	AfterWrite string
}

// RunReadOnly checks that the target connection's ExecuteReadOnly reads, refuses every write,
// changes nothing and leaves the connection writable.
func RunReadOnly(t *testing.T, tg Target, f ReadOnlyFixture) {
	t.Helper()
	conn := tg.connect(t)
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	ex, _ := engine.As[engine.Executor](conn)
	ro, ok := engine.As[engine.ReadOnlyExecutor](conn)
	if ex == nil || !ok {
		t.Fatal("connection does not implement Executor and ReadOnlyExecutor")
	}
	run := func(sql string) *rowCollector {
		t.Helper()
		sink := &rowCollector{}
		if _, err := ex.Execute(ctx, engine.Statement{SQL: sql}, sink); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
		return sink
	}
	t.Cleanup(func() {
		for _, sql := range f.Teardown {
			_, _ = ex.Execute(context.Background(), engine.Statement{SQL: sql}, &rowCollector{})
		}
	})
	for _, sql := range f.Setup {
		run(sql)
	}
	read := &rowCollector{}
	if _, err := ro.ExecuteReadOnly(ctx, engine.Statement{SQL: f.Read}, read); err != nil || len(read.rows) == 0 {
		t.Fatalf("read %q: %v, %d rows", f.Read, err, len(read.rows))
	}
	for _, sql := range f.Writes {
		if _, err := ro.ExecuteReadOnly(ctx, engine.Statement{SQL: sql}, &rowCollector{}); err == nil {
			t.Errorf("write %q succeeded inside the read-only context", sql)
		}
	}
	if got := run(f.Count).rows[0][0].Int; got != f.WantCount {
		t.Errorf("count after refused writes = %d, want %d", got, f.WantCount)
	}
	run(f.AfterWrite)
}

type rowCollector struct{ rows [][]engine.Value }

func (*rowCollector) Columns([]engine.Column) error { return nil }
func (c *rowCollector) Batch(rows [][]engine.Value) error {
	for _, r := range rows {
		c.rows = append(c.rows, append([]engine.Value(nil), r...))
	}
	return nil
}
