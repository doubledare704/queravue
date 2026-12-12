package sqlite

import (
	"context"
	"path/filepath"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestExecuteReadOnlyRefusesWritesAndRestoresTheConnection(t *testing.T) {
	ctx := context.Background()
	c, err := connect(t, map[string]string{ParamPath: filepath.Join(t.TempDir(), "ro.db"), ParamCreateIfMissing: "true"})
	if err != nil {
		t.Fatal(err)
	}
	conn := c.(*Conn)
	mustRun := func(sql string) {
		if _, err := conn.Execute(ctx, engine.Statement{SQL: sql}, &collectSink{}); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	mustRun("CREATE TABLE t (n INTEGER)")
	mustRun("INSERT INTO t VALUES (1)")

	if _, err := conn.ExecuteReadOnly(ctx, engine.Statement{SQL: "INSERT INTO t VALUES (2)"}, &collectSink{}); err == nil {
		t.Fatal("insert inside the read-only context succeeded")
	}
	if _, err := conn.ExecuteReadOnly(ctx, engine.Statement{SQL: "WITH x AS (SELECT 1) DELETE FROM t"}, &collectSink{}); err == nil {
		t.Fatal("delete inside the read-only context succeeded")
	}
	sink := &collectSink{}
	if _, err := conn.ExecuteReadOnly(ctx, engine.Statement{SQL: "SELECT n FROM t"}, sink); err != nil || len(sink.rows) != 1 {
		t.Fatalf("read: %v, rows %v", err, sink.rows)
	}
	mustRun("INSERT INTO t VALUES (3)")
}

func TestExecuteReadOnlyKeepsAQueryOnlySession(t *testing.T) {
	ctx := context.Background()
	c, err := connect(t, map[string]string{ParamPath: filepath.Join(t.TempDir(), "ro.db"), ParamCreateIfMissing: "true"})
	if err != nil {
		t.Fatal(err)
	}
	conn := c.(*Conn)
	if _, err := conn.Execute(ctx, engine.Statement{SQL: "PRAGMA query_only = ON"}, &collectSink{}); err != nil {
		t.Fatal(err)
	}
	for _, sql := range []string{"SELECT 1", "CREATE TABLE t (n INTEGER)"} {
		_, _ = conn.ExecuteReadOnly(ctx, engine.Statement{SQL: sql}, &collectSink{})
		sink := &collectSink{}
		if _, err := conn.Execute(ctx, engine.Statement{SQL: "PRAGMA query_only"}, sink); err != nil || len(sink.rows) != 1 || sink.rows[0][0].Int != 1 {
			t.Fatalf("after %q: query_only = %v (%v)", sql, sink.rows, err)
		}
	}
}
