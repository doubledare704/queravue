package sqlutil

import (
	"errors"
	"reflect"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

type captureSink struct {
	batches [][][]engine.Value
	err     error
}

func (s *captureSink) Columns(_ []engine.Column) error { return nil }

func (s *captureSink) Batch(rows [][]engine.Value) error {
	cp := make([][]engine.Value, len(rows))
	for i, r := range rows {
		rowCopy := make([]engine.Value, len(r))
		copy(rowCopy, r)
		cp[i] = rowCopy
	}
	s.batches = append(s.batches, cp)
	return s.err
}

type noopSink struct{}

func (noopSink) Columns(_ []engine.Column) error { return nil }
func (noopSink) Batch(_ [][]engine.Value) error  { return nil }

func TestRowBatcherBatchesAndReusesSlab(t *testing.T) {
	sink := &captureSink{}
	b := NewRowBatcher(2)

	if err := b.Flush(sink); err != nil {
		t.Fatalf("empty flush: %v", err)
	}
	if len(sink.batches) != 0 || b.RowsRead() != 0 {
		t.Fatalf("empty flush delivered %d batches, %d rows", len(sink.batches), b.RowsRead())
	}

	total := engine.MaxBatchRows*2 + 7
	var firstAddr *engine.Value
	for i := range total {
		row := b.NextRow()
		if i == 0 {
			firstAddr = &row[0]
		}
		if i == engine.MaxBatchRows && &row[0] != firstAddr {
			t.Fatalf("expected slab reuse across batches")
		}
		row[0] = engine.Int(int64(i))
		row[1] = engine.Text("v")
		if err := b.Commit(sink); err != nil {
			t.Fatalf("commit %d: %v", i, err)
		}
	}
	if err := b.Flush(sink); err != nil {
		t.Fatalf("final flush: %v", err)
	}

	if got := len(sink.batches); got != 3 {
		t.Fatalf("batch count = %d, want 3", got)
	}
	if len(sink.batches[0]) != engine.MaxBatchRows || len(sink.batches[1]) != engine.MaxBatchRows || len(sink.batches[2]) != 7 {
		t.Fatalf("batch sizes = %d, %d, %d", len(sink.batches[0]), len(sink.batches[1]), len(sink.batches[2]))
	}
	if b.RowsRead() != int64(total) {
		t.Fatalf("RowsRead = %d, want %d", b.RowsRead(), total)
	}
	if got := sink.batches[2][6][0].Int; got != int64(total-1) {
		t.Fatalf("last row value = %d, want %d", got, total-1)
	}
}

func TestRowBatcherSinkErrorAndZeroCols(t *testing.T) {
	wantErr := errors.New("stop")
	sink := &captureSink{err: wantErr}
	b := NewRowBatcher(0)
	_ = b.NextRow()
	if err := b.Commit(sink); err != nil {
		t.Fatalf("commit before full: %v", err)
	}
	if err := b.Flush(sink); !errors.Is(err, wantErr) {
		t.Fatalf("flush err = %v, want %v", err, wantErr)
	}
	if b.RowsRead() != 1 {
		t.Fatalf("RowsRead = %d, want 1", b.RowsRead())
	}
}

func TestRowBatcherZeroAllocsPerRow(t *testing.T) {
	b := NewRowBatcher(3)
	var sink noopSink
	allocs := testing.AllocsPerRun(5, func() {
		for range engine.MaxBatchRows {
			row := b.NextRow()
			row[0] = engine.Int(1)
			row[1] = engine.Bool(true)
			row[2] = engine.Null()
			_ = b.Commit(sink)
		}
	})
	if allocs != 0 {
		t.Errorf("allocs per full batch = %v, want 0", allocs)
	}
}

func TestToArgsAndAppendArgs(t *testing.T) {
	ts := time.Date(2026, 4, 5, 6, 7, 8, 123000000, time.UTC)
	vals := []engine.Value{
		engine.Null(),
		engine.Bool(true),
		engine.Int(42),
		engine.Float(3.5),
		engine.Decimal("99.95"),
		engine.Text("hi"),
		engine.JSON(`{"a":1}`),
		engine.UUID("550e8400-e29b-41d4-a716-446655440000"),
		engine.Bytes([]byte{1, 2}),
		engine.Timestamptz(ts),
	}

	got, err := ToArgs(vals)
	if err != nil {
		t.Fatalf("ToArgs: %v", err)
	}
	want := []any{nil, true, int64(42), 3.5, "99.95", "hi", `{"a":1}`, "550e8400-e29b-41d4-a716-446655440000", []byte{1, 2}, ts}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("ToArgs = %#v, want %#v", got, want)
	}

	fmtTime := func(tm time.Time) any { return tm.UTC().Format("2006-01-02 15:04:05.999999") }
	gotWithTime, err := ToArgsWithTime([]engine.Value{engine.Timestamptz(ts)}, fmtTime)
	if err != nil {
		t.Fatalf("ToArgsWithTime: %v", err)
	}
	if !reflect.DeepEqual(gotWithTime, []any{"2026-04-05 06:07:08.123"}) {
		t.Errorf("ToArgsWithTime = %#v", gotWithTime)
	}

	dst := make([]any, 0, 4)
	dst, err = AppendArgs(dst, []engine.Value{engine.Int(1), engine.Text("a")})
	if err != nil {
		t.Fatalf("AppendArgs 1: %v", err)
	}
	dst, err = AppendArgs(dst, []engine.Value{engine.Int(2), engine.Text("b")})
	if err != nil {
		t.Fatalf("AppendArgs 2: %v", err)
	}
	if !reflect.DeepEqual(dst, []any{int64(1), "a", int64(2), "b"}) {
		t.Errorf("AppendArgs = %#v", dst)
	}

	if _, err := ToArgs([]engine.Value{engine.Int(1), engine.Array(nil)}); err == nil {
		t.Error("expected error for VArray")
	}
}

func TestRollbackWithTimeoutRecoversPanic(_ *testing.T) {
	RollbackWithTimeout(nil, 50*time.Millisecond)
}

func TestLeadingWords(t *testing.T) {
	wordTests := []struct {
		sql      string
		want     string
		wantHash string
	}{
		{"select 1", "SELECT", "SELECT"},
		{"  (SELECT 1)", "SELECT", "SELECT"},
		{"-- line comment\ninsert into t values (1)", "INSERT", "INSERT"},
		{"/* block */ update t set a = 1", "UPDATE", "UPDATE"},
		{"# hash comment\nSELECT 1", "", "SELECT"},
		{"-- only comment", "", ""},
		{"/* unclosed", "", ""},
		{"", "", ""},
	}
	for _, tc := range wordTests {
		if got := LeadingWord(tc.sql); got != tc.want {
			t.Errorf("LeadingWord(%q) = %q, want %q", tc.sql, got, tc.want)
		}
		if got := LeadingWordHash(tc.sql); got != tc.wantHash {
			t.Errorf("LeadingWordHash(%q) = %q, want %q", tc.sql, got, tc.wantHash)
		}
	}

	if got := LeadingWords("/* x */ set  transaction read write", 3); !reflect.DeepEqual(got, []string{"SET", "TRANSACTION", "READ"}) {
		t.Errorf("LeadingWords = %v", got)
	}
	if got := LeadingWords("commit", 3); !reflect.DeepEqual(got, []string{"COMMIT"}) {
		t.Errorf("LeadingWords(commit) = %v", got)
	}
}
