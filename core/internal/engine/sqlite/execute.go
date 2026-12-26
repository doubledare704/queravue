package sqlite

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"time"

	sqlite "modernc.org/sqlite"
	sqlite3 "modernc.org/sqlite/lib"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
)

var _ engine.Executor = (*Conn)(nil)

// Execute implements engine.Executor. Cancelling ctx interrupts the running
// statement (sqlite3_interrupt).
func (c *Conn) Execute(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (sum engine.Summary, err error) {
	start := time.Now()
	defer func() {
		sum.Duration = time.Since(start)
		if r := recover(); r != nil {
			slog.Error("sqlite: execute panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("sqlite: execute panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: ID, Op: "execute", Msg: "internal error while running the statement"}
		}
	}()
	db, err := c.live("execute")
	if err != nil {
		return sum, err
	}
	args, err := sqlutil.ToArgs(stmt.Params)
	if err != nil {
		return sum, &engine.Error{Kind: engine.KindInvalidConfig, Engine: ID, Op: "execute", Msg: err.Error()}
	}

	var before int64
	_ = db.QueryRowContext(ctx, "SELECT total_changes()").Scan(&before)

	qctx, cancelQuery := context.WithCancel(ctx)
	defer cancelQuery()
	rows, err := db.QueryContext(qctx, stmt.SQL, args...)
	if err != nil {
		return sum, execError(ctx, err)
	}
	defer func() { _ = rows.Close() }()

	names, err := rows.Columns()
	if err != nil {
		return sum, execError(ctx, err)
	}
	decl := make([]string, len(names))
	if cts, err := rows.ColumnTypes(); err == nil {
		for i, ct := range cts {
			decl[i] = strings.ToUpper(ct.DatabaseTypeName())
		}
	}
	if len(names) > 0 {
		cols := make([]engine.Column, len(names))
		for i, n := range names {
			cols[i] = engine.Column{Name: n, TypeName: strings.ToLower(decl[i]), Kind: declKind(decl[i])}
		}
		sum.HasRows = true
		if err := sink.Columns(cols); err != nil {
			return finish(ctx, sum, rows, cancelQuery, err, db, before)
		}
	}

	dest := make([]any, len(names))
	ptrs := make([]any, len(names))
	for i := range dest {
		ptrs[i] = &dest[i]
	}
	batch := sqlutil.NewRowBatcher(len(names))
	for rows.Next() {
		if len(names) == 0 {
			continue
		}
		if err := rows.Scan(ptrs...); err != nil {
			sum.RowsRead = batch.RowsRead()
			return sum, execError(ctx, err)
		}
		row := batch.NextRow()
		for i, d := range dest {
			row[i] = convert(decl[i], d)
		}
		if err := batch.Commit(sink); err != nil {
			sum.RowsRead = batch.RowsRead()
			return finish(ctx, sum, rows, cancelQuery, err, db, before)
		}
	}
	if rows.Err() == nil {
		if err := batch.Flush(sink); err != nil {
			sum.RowsRead = batch.RowsRead()
			return finish(ctx, sum, rows, cancelQuery, err, db, before)
		}
	}
	sum.RowsRead = batch.RowsRead()
	return finish(ctx, sum, rows, cancelQuery, nil, db, before)
}

func finish(ctx context.Context, sum engine.Summary, rows *sql.Rows, cancelQuery context.CancelFunc, sinkErr error, db *sql.DB, before int64) (engine.Summary, error) {
	if sinkErr != nil {
		cancelQuery()
	}
	_ = rows.Close()
	if sinkErr != nil {
		if errors.Is(sinkErr, engine.ErrStop) {
			return sum, nil
		}
		return sum, sinkErr
	}
	if err := rows.Err(); err != nil {
		return sum, execError(ctx, err)
	}
	if !sum.HasRows {
		var after int64
		if err := db.QueryRowContext(ctx, "SELECT total_changes()").Scan(&after); err == nil {
			sum.RowsAffected = after - before
		}
	}
	return sum, nil
}

func execError(ctx context.Context, err error) error {
	e := &engine.Error{Engine: ID, Op: "execute", Err: err, Msg: err.Error()}
	var se *sqlite.Error
	switch {
	case ctx.Err() != nil || errors.Is(err, context.Canceled):
		e.Kind, e.Msg = engine.KindCanceled, "statement cancelled"
	case errors.As(err, &se):
		if se.Code()&0xff == sqlite3.SQLITE_INTERRUPT {
			e.Kind, e.Msg = engine.KindCanceled, "statement cancelled"
		} else {
			e.Kind = engine.KindSQL
		}
	default:
		e.Kind = engine.KindUnknown
	}
	return e
}

// declKind maps a declared column type (SQLite affinity rules, roughly) to a
// column kind hint.
func declKind(decl string) engine.ValueKind {
	switch {
	case strings.Contains(decl, "BOOL"):
		return engine.VBool
	case strings.Contains(decl, "INT"):
		return engine.VInt
	case strings.Contains(decl, "REAL"), strings.Contains(decl, "FLOA"), strings.Contains(decl, "DOUBLE"):
		return engine.VFloat
	case strings.Contains(decl, "BLOB"):
		return engine.VBytes
	case strings.Contains(decl, "JSON"):
		return engine.VJSON
	case strings.Contains(decl, "TIMESTAMP"), strings.Contains(decl, "DATETIME"):
		return engine.VTimestamptz
	}
	return engine.VText
}

// convert maps a driver value to a typed value. SQLite is dynamically typed,
// so the value decides, with the declared type refining text.
func convert(decl string, v any) engine.Value {
	switch x := v.(type) {
	case nil:
		return engine.Null()
	case bool:
		return engine.Bool(x)
	case int64:
		return engine.Int(x)
	case float64:
		return engine.Float(x)
	case []byte:
		return engine.Bytes(append([]byte(nil), x...))
	case time.Time:
		// The driver parses DATE text into midnight UTC; show the stored date back.
		if decl == "DATE" && isMidnightUTC(x) {
			return engine.Text(x.Format(time.DateOnly))
		}
		return engine.Timestamptz(x)
	case string:
		if strings.Contains(decl, "JSON") {
			return engine.JSON(x)
		}
		return engine.Text(x)
	}
	return engine.Text(fmt.Sprint(v))
}

func isMidnightUTC(t time.Time) bool {
	_, offset := t.Zone()
	return offset == 0 && t.Equal(t.Truncate(24*time.Hour))
}
