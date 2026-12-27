package sqlite

import (
	"context"
	"reflect"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestExecuteDateColumns(t *testing.T) {
	ex := newExec(t)
	ctx := context.Background()
	run := func(sql string, params ...engine.Value) *collectSink {
		t.Helper()
		s := &collectSink{}
		if _, err := ex.Execute(ctx, engine.Statement{SQL: sql, Params: params}, s); err != nil {
			t.Fatal(err)
		}
		return s
	}
	run("CREATE TABLE t (d DATE PRIMARY KEY, dt DATETIME, ts TIMESTAMP, timed DATE)")
	run("INSERT INTO t VALUES ('1929-10-21', '1929-10-21', '1929-10-21 00:00:00', '1929-10-21 13:45:00')")

	row := run("SELECT * FROM t").rows[0]
	midnight := engine.Timestamptz(time.Date(1929, 10, 21, 0, 0, 0, 0, time.UTC))
	want := []engine.Value{engine.Text("1929-10-21"), midnight, midnight, engine.Timestamptz(time.Date(1929, 10, 21, 13, 45, 0, 0, time.UTC))}
	if !reflect.DeepEqual(row, want) {
		t.Fatalf("row = %+v", row)
	}
	if got := run("SELECT COUNT(*) FROM t WHERE d = ?", row[0]).rows[0][0]; got.Int != 1 {
		t.Errorf("date key does not round-trip: %+v", got)
	}
}
