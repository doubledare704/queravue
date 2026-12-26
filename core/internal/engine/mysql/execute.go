package mysql

import (
	"bytes"
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	drv "github.com/go-sql-driver/mysql"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var _ engine.Executor = (*Conn)(nil)

// killTimeout bounds the KILL QUERY side request.
const killTimeout = 5 * time.Second

// Execute implements engine.Executor. Rows are read from the socket as the
// sink consumes them; nothing buffers the full result.
//
// Cancelling ctx (or the sink returning an error) sends KILL QUERY on a
// second connection. The statement itself runs on a context that is not
// cancelled by ctx, because the driver reacts to cancellation by closing the
// socket, which would leave the query running and lose the session.
func (c *Conn) Execute(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (sum engine.Summary, err error) {
	start := time.Now()
	defer func() {
		sum.Duration = time.Since(start)
		if r := recover(); r != nil {
			slog.Error("mysql: execute panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("mysql: execute panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: c.id, Op: "execute", Msg: "internal error while running the statement"}
		}
	}()
	conn, err := c.live("execute")
	if err != nil {
		return sum, err
	}
	args, err := sqlutil.ToArgsWithTime(stmt.Params, formatTime)
	if err != nil {
		return sum, &engine.Error{Kind: engine.KindInvalidConfig, Engine: c.id, Op: "execute", Msg: err.Error()}
	}

	cancelled, err := c.runWithCancel(ctx, c.connID, "execute", func(qctx context.Context, kill func()) error {
		if !returnsRows(stmt.SQL) {
			res, err := conn.ExecContext(qctx, stmt.SQL, args...)
			if err != nil {
				return c.execError(ctx, err)
			}
			sum.RowsAffected, _ = res.RowsAffected()
			return nil
		}

		rows, err := conn.QueryContext(qctx, stmt.SQL, args...)
		if err != nil {
			return c.execError(ctx, err)
		}
		defer func() { _ = rows.Close() }()

		cts, err := rows.ColumnTypes()
		if err != nil {
			return c.execError(ctx, err)
		}
		var colMeta []columnMeta
		if len(cts) > 0 {
			cols := make([]engine.Column, len(cts))
			colMeta = make([]columnMeta, len(cts))
			for i, ct := range cts {
				tn := ct.DatabaseTypeName()
				meta := columnMetaOf(tn)
				colMeta[i] = meta
				cols[i] = engine.Column{Name: ct.Name(), TypeName: strings.ToLower(tn), Kind: meta.kind}
			}
			sum.HasRows = true
			if err := sink.Columns(cols); err != nil {
				return c.finish(ctx, rows, kill, err)
			}
		}

		raw := make([]sql.RawBytes, len(cts))
		dest := make([]any, len(cts))
		for i := range raw {
			dest[i] = &raw[i]
		}
		batch := sqlutil.NewRowBatcher(len(cts))
		for rows.Next() {
			if err := rows.Scan(dest...); err != nil {
				sum.RowsRead = batch.RowsRead()
				return c.execError(ctx, err)
			}
			row := batch.NextRow()
			for i, b := range raw {
				row[i] = convert(colMeta[i], b)
			}
			if err := batch.Commit(sink); err != nil {
				sum.RowsRead = batch.RowsRead()
				return c.finish(ctx, rows, kill, err)
			}
		}
		if rows.Err() == nil {
			if err := batch.Flush(sink); err != nil {
				sum.RowsRead = batch.RowsRead()
				return c.finish(ctx, rows, kill, err)
			}
		}
		sum.RowsRead = batch.RowsRead()
		return c.finish(ctx, rows, kill, nil)
	})
	if cancelled && err == nil {
		err = &engine.Error{Kind: engine.KindCanceled, Engine: c.id, Op: "execute", Msg: "statement cancelled"}
	}
	return sum, err
}

// finish closes rows and builds the result. A sink error stops the query on
// the server first, so an abandoned 1M-row SELECT does not keep streaming.
func (c *Conn) finish(ctx context.Context, rows *sql.Rows, kill func(), sinkErr error) error {
	if sinkErr != nil {
		kill()
	}
	_ = rows.Close()
	if sinkErr != nil {
		if errors.Is(sinkErr, engine.ErrStop) {
			return nil
		}
		return sinkErr
	}
	if err := rows.Err(); err != nil {
		return c.execError(ctx, err)
	}
	return nil
}

// runWithCancel runs fn on a context that cancelling ctx does not reach,
// sending KILL QUERY for connID when ctx ends (cutting the socket if that
// fails). It waits for the watcher before returning so a late KILL never hits
// a later statement.
func (c *Conn) runWithCancel(ctx context.Context, connID uint64, op string, fn func(qctx context.Context, kill func()) error) (cancelled bool, err error) {
	qctx, cutSocket := context.WithCancel(context.WithoutCancel(ctx))
	defer cutSocket()
	kill := func() {
		if c.killConnectionQuery(connID) != nil {
			cutSocket()
		}
	}
	done := make(chan struct{})
	var wg sync.WaitGroup
	var triggered atomic.Bool
	wg.Add(1)
	go func() {
		defer wg.Done()
		defer func() {
			if r := recover(); r != nil {
				slog.Error("mysql: cancel watcher panic", "op", op, "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
				crashreport.Record("mysql: cancel watcher panic", r)
			}
		}()
		select {
		case <-ctx.Done():
			triggered.Store(true)
			kill()
		case <-done:
		}
	}()
	defer func() {
		close(done)
		wg.Wait()
		cancelled = triggered.Load()
	}()
	return false, fn(qctx, kill)
}

// killConnectionQuery stops the statement running on the server connection id.
func (c *Conn) killConnectionQuery(connID uint64) error {
	c.mu.Lock()
	db := c.db
	c.mu.Unlock()
	if db == nil {
		return errors.New("closed")
	}
	kctx, cancel := context.WithTimeout(context.Background(), killTimeout)
	defer cancel()
	if _, err := db.ExecContext(kctx, "KILL QUERY "+strconv.FormatUint(connID, 10)); err != nil {
		return fmt.Errorf("%s: kill query: %w", c.id, err)
	}
	return nil
}

// execError classifies a statement failure.
func (c *Conn) execError(ctx context.Context, err error) error {
	var me *drv.MySQLError
	if isMySQL := errors.As(err, &me); ctx.Err() != nil || (isMySQL && me.Number == errQueryInterrupt) {
		return &engine.Error{Kind: engine.KindCanceled, Engine: c.id, Op: "execute", Msg: "statement cancelled", Err: err}
	}
	e := classify(c.id, "execute", err, c.secret)
	if me != nil {
		e.Msg = redactQualifier(me, c.database, e.Msg, c.secret)
		if e.Kind == engine.KindUnknown {
			e.Kind = engine.KindSQL
		}
	}
	return e
}

// returnsRows reports whether sql is read with Query (may return a result
// set) rather than Exec (reports rows affected). Only plain DML is Exec'd.
func returnsRows(sql string) bool {
	switch sqlutil.LeadingWordHash(sql) {
	case "INSERT", "UPDATE", "DELETE", "REPLACE":
		return hasTopLevelKeyword(sql, "RETURNING")
	}
	return true
}

func hasTopLevelKeyword(sql, keyword string) bool {
	depth := 0
	for _, tok := range sqlsplit.Tokenize(sqlsplit.MySQL, sql) {
		switch tok.Kind {
		case sqlsplit.TokenPunct:
			switch tok.Text(sql) {
			case "(":
				depth++
			case ")":
				if depth > 0 {
					depth--
				}
			}
		case sqlsplit.TokenWord:
			if depth == 0 && strings.EqualFold(tok.Text(sql), keyword) {
				return true
			}
		}
	}
	return false
}

type columnMeta struct {
	kind     engine.ValueKind
	unsigned bool
}

func columnMetaOf(typeName string) columnMeta {
	upper := strings.ToUpper(typeName)
	return columnMeta{
		kind:     kindOfUpper(upper),
		unsigned: strings.HasPrefix(upper, "UNSIGNED"),
	}
}

func kindOf(typeName string) engine.ValueKind {
	return kindOfUpper(strings.ToUpper(typeName))
}

func kindOfUpper(upper string) engine.ValueKind {
	t := strings.TrimPrefix(upper, "UNSIGNED ")
	switch t {
	case "TINYINT", "SMALLINT", "MEDIUMINT", "INT", "BIGINT", "YEAR":
		return engine.VInt
	case "FLOAT", "DOUBLE":
		return engine.VFloat
	case "DECIMAL":
		return engine.VDecimal
	case "DATETIME", "TIMESTAMP":
		return engine.VTimestamptz
	case "JSON":
		return engine.VJSON
	case "BLOB", "TINYBLOB", "MEDIUMBLOB", "LONGBLOB", "BINARY", "VARBINARY", "BIT", "GEOMETRY":
		return engine.VBytes
	}
	return engine.VText
}

// Anything convert cannot parse (zero dates, out-of-range numbers) falls back to text so results are never lost.
func convert(col columnMeta, raw sql.RawBytes) engine.Value {
	if raw == nil {
		return engine.Null()
	}
	switch col.kind {
	case engine.VInt:
		if i, err := strconv.ParseInt(string(raw), 10, 64); err == nil {
			return engine.Int(i)
		}
		if col.unsigned {
			return engine.Decimal(string(raw))
		}
	case engine.VFloat:
		if f, err := strconv.ParseFloat(string(raw), 64); err == nil {
			return engine.Float(f)
		}
	case engine.VDecimal:
		return engine.Decimal(string(raw))
	case engine.VTimestamptz:
		if t, ok := parseDateTime(string(raw)); ok {
			return engine.Timestamptz(t)
		}
	case engine.VJSON:
		return engine.JSON(string(raw))
	case engine.VBytes:
		return engine.Bytes(bytes.Clone(raw))
	}
	return engine.Text(string(raw))
}

var dtLayouts = []string{"2006-01-02 15:04:05.999999", "2006-01-02 15:04:05"}

// parseDateTime parses DATETIME/TIMESTAMP text as UTC. Zero dates like
// 0000-00-00 are not valid times and return false.
func parseDateTime(s string) (time.Time, bool) {
	for _, l := range dtLayouts {
		if t, err := time.ParseInLocation(l, s, time.UTC); err == nil {
			return t, true
		}
	}
	return time.Time{}, false
}

func formatTime(t time.Time) any {
	return t.UTC().Format("2006-01-02 15:04:05.999999")
}
