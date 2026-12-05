//go:build duckdb

package transfer

import (
	"context"
	"database/sql/driver"
	"errors"
	"fmt"
	"io"
	"os"
	"strings"

	duckdbdriver "github.com/duckdb/duckdb-go/v2"

	"github.com/doubledare704/queravue/core/internal/dataformat"
	"github.com/doubledare704/queravue/core/internal/engine"
)

type parquetWriter struct {
	dst      io.Writer
	cfg      ParquetConfig
	scratch  *scratch
	conn     driver.Conn
	appender *duckdbdriver.Appender
	kinds    []engine.ValueKind
	unsent   int
	closed   bool
}

// DuckDB's appender buffers about 200k rows natively before it flushes by itself, which breaks the memory budget.
const parquetFlushRows = 2048

// NewParquetWriter buffers rows in a private DuckDB table and writes the Parquet file to dst on Close.
func NewParquetWriter(dst io.Writer, cfg ParquetConfig) (dataformat.Writer, error) {
	return &parquetWriter{dst: dst, cfg: cfg}, nil
}

func (w *parquetWriter) Columns(ctx context.Context, columns []engine.Column) error {
	if w.scratch != nil || w.closed {
		return errors.New("transfer: columns already set or writer closed")
	}
	if len(columns) == 0 {
		return newError(KindUnsupported, "a Parquet file needs at least one column")
	}
	s, err := openScratch(w.cfg)
	if err != nil {
		return err
	}
	w.scratch = s
	if err := w.createTable(ctx, columns); err != nil {
		w.Abort()
		return err
	}
	return nil
}

func (w *parquetWriter) createTable(ctx context.Context, columns []engine.Column) error {
	conn, err := w.scratch.connector.Connect(ctx)
	if err != nil {
		return fmt.Errorf("transfer: connect DuckDB: %w", err)
	}
	w.conn = conn
	names := uniqueColumnNames(columns)
	defs := make([]string, len(columns))
	for i, c := range columns {
		w.kinds = append(w.kinds, c.Kind)
		defs[i] = quoteIdent(names[i]) + " " + duckType(c.Kind)
	}
	if err := w.exec(ctx, "CREATE TABLE "+parquetTable+" ("+strings.Join(defs, ", ")+")"); err != nil {
		return err
	}
	w.appender, err = duckdbdriver.NewAppenderFromConn(conn, "", parquetTable)
	if err != nil {
		return fmt.Errorf("transfer: open appender: %w", err)
	}
	return nil
}

func uniqueColumnNames(columns []engine.Column) []string {
	raw := make([]string, len(columns))
	for i, c := range columns {
		name := strings.ToValidUTF8(c.Name, "\uFFFD")
		if name == "" {
			name = fmt.Sprintf("column_%d", i+1)
		}
		raw[i] = name
	}
	return dataformat.UniqueColumnNames(raw, true)
}

func (w *parquetWriter) exec(ctx context.Context, statement string) error {
	execer, ok := w.conn.(driver.ExecerContext)
	if !ok {
		return errors.New("transfer: DuckDB connection cannot execute statements")
	}
	if _, err := execer.ExecContext(ctx, statement, nil); err != nil {
		return fmt.Errorf("transfer: DuckDB: %w", err)
	}
	return nil
}

func (w *parquetWriter) Batch(ctx context.Context, rows [][]engine.Value) error {
	if w.appender == nil || w.closed {
		return errors.New("transfer: writer requires columns and must be open")
	}
	args := make([]driver.Value, len(w.kinds))
	for _, row := range rows {
		if err := ctx.Err(); err != nil {
			return fmt.Errorf("transfer: %w", err)
		}
		if len(row) != len(w.kinds) {
			return fmt.Errorf("transfer: row has %d values, expected %d", len(row), len(w.kinds))
		}
		for i, v := range row {
			arg, err := parquetArg(v, w.kinds[i])
			if err != nil {
				return err
			}
			args[i] = arg
		}
		if err := w.appender.AppendRow(args...); err != nil {
			return fmt.Errorf("transfer: append row: %w", err)
		}
		if w.unsent++; w.unsent >= parquetFlushRows {
			if err := w.appender.FlushWithCancel(ctx); err != nil {
				return fmt.Errorf("transfer: flush appender: %w", err)
			}
			w.unsent = 0
		}
	}
	return nil
}

func parquetArg(v engine.Value, kind engine.ValueKind) (driver.Value, error) {
	if v.Kind == engine.VNull {
		return nil, nil
	}
	if duckType(kind) == "VARCHAR" {
		return strings.ToValidUTF8(dataformat.ValueText(v), "\uFFFD"), nil
	}
	typed, err := Coerce(v, kind)
	if err != nil {
		return nil, newError(KindMapping, "a value does not fit the Parquet column type %s", duckType(kind))
	}
	switch typed.Kind {
	case engine.VBool:
		return typed.Bool, nil
	case engine.VInt:
		return typed.Int, nil
	case engine.VFloat:
		return typed.Float, nil
	case engine.VBytes:
		return typed.Bytes, nil
	case engine.VTimestamptz:
		return typed.Time, nil
	}
	return nil, newError(KindMapping, "a value does not fit the Parquet column type %s", duckType(kind))
}

func (w *parquetWriter) Close(ctx context.Context) error {
	if w.closed {
		return nil
	}
	if w.scratch == nil {
		return errors.New("transfer: writer requires columns")
	}
	defer w.Abort()
	if err := w.appender.Close(); err != nil {
		return fmt.Errorf("transfer: flush appender: %w", err)
	}
	w.appender = nil
	if err := w.exec(ctx, "COPY "+parquetTable+" TO "+quoteLiteral(w.scratch.path())+" (FORMAT parquet, ROW_GROUP_SIZE 20000)"); err != nil {
		return err
	}
	f, err := os.Open(w.scratch.path())
	if err != nil {
		return fmt.Errorf("transfer: open parquet output: %w", err)
	}
	defer func() { _ = f.Close() }()
	if _, err := io.Copy(w.dst, &ctxReader{ctx: ctx, r: f}); err != nil {
		return fmt.Errorf("transfer: write parquet: %w", err)
	}
	return nil
}

// Abort releases DuckDB and deletes the temporary files; it is safe to call more than once.
func (w *parquetWriter) Abort() {
	if w.closed {
		return
	}
	w.closed = true
	if w.appender != nil {
		_ = w.appender.Close()
	}
	if w.conn != nil {
		_ = w.conn.Close()
	}
	if w.scratch != nil {
		w.scratch.close()
	}
}

type ctxReader struct {
	ctx context.Context //nolint:containedctx // adapts io.Reader to a cancellable copy
	r   io.Reader
}

func (r *ctxReader) Read(p []byte) (int, error) {
	if err := r.ctx.Err(); err != nil {
		return 0, fmt.Errorf("transfer: %w", err)
	}
	n, err := r.r.Read(p)
	if err != nil && !errors.Is(err, io.EOF) {
		return n, fmt.Errorf("transfer: read upload: %w", err)
	}
	return n, err //nolint:wrapcheck // io.EOF must stay io.EOF
}
