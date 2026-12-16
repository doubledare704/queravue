package mssql

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"time"

	mssqldb "github.com/microsoft/go-mssqldb"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var _ engine.Executor = (*Conn)(nil)

// Execute implements engine.Executor. Rows are read from the TDS stream as
// the sink consumes them. Cancelling ctx makes the driver send a TDS
// attention signal, which stops the query on the server and leaves the
// session usable.
//
// Only the first result set of a batch is returned; see
// docs/engines/mssql.md.
func (c *Conn) Execute(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (sum engine.Summary, err error) {
	start := time.Now()
	defer func() {
		sum.Duration = time.Since(start)
		if r := recover(); r != nil {
			slog.Error("mssql: execute panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("mssql: execute panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: ID, Op: "execute", Msg: "internal error while running the statement"}
		}
	}()
	conn, err := c.live("execute")
	if err != nil {
		return sum, err
	}
	args, err := sqlutil.ToArgs(stmt.Params)
	if err != nil {
		return sum, &engine.Error{Kind: engine.KindInvalidConfig, Engine: ID, Op: "execute", Msg: err.Error()}
	}

	if !returnsRows(stmt.SQL) {
		res, err := conn.ExecContext(ctx, stmt.SQL, args...)
		if err != nil {
			return sum, c.execError(ctx, err)
		}
		sum.RowsAffected, _ = res.RowsAffected()
		return sum, nil
	}

	qctx, cancelQuery := context.WithCancel(ctx)
	defer cancelQuery()

	rows, err := conn.QueryContext(qctx, stmt.SQL, args...)
	if err != nil {
		return sum, c.execError(ctx, err)
	}
	defer func() { _ = rows.Close() }()

	cts, err := rows.ColumnTypes()
	if err != nil {
		return sum, c.execError(ctx, err)
	}
	var colMeta []columnMeta
	if len(cts) > 0 {
		cols := make([]engine.Column, len(cts))
		colMeta = make([]columnMeta, len(cts))
		for i, ct := range cts {
			tn := strings.ToUpper(ct.DatabaseTypeName())
			meta := columnMetaOf(tn)
			colMeta[i] = meta
			cols[i] = engine.Column{Name: ct.Name(), TypeName: strings.ToLower(tn), Kind: meta.kind}
		}
		sum.HasRows = true
		if err := sink.Columns(cols); err != nil {
			return finish(rows, cancelQuery, sum, err)
		}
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
			row[i] = convert(colMeta[i], v)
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

// execError classifies a statement failure.
func (c *Conn) execError(ctx context.Context, err error) error {
	if ctx.Err() != nil || errors.Is(err, context.Canceled) {
		return &engine.Error{Kind: engine.KindCanceled, Engine: ID, Op: "execute", Msg: "statement cancelled", Err: err}
	}
	e := classify(ID, "execute", err, c.secret)
	var se mssqldb.Error
	var sp *mssqldb.Error
	if e.Kind == engine.KindUnknown && (errors.As(err, &se) || errors.As(err, &sp)) {
		e.Kind = engine.KindSQL
	}
	return e
}

// returnsRows reports whether sql is read with Query (may return a result
// set) rather than Exec (reports rows affected). Only plain DML without an
// OUTPUT clause is Exec'd.
func returnsRows(sql string) bool {
	switch sqlutil.LeadingWord(sql) {
	case "INSERT", "UPDATE", "DELETE", "MERGE":
		return hasTopLevelKeyword(sql, "OUTPUT")
	}
	return true
}

func hasTopLevelKeyword(sql, keyword string) bool {
	depth := 0
	for _, tok := range sqlsplit.Tokenize(sqlsplit.MSSQL, sql) {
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

type timeFormat uint8

const (
	timeFormatTimestamp timeFormat = iota
	timeFormatDate
	timeFormatTime
)

type columnMeta struct {
	kind       engine.ValueKind
	timeFormat timeFormat
}

func columnMetaOf(upperTypeName string) columnMeta {
	tf := timeFormatTimestamp
	switch upperTypeName {
	case "DATE":
		tf = timeFormatDate
	case "TIME":
		tf = timeFormatTime
	}
	return columnMeta{
		kind:       kindOf(upperTypeName),
		timeFormat: tf,
	}
}

func kindOf(typeName string) engine.ValueKind {
	switch typeName {
	case "BIGINT", "INT", "SMALLINT", "TINYINT":
		return engine.VInt
	case "BIT":
		return engine.VBool
	case "REAL", "FLOAT":
		return engine.VFloat
	case "DECIMAL", "NUMERIC", "MONEY", "SMALLMONEY":
		return engine.VDecimal
	case "DATETIME", "DATETIME2", "SMALLDATETIME", "DATETIMEOFFSET":
		return engine.VTimestamptz
	case "UNIQUEIDENTIFIER":
		return engine.VUUID
	case "BINARY", "VARBINARY", "IMAGE", "TIMESTAMP", "ROWVERSION":
		return engine.VBytes
	case "JSON":
		return engine.VJSON
	}
	return engine.VText
}

// Anything unexpected falls back to text so a result is never lost to a decode bug.
func convert(col columnMeta, v any) engine.Value {
	switch x := v.(type) {
	case nil:
		return engine.Null()
	case int64:
		return engine.Int(x)
	case bool:
		return engine.Bool(x)
	case float64:
		return engine.Float(x)
	case string:
		if col.kind == engine.VJSON {
			return engine.JSON(x)
		}
		return engine.Text(x)
	case time.Time:
		switch col.timeFormat {
		case timeFormatDate:
			return engine.Text(x.Format("2006-01-02"))
		case timeFormatTime:
			return engine.Text(x.Format("15:04:05.9999999"))
		}
		return engine.Timestamptz(x)
	case []byte:
		switch col.kind {
		case engine.VDecimal:
			return engine.Decimal(string(x))
		case engine.VUUID:
			var u mssqldb.UniqueIdentifier
			if err := u.Scan(x); err == nil {
				return engine.UUID(u.String())
			}
			return engine.Bytes(append([]byte(nil), x...))
		case engine.VBytes:
			return engine.Bytes(append([]byte(nil), x...))
		}
		return engine.Text(string(x))
	}
	return engine.Text(fmt.Sprint(v))
}
