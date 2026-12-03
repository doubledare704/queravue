package transfer

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/dataformat"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlbuilder"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// TableExport selects the rows of one table and how they are written.
type TableExport struct {
	Table   *queravuev1.TableRef
	Filter  *queravuev1.TableFilter
	Sort    []*queravuev1.SortClause
	Columns []string
	Format  Format
	Options Options
	Parquet ParquetConfig
}

// Statement builds the SELECT of the export.
func (e TableExport) Statement(dialect sqldialect.Dialect) (engine.Statement, error) {
	sqlText, params, err := sqlbuilder.BuildSelect(dialect, e.Table, e.Filter, e.Sort, 0)
	if err != nil {
		return engine.Statement{}, newError(KindParse, "cannot build the query: %v", err)
	}
	return engine.Statement{SQL: sqlText, Params: params}, nil
}

// ExportTable runs stmt on conn and writes its rows to run.
func ExportTable(ctx context.Context, conn engine.Conn, dialect sqldialect.Dialect, e TableExport, stmt engine.Statement, run *ExportRun) error {
	ex, ok := engine.As[engine.Executor](conn)
	if !ok || dialect == nil {
		return newError(KindUnsupported, "connection cannot execute statements")
	}
	target := sqldialect.Target{Database: e.Table.GetDatabase(), Schema: e.Table.GetSchema(), Table: e.Table.GetTable()}
	var design *sqldialect.TableDesign
	if e.Format == SQL && e.Options.SQLIncludeDDL {
		if si, ok := engine.As[engine.SchemaInspector](conn); ok {
			if td, err := si.DescribeTable(ctx, target.Database, target.Schema, target.Table); err == nil {
				design = DesignOfTable(td, e.Columns)
			}
		}
	}
	var sink *RowsToWriter
	defer func() { sink.Abort() }()
	sink = &RowsToWriter{Ctx: ctx, Run: run, Only: e.Columns, NewFile: func(cols []engine.Column) (dataformat.Writer, error) {
		if design == nil {
			design = DesignOfColumns(cols)
		}
		return NewRowWriter(run.Output(), RowFormat{
			Format: e.Format, Options: e.Options, Dialect: dialect, Target: target, Design: design, Parquet: e.Parquet,
		})
	}}
	if _, err := ex.Execute(ctx, stmt, sink); err != nil {
		return err
	}
	return sink.Close()
}

// CollectionExport selects the documents of one collection and how they are written.
type CollectionExport struct {
	Collection *queravuev1.CollectionRef
	Filter     string
	Sort       string
	Projection string
	FieldPaths []string
	Format     Format
	Options    Options
	Parquet    ParquetConfig
}

// Tabular reports whether documents become rows, which needs field paths.
func (e CollectionExport) Tabular() bool { return e.Format != JSON && e.Format != NDJSON }

// Check rejects a format or field selection a collection cannot export.
func (e CollectionExport) Check() *Error {
	switch {
	case e.Format == SQL:
		return &Error{Kind: KindUnsupported, Message: "collections cannot be exported as SQL"}
	case e.Tabular() && len(e.FieldPaths) == 0:
		return &Error{Kind: KindMapping, Message: "choose the field paths that become columns"}
	}
	return nil
}

// ExportCollection finds the documents on conn and writes them to run.
func ExportCollection(ctx context.Context, conn engine.Conn, e CollectionExport, run *ExportRun) error {
	ds, ok := engine.As[engine.DocumentStore](conn)
	if !ok {
		return newError(KindUnsupported, "connection does not support documents")
	}
	find := engine.FindOptions{
		Database: e.Collection.GetDatabase(), Collection: e.Collection.GetCollection(),
		Filter: e.Filter, Sort: e.Sort, Projection: e.Projection,
	}
	if !e.Tabular() {
		w, err := NewDocumentWriter(run.Output(), e.Format, e.Options.CanonicalJSON)
		if err != nil {
			return err
		}
		if err := ds.Find(ctx, find, &DocsToJSON{Ctx: ctx, Run: run, Writer: w}); err != nil {
			return err
		}
		return w.Close(ctx)
	}
	paths := NewPathExtractor(e.FieldPaths, e.Options.CanonicalJSON)
	w, err := NewRowWriter(run.Output(), RowFormat{Format: e.Format, Options: e.Options, Parquet: e.Parquet})
	if err != nil {
		return err
	}
	defer AbortWriter(w)
	if err := w.Columns(ctx, paths.Columns(e.FieldPaths)); err != nil {
		return err
	}
	if err := ds.Find(ctx, find, &DocsToRows{Ctx: ctx, Run: run, Writer: w, Paths: paths}); err != nil {
		return err
	}
	return w.Close(ctx)
}
