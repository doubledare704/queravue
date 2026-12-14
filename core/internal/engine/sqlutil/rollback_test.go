package sqlutil

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"testing"
	"time"
)

type rollbackDriver struct{ rollback func() error }

func (d rollbackDriver) Open(string) (driver.Conn, error) { return rollbackConn(d), nil }

type rollbackConn rollbackDriver

func (rollbackConn) Prepare(string) (driver.Stmt, error) { return nil, errors.New("unsupported") }
func (rollbackConn) Close() error                        { return nil }
func (c rollbackConn) Begin() (driver.Tx, error)         { return rollbackTx(c), nil }

type rollbackTx rollbackConn

func (rollbackTx) Commit() error     { return nil }
func (t rollbackTx) Rollback() error { return t.rollback() }

func beginFakeTx(t *testing.T, name string, rollback func() error) *sql.Tx {
	t.Helper()
	sql.Register(name, rollbackDriver{rollback: rollback})
	db, err := sql.Open(name, "")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	tx, err := db.Begin()
	if err != nil {
		t.Fatal(err)
	}
	return tx
}

func TestRollbackContextReturnsTheRollbackError(t *testing.T) {
	failed := errors.New("rollback failed")
	tx := beginFakeTx(t, "rollback-fails", func() error { return failed })
	if err := RollbackContext(context.Background(), tx); !errors.Is(err, failed) {
		t.Fatalf("err = %v, want %v", err, failed)
	}
}

func TestRollbackContextStopsWaitingWhenContextEnds(t *testing.T) {
	release := make(chan struct{})
	tx := beginFakeTx(t, "rollback-hangs", func() error { <-release; return nil })
	t.Cleanup(func() { close(release) })
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Millisecond)
	defer cancel()
	started := time.Now()
	err := RollbackContext(ctx, tx)
	if !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("err = %v, want deadline exceeded", err)
	}
	if waited := time.Since(started); waited > time.Second {
		t.Fatalf("waited %v for a hung rollback", waited)
	}
}
