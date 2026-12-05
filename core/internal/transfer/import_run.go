package transfer

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"path/filepath"
	"strings"

	"github.com/doubledare704/queravue/core/internal/completion"
	"github.com/doubledare704/queravue/core/internal/dataformat"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const maxParquetInferBytes = 512 << 20

// InferStream detects Parquet inputs (by magic bytes or filename) and infers columns and preview rows.
func InferStream(ctx context.Context, sample []byte, req InferRequest, rest io.Reader, parquet ParquetConfig) (Inferred, *Error) {
	format := req.Format
	if format == 0 && len(sample) >= len("PAR1") && string(sample[:4]) == "PAR1" {
		format = Parquet
	}
	if format == Parquet || (format == 0 && strings.EqualFold(filepath.Ext(req.Filename), ".parquet")) {
		return InferParquet(ctx, io.MultiReader(bytes.NewReader(sample), io.LimitReader(rest, maxParquetInferBytes)), parquet)
	}
	return Infer(ctx, sample, req)
}

// ValidateImportOptions checks format and transaction options before starting an import.
func ValidateImportOptions(format Format, singleTransaction bool) *Error {
	switch {
	case singleTransaction:
		return &Error{Kind: KindUnsupported, Message: "single_transaction is not supported by the bulk loaders yet; rows commit per batch"}
	case format == Parquet && !ParquetAvailable:
		return &Error{Kind: KindUnsupported, Message: "Parquet needs a core built with DuckDB"}
	}
	return nil
}

// NewTableTarget describes a table to create before loading rows.
type NewTableTarget struct {
	Target  engine.LoadTarget
	Columns []engine.ColumnDef
	Design  sqldialect.TableDesign
}

// CollectionTarget identifies a document collection for import.
type CollectionTarget struct {
	Database   string
	Collection string
}

// ImportRequest describes a single import execution against a live connection.
type ImportRequest struct {
	Conn          engine.Conn
	Dialect       sqldialect.Dialect
	Format        Format
	Options       Options
	Policy        ErrorPolicy
	MaxRowErrors  int
	Mappings      []Mapping
	Chunks        *ChunkReader
	Parquet       ParquetConfig
	Progress      func(committed, bytesRead uint64) error
	SchemaChanged func()

	ExistingTable *engine.LoadTarget
	NewTable      *NewTableTarget
	Collection    *CollectionTarget
}

// ImportOutcome holds the import result and any executed CREATE TABLE DDL.
type ImportOutcome struct {
	Result Result
	DDL    string
}

// RunImport orchestrates table, collection, or SQL script import execution.
func RunImport(ctx context.Context, req ImportRequest) ImportOutcome {
	r := &importRunner{req: req}
	var res Result
	switch {
	case req.Format == SQL:
		res = r.runScript(ctx)
	case req.Collection != nil:
		res = r.runCollection(ctx)
	default:
		res = r.runTable(ctx)
	}
	if ctx.Err() != nil && res.Err != nil && res.Err.Kind != KindCanceled {
		res.Err = &Error{Kind: KindCanceled, Message: "the import was cancelled"}
	}
	return ImportOutcome{Result: res, DDL: r.ddl}
}

type importRunner struct {
	req ImportRequest
	ddl string
}

func (r *importRunner) importer() *Importer {
	im := &Importer{
		Policy:       r.req.Policy,
		MaxRowErrors: r.req.MaxRowErrors,
		BytesRead:    r.req.Chunks.Bytes,
		Progress:     r.req.Progress,
	}
	im.RowLoader, _ = engine.As[engine.RowLoader](r.req.Conn)
	im.DocLoader, _ = engine.As[engine.DocumentLoader](r.req.Conn)
	return im
}

func (r *importRunner) openRows(ctx context.Context) (RowReader, func(), error) {
	if r.req.Format == Parquet {
		rd, err := OpenParquetReader(ctx, r.req.Chunks, r.req.Parquet)
		if err != nil {
			return nil, nil, err
		}
		return rd, rd.Close, nil
	}
	opts, err := r.req.Options.DataformatOptions(r.req.Format)
	if err != nil {
		return nil, nil, err
	}
	rd, err := dataformat.NewReader(ctx, r.req.Chunks, opts, nil)
	if err != nil {
		return nil, nil, err
	}
	return rd, func() {}, nil
}

func (r *importRunner) runTable(ctx context.Context) Result {
	rd, closeReader, err := r.openRows(ctx)
	if err != nil {
		return failedResult(err)
	}
	defer closeReader()
	fileColumns, err := rd.Columns(ctx)
	if err != nil {
		return failedResult(err)
	}
	var target engine.LoadTarget
	var targetColumns []engine.ColumnDef
	if r.req.NewTable != nil {
		target = r.req.NewTable.Target
		targetColumns = r.req.NewTable.Columns
	} else if r.req.ExistingTable != nil {
		target = *r.req.ExistingTable
		if si, ok := engine.As[engine.SchemaInspector](r.req.Conn); ok {
			td, err := si.DescribeTable(ctx, target.Database, target.Schema, target.Table)
			if err != nil {
				return failedResult(err)
			}
			targetColumns = td.Columns
		}
	}
	mapper, mapErr := BuildMapper(fileColumns, r.req.Mappings, targetColumns, r.req.Format == JSON || r.req.Format == NDJSON || r.req.Format == Parquet)
	if mapErr != nil {
		return Result{Err: mapErr}
	}
	if r.req.NewTable != nil {
		if err := r.createTable(ctx); err != nil {
			return failedResult(err)
		}
	}
	return r.importer().ImportRows(ctx, rd, mapper, target)
}

func (r *importRunner) createTable(ctx context.Context) error {
	nt := r.req.NewTable
	script, err := CreateTableScript(
		r.req.Dialect,
		sqldialect.Target{Database: nt.Target.Database, Schema: nt.Target.Schema, Table: nt.Target.Table},
		nt.Design,
	)
	if err != nil {
		return err
	}
	ex, _ := engine.As[engine.Executor](r.req.Conn)
	for _, stmt := range script.Statements {
		if _, err := ex.Execute(ctx, engine.Statement{SQL: stmt.SQL}, discardRows{}); err != nil {
			return fmt.Errorf("create table: %w", err)
		}
		r.ddl += stmt.SQL + "\n"
		r.notifySchemaChanged()
	}
	return nil
}

func (r *importRunner) runCollection(ctx context.Context) Result {
	coll := r.req.Collection
	im := r.importer()
	if r.req.Format == JSON || r.req.Format == NDJSON {
		opts, err := r.req.Options.DataformatOptions(r.req.Format)
		if err != nil {
			return failedResult(err)
		}
		rd, err := dataformat.NewDocumentReader(ctx, r.req.Chunks, opts, false)
		if err != nil {
			return failedResult(err)
		}
		return im.ImportDocuments(ctx, rd, coll.Database, coll.Collection)
	}
	rd, closeReader, err := r.openRows(ctx)
	if err != nil {
		return failedResult(err)
	}
	defer closeReader()
	fileColumns, err := rd.Columns(ctx)
	if err != nil {
		return failedResult(err)
	}
	mapper, mapErr := BuildFieldMapper(fileColumns, r.req.Mappings)
	if mapErr != nil {
		return Result{Err: mapErr}
	}
	return im.ImportRowsAsDocuments(ctx, rd, mapper, coll.Database, coll.Collection)
}

func (r *importRunner) runScript(ctx context.Context) Result {
	ex, _ := engine.As[engine.Executor](r.req.Conn)
	lexer := r.req.Dialect.Lexer()
	runner := &ScriptRunner{
		Executor:  ex,
		Dialect:   lexer,
		BytesRead: r.req.Chunks.Bytes,
		Progress:  r.req.Progress,
		AfterStatement: func(sql string) {
			if completion.IsSchemaChange(lexer, sql) {
				r.notifySchemaChanged()
			}
		},
	}
	res := runner.Run(ctx, r.req.Chunks)
	out := Result{Committed: res.Committed, Err: res.Err}
	if res.Err != nil && res.Line > 0 {
		out.RowErrors = []RowError{{Line: res.Line, Message: res.Err.Message}}
	}
	return out
}

func (r *importRunner) notifySchemaChanged() {
	if r.req.SchemaChanged != nil {
		r.req.SchemaChanged()
	}
}

func failedResult(err error) Result {
	return Result{Err: Classify(err)}
}
