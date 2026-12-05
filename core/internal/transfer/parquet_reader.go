//go:build duckdb

package transfer

import (
	"context"
	"database/sql"
	"fmt"
	"io"
	"log/slog"
	"os"
	"strings"
	"time"

	duckdbdriver "github.com/duckdb/duckdb-go/v2"

	"github.com/doubledare704/queravue/core/internal/dataformat"
	"github.com/doubledare704/queravue/core/internal/engine"
)

type parquetReader struct {
	scratch *scratch
	db      *sql.DB
	rows    *sql.Rows
	columns []parquetColumn
	dest    []any
	ptrs    []any
	line    int64
	lines   []int64
}

func spoolToFile(ctx context.Context, src io.Reader, s *scratch) error {
	f, err := os.OpenFile(s.path(), os.O_CREATE|os.O_WRONLY|os.O_EXCL, 0o600)
	if err != nil {
		return fmt.Errorf("transfer: create temp file: %w", err)
	}
	_, copyErr := io.Copy(f, &ctxReader{ctx: ctx, r: src})
	if err := f.Close(); err != nil && copyErr == nil {
		copyErr = err
	}
	if copyErr != nil {
		return fmt.Errorf("transfer: spool upload: %w", copyErr)
	}
	return nil
}

// OpenParquetReader spools the upload to a temporary file and reads it through a private DuckDB.
func OpenParquetReader(ctx context.Context, src io.Reader, cfg ParquetConfig) (ParquetRows, error) {
	s, err := openScratch(cfg)
	if err != nil {
		return nil, err
	}
	r := &parquetReader{scratch: s}
	fail := func(err error) (ParquetRows, error) {
		r.Close()
		return nil, err
	}
	if err := spoolToFile(ctx, src, s); err != nil {
		return fail(err)
	}
	if err := r.describe(ctx); err != nil {
		return fail(err)
	}
	return r, nil
}

func (r *parquetReader) describe(ctx context.Context) error {
	r.db = sql.OpenDB(r.scratch.connector)
	r.db.SetMaxOpenConns(1)
	if _, err := r.db.ExecContext(ctx, "SET TimeZone='UTC'"); err != nil {
		return fmt.Errorf("transfer: DuckDB: %w", err)
	}
	rows, err := r.db.QueryContext(ctx, "DESCRIBE SELECT * FROM read_parquet("+quoteLiteral(r.scratch.path())+")") //nolint:gosec // the path is a core-made temp file, quoted
	if err != nil {
		if ctx.Err() != nil {
			return fmt.Errorf("transfer: %w", ctx.Err())
		}
		slog.Debug("transfer: describe parquet", "err", err)
		return newError(KindParse, "the file is not a readable Parquet file")
	}
	defer func() { _ = rows.Close() }()
	for rows.Next() {
		var name, typeName string
		var ignored sql.NullString
		if err := rows.Scan(&name, &typeName, &ignored, &ignored, &ignored, &ignored); err != nil {
			return fmt.Errorf("transfer: describe parquet: %w", err)
		}
		col := classifyParquetColumn(name, typeName)
		if col.nested != "" {
			return newError(KindUnsupported, "column %q has the nested type %s; nested Parquet types are not supported", name, col.nested)
		}
		r.columns = append(r.columns, col)
	}
	if err := rows.Err(); err != nil {
		return fmt.Errorf("transfer: describe parquet: %w", err)
	}
	return nil
}

func (r *parquetReader) Columns(context.Context) ([]string, error) {
	names := make([]string, len(r.columns))
	for i, c := range r.columns {
		names[i] = c.name
	}
	return names, nil
}

func (r *parquetReader) Lines() []int64 { return r.lines }

func (r *parquetReader) Next(ctx context.Context) ([][]engine.Value, error) {
	if len(r.columns) == 0 {
		return nil, io.EOF
	}
	if err := ctx.Err(); err != nil {
		return nil, fmt.Errorf("transfer: %w", err)
	}
	if r.rows == nil {
		exprs := make([]string, len(r.columns))
		for i, c := range r.columns {
			exprs[i] = c.expr
		}
		rows, err := r.db.QueryContext(duckdbdriver.WithStreamingResults(ctx), "SELECT "+strings.Join(exprs, ", ")+" FROM read_parquet("+quoteLiteral(r.scratch.path())+")") //nolint:gosec // the path is a core-made temp file, quoted; identifiers are quoted
		if err != nil {
			return nil, fmt.Errorf("transfer: read parquet: %w", err)
		}
		r.rows = rows
		r.dest = make([]any, len(r.columns))
		r.ptrs = make([]any, len(r.columns))
		for i := range r.ptrs {
			r.ptrs[i] = &r.dest[i]
		}
	}
	r.lines = r.lines[:0]
	var batch [][]engine.Value
	size := 0
	for len(batch) < engine.MaxBatchRows && size < dataformat.MaxBatchBytes {
		if err := ctx.Err(); err != nil {
			return nil, fmt.Errorf("transfer: %w", err)
		}
		if !r.rows.Next() {
			break
		}
		if err := r.rows.Scan(r.ptrs...); err != nil {
			return nil, fmt.Errorf("transfer: read parquet: %w", err)
		}
		row := make([]engine.Value, len(r.dest))
		for i, v := range r.dest {
			row[i] = parquetValue(r.columns[i].kind, v)
			size += 16 + len(row[i].Str) + len(row[i].Bytes)
		}
		r.line++
		r.lines = append(r.lines, r.line)
		batch = append(batch, row)
	}
	if err := r.rows.Err(); err != nil {
		if ctx.Err() != nil {
			return nil, fmt.Errorf("transfer: %w", ctx.Err())
		}
		return nil, fmt.Errorf("transfer: read parquet: %w", err)
	}
	if len(batch) == 0 {
		return nil, io.EOF
	}
	return batch, nil
}

func parquetValue(kind engine.ValueKind, v any) engine.Value {
	switch x := v.(type) {
	case nil:
		return engine.Null()
	case bool:
		return engine.Bool(x)
	case int8:
		return engine.Int(int64(x))
	case int16:
		return engine.Int(int64(x))
	case int32:
		return engine.Int(int64(x))
	case int64:
		return engine.Int(x)
	case uint8:
		return engine.Int(int64(x))
	case uint16:
		return engine.Int(int64(x))
	case uint32:
		return engine.Int(int64(x))
	case float32:
		return engine.Float(float64(x))
	case float64:
		return engine.Float(x)
	case []byte:
		return engine.Bytes(append([]byte(nil), x...))
	case time.Time:
		return engine.Timestamptz(x)
	case string:
		switch kind {
		case engine.VDecimal:
			return engine.Decimal(x)
		case engine.VUUID:
			return engine.UUID(x)
		}
		return engine.Text(x)
	}
	return engine.Text(fmt.Sprint(v))
}

// Close deletes the temporary files and releases DuckDB.
func (r *parquetReader) Close() {
	if r.rows != nil {
		_ = r.rows.Close()
	}
	if r.db != nil {
		_ = r.db.Close()
	}
	r.scratch.close()
}
