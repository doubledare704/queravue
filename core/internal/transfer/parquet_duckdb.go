//go:build duckdb

package transfer

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/url"
	"os"
	"path/filepath"
	"strings"

	duckdbdriver "github.com/duckdb/duckdb-go/v2"

	"github.com/doubledare704/queravue/core/internal/dataformat"
	"github.com/doubledare704/queravue/core/internal/engine"
)

// ParquetAvailable reports whether this build links DuckDB for Parquet.
const ParquetAvailable = true

const (
	parquetThreads     = 1
	parquetFileName    = "transfer.parquet"
	parquetTable       = "transfer_rows"
	parquetPreviewRows = 20
)

// ParquetConfig bounds the private DuckDB instance of one transfer. Dir is where
// its temporary files live, and MemoryLimit caps DuckDB's buffers.
type ParquetConfig struct {
	Dir         string
	MemoryLimit string
}

// ParquetRows reads the rows of an uploaded Parquet file and removes its temporary files on Close.
type ParquetRows interface {
	RowReader
	Close()
}

type scratch struct {
	dir       string
	connector *duckdbdriver.Connector
}

func openScratch(cfg ParquetConfig) (*scratch, error) {
	if err := os.MkdirAll(cfg.Dir, 0o700); err != nil {
		return nil, fmt.Errorf("transfer: create temp dir: %w", err)
	}
	dir, err := os.MkdirTemp(cfg.Dir, "transfer-")
	if err != nil {
		return nil, fmt.Errorf("transfer: create temp dir: %w", err)
	}
	q := url.Values{}
	q.Set("memory_limit", cfg.MemoryLimit)
	q.Set("temp_directory", filepath.Join(dir, "spill"))
	q.Set("threads", fmt.Sprint(parquetThreads))
	q.Set("preserve_insertion_order", "false")
	connector, err := duckdbdriver.NewConnector(filepath.Join(dir, "work.duckdb")+"?"+q.Encode(), nil)
	if err != nil {
		_ = os.RemoveAll(dir)
		return nil, fmt.Errorf("transfer: open DuckDB: %w", err)
	}
	return &scratch{dir: dir, connector: connector}, nil
}

func (s *scratch) path() string { return filepath.Join(s.dir, parquetFileName) }

func (s *scratch) close() {
	if s.connector != nil {
		_ = s.connector.Close()
		s.connector = nil
	}
	_ = os.RemoveAll(s.dir)
}

func quoteLiteral(s string) string { return "'" + strings.ReplaceAll(s, "'", "''") + "'" }

func quoteIdent(s string) string { return `"` + strings.ReplaceAll(s, `"`, `""`) + `"` }

var duckTypes = map[engine.ValueKind]string{
	engine.VBool: "BOOLEAN", engine.VInt: "BIGINT", engine.VFloat: "DOUBLE", engine.VBytes: "BLOB", engine.VTimestamptz: "TIMESTAMPTZ",
}

func duckType(kind engine.ValueKind) string {
	if t, ok := duckTypes[kind]; ok {
		return t
	}
	return "VARCHAR"
}

type parquetColumn struct {
	name   string
	expr   string
	kind   engine.ValueKind
	nested string
}

var passThroughTypes = map[string]engine.ValueKind{
	"BOOLEAN": engine.VBool, "TINYINT": engine.VInt, "SMALLINT": engine.VInt, "INTEGER": engine.VInt, "BIGINT": engine.VInt,
	"UTINYINT": engine.VInt, "USMALLINT": engine.VInt, "UINTEGER": engine.VInt, "FLOAT": engine.VFloat, "DOUBLE": engine.VFloat,
	"VARCHAR": engine.VText, "BLOB": engine.VBytes, "TIMESTAMP WITH TIME ZONE": engine.VTimestamptz,
}

var timestampTypes = map[string]bool{"TIMESTAMP": true, "TIMESTAMP_S": true, "TIMESTAMP_MS": true, "TIMESTAMP_NS": true, "DATE": true}

func classifyParquetColumn(name, typeName string) parquetColumn {
	col := parquetColumn{name: name}
	ident := quoteIdent(name)
	upper := strings.ToUpper(typeName)
	switch {
	case strings.HasSuffix(upper, "]") || strings.HasPrefix(upper, "STRUCT") || strings.HasPrefix(upper, "MAP") || strings.HasPrefix(upper, "UNION"):
		col.nested = typeName
	case passThroughTypes[upper] != engine.VNull:
		col.kind, col.expr = passThroughTypes[upper], ident
	case timestampTypes[upper]:
		col.kind, col.expr = engine.VTimestamptz, "CAST("+ident+" AS TIMESTAMPTZ)"
	case strings.HasPrefix(upper, "DECIMAL") || upper == "UBIGINT" || upper == "HUGEINT" || upper == "UHUGEINT":
		col.kind, col.expr = engine.VDecimal, "CAST("+ident+" AS VARCHAR)"
	case upper == "UUID":
		col.kind, col.expr = engine.VUUID, "CAST("+ident+" AS VARCHAR)"
	default:
		col.kind, col.expr = engine.VText, "CAST("+ident+" AS VARCHAR)"
	}
	return col
}

// InferParquet reads the columns and a preview of a whole Parquet file. A file
// cut short, as InferImport's sample is, gets no columns and a warning.
func InferParquet(ctx context.Context, src io.Reader, cfg ParquetConfig) (Inferred, *Error) {
	out := Inferred{Format: Parquet}
	rd, err := OpenParquetReader(ctx, src, cfg)
	if err != nil {
		typed := Classify(err)
		if typed.Kind == KindParse {
			out.Warnings = append(out.Warnings, "Parquet keeps its columns at the end of the file; send the whole file to infer them")
			return out, nil
		}
		return out, typed
	}
	defer rd.Close()
	pr, _ := rd.(*parquetReader)
	for _, c := range pr.columns {
		out.Columns = append(out.Columns, dataformat.InferredColumn{Name: c.name, Kind: c.kind, Nullable: true})
	}
	rows, err := rd.Next(ctx)
	if err != nil && !errors.Is(err, io.EOF) {
		return out, Classify(err)
	}
	out.Preview = rows[:min(len(rows), parquetPreviewRows)]
	return out, nil
}
