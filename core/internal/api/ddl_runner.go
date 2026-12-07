package api

import (
	"context"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// DDLTransactionality is implemented by Conns whose DDL transactionality differs from their dialect's.
type DDLTransactionality interface {
	TransactionalDDL() bool
}

const nonTransactionalDDLWarning = "This server limits schema changes inside a transaction, so statements run one at a time. If one fails, the earlier ones stay applied."

// transactionalOn applies the connection's own DDL transactionality to a script; warning is non-empty when it overrides the dialect.
func transactionalOn(sess *session.Session, script sqldialect.Script) (transactional bool, warning string) {
	return transactionalWith(connAllowsTransactionalDDL(sess.Conn), script)
}

func connAllowsTransactionalDDL(c engine.Conn) bool {
	t, ok := engine.As[DDLTransactionality](c)
	return !ok || t.TransactionalDDL()
}

func transactionalWith(connAllows bool, script sqldialect.Script) (transactional bool, warning string) {
	if !connAllows {
		if script.Transactional {
			return false, nonTransactionalDDLWarning
		}
		return false, ""
	}
	return script.Transactional, ""
}

// runStatements executes in one transaction or one by one, recording each statement in history; it returns how many ran.
func runStatements(ctx context.Context, h *history.Store, sess *session.Session, ex engine.Executor, stmts []sqldialect.Statement, transactional bool) (uint32, error) {
	if !transactional {
		var done uint32
		for _, st := range stmts {
			if err := executeRecorded(ctx, h, sess, ex, st); err != nil {
				return done, err
			}
			done++
		}
		return done, nil
	}
	err := sqlutil.RunTransaction(ctx, ex, sess.Dialect.Begin(), func(txCtx context.Context) error {
		for _, st := range stmts {
			if err := executeRecorded(txCtx, h, sess, ex, st); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return 0, err
	}
	return uint32(len(stmts)), nil //nolint:gosec // statement count is small
}

func executeRecorded(ctx context.Context, h *history.Store, sess *session.Session, ex engine.Executor, st sqldialect.Statement) error {
	started := time.Now()
	_, err := ex.Execute(ctx, engine.Statement{SQL: st.SQL}, discardSink{})
	recordHistory(h, sess.ConnectionID, st.SQL, started, 0, err)
	return err
}
