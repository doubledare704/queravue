package oracle

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var _ engine.Executor = (*Conn)(nil)

type queryRunner interface {
	ExecContext(ctx context.Context, query string, args ...any) (sql.Result, error)
	QueryContext(ctx context.Context, query string, args ...any) (*sql.Rows, error)
	QueryRowContext(ctx context.Context, query string, args ...any) *sql.Row
}

// Execute implements engine.Executor. Rows are read from the network as the
// sink consumes them. Cancelling ctx makes the driver send a break to the
// server, which ends the statement with ORA-01013 and leaves the session
// usable.
//
// Oracle starts transactions implicitly and the driver commits after every
// statement, so SET TRANSACTION, COMMIT and ROLLBACK are turned into a driver
// transaction held on the connection.
func (c *Conn) Execute(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (sum engine.Summary, err error) {
	start := time.Now()
	defer func() {
		sum.Duration = time.Since(start)
		if r := recover(); r != nil {
			slog.Error("oracle: execute panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("oracle: execute panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: ID, Op: "execute", Msg: "internal error while running the statement"}
		}
	}()
	conn, err := c.live("execute")
	if err != nil {
		return sum, err
	}
	text := withoutTerminator(stmt.SQL)
	if handled, err := c.transactionControl(ctx, conn, text); handled {
		return sum, err
	}
	args, err := toArgs(stmt.Params)
	if err != nil {
		return sum, &engine.Error{Kind: engine.KindInvalidConfig, Engine: ID, Op: "execute", Msg: err.Error()}
	}
	runner := c.runner(conn)

	if !returnsRows(text) {
		res, err := runner.ExecContext(ctx, text, args...)
		if err != nil {
			return sum, c.execError(ctx, err)
		}
		sum.RowsAffected, _ = res.RowsAffected()
		return sum, nil
	}

	qctx, cancelQuery := context.WithCancel(ctx)
	defer cancelQuery()

	rows, err := runner.QueryContext(qctx, text, args...)
	if err != nil {
		return sum, c.execError(ctx, err)
	}
	defer func() { _ = rows.Close() }()
	return c.stream(ctx, rows, cancelQuery, sink, sum)
}

func (c *Conn) stream(ctx context.Context, rows *sql.Rows, cancelQuery context.CancelFunc, sink engine.RowSink, sum engine.Summary) (engine.Summary, error) {
	cts, err := rows.ColumnTypes()
	if err != nil {
		return sum, c.execError(ctx, err)
	}
	kinds := make([]engine.ValueKind, len(cts))
	natives := make([]string, len(cts))
	cols := make([]engine.Column, len(cts))
	for i, ct := range cts {
		precision, scale, hasSize := ct.DecimalSize()
		natives[i] = nativeName(ct.DatabaseTypeName())
		kinds[i] = columnKind(natives[i], precision, scale, hasSize && scale != 255)
		cols[i] = engine.Column{Name: ct.Name(), TypeName: strings.ToLower(natives[i]), Kind: kinds[i]}
	}
	sum.HasRows = true
	if err := sink.Columns(cols); err != nil {
		return finish(rows, cancelQuery, sum, err)
	}

	vals := make([]any, len(cts))
	dest := make([]any, len(cts))
	for i := range vals {
		dest[i] = &vals[i]
	}
	batch := sqlutil.NewRowBatcher(len(cts))
	for rows.Next() {
		if err := rows.Scan(dest...); err != nil {
			sum.RowsRead = batch.RowsRead()
			return sum, c.execError(ctx, err)
		}
		row := batch.NextRow()
		for i, v := range vals {
			row[i] = convert(kinds[i], natives[i], v)
		}
		if err := batch.Commit(sink); err != nil {
			sum.RowsRead = batch.RowsRead()
			return finish(rows, cancelQuery, sum, err)
		}
	}
	if err := rows.Err(); err != nil {
		sum.RowsRead = batch.RowsRead()
		return sum, c.execError(ctx, err)
	}
	if err := batch.Flush(sink); err != nil {
		sum.RowsRead = batch.RowsRead()
		return finish(rows, cancelQuery, sum, err)
	}
	sum.RowsRead = batch.RowsRead()
	return sum, nil
}

func finish(rows *sql.Rows, cancelQuery context.CancelFunc, sum engine.Summary, sinkErr error) (engine.Summary, error) {
	cancelQuery()
	_ = rows.Close()
	if errors.Is(sinkErr, engine.ErrStop) {
		return sum, nil
	}
	return sum, sinkErr
}

func (c *Conn) runner(conn *sql.Conn) queryRunner {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.tx != nil {
		return c.tx
	}
	return conn
}

// transactionControl handles the statements that start or end a transaction
// and reports whether text was one of them.
func (c *Conn) transactionControl(ctx context.Context, conn *sql.Conn, text string) (bool, error) {
	words := sqlutil.LeadingWords(text, 3)
	switch {
	case len(words) >= 2 && words[0] == "SET" && words[1] == "TRANSACTION":
		return true, c.beginTransaction(conn)
	case len(words) == 1 && words[0] == "COMMIT":
		return true, c.endTransaction(ctx, true)
	case len(words) == 1 && words[0] == "ROLLBACK":
		return true, c.endTransaction(ctx, false)
	}
	return false, nil
}

func (c *Conn) beginTransaction(conn *sql.Conn) error {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.tx != nil {
		return nil
	}
	// The transaction outlives the request that opened it, so it takes no request context.
	tx, err := conn.BeginTx(context.Background(), nil)
	if err != nil {
		return classify("begin", err, c.secret)
	}
	c.tx = tx
	return nil
}

func (c *Conn) endTransaction(ctx context.Context, commit bool) error {
	c.mu.Lock()
	tx := c.tx
	c.tx = nil
	c.mu.Unlock()
	if tx == nil {
		return nil
	}
	if commit {
		if err := tx.Commit(); err != nil {
			return classify("commit", err, c.secret)
		}
		return nil
	}
	cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), rollbackTimeout)
	defer cancel()
	if err := sqlutil.RollbackContext(cleanup, tx); err != nil {
		return classify("rollback", err, c.secret)
	}
	return nil
}

// execError classifies a statement failure.
func (c *Conn) execError(ctx context.Context, err error) error {
	if ctx.Err() != nil || errors.Is(err, context.Canceled) {
		return &engine.Error{Kind: engine.KindCanceled, Engine: ID, Op: "execute", Msg: "statement cancelled", Err: err}
	}
	e := classify("execute", err, c.secret)
	if e.Kind == engine.KindCanceled {
		e.Msg = "statement cancelled"
	}
	return e
}

// withoutTerminator drops the ";" or "/" that ends a statement, which the
// server rejects, but keeps the ";" a PL/SQL block needs.
func withoutTerminator(text string) string {
	ranges := sqlsplit.Split(sqlsplit.Oracle, text)
	if len(ranges) == 1 {
		return ranges[0].Text(text)
	}
	return strings.TrimSpace(text)
}

func returnsRows(text string) bool {
	switch sqlutil.LeadingWord(text) {
	case "SELECT", "WITH", "VALUES", "TABLE":
		return true
	}
	return false
}
