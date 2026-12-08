package datasync

import (
	"context"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// TableMeta holds target table metadata needed for DML generation, FK ordering, and pre-flight checks.
type TableMeta struct {
	Details            engine.TableDetails
	DML                sqldialect.DMLTable
	GeneratedCols      map[string]bool
	GeneratedList      []string
	MissingNotNullCols []string
	NonDeferrableFKs   map[string]bool
}

// InspectTargetSQL reads target columns, foreign keys, generated columns, and identity mode.
func InspectTargetSQL(ctx context.Context, ep datacompare.Endpoint, mappedTargetCols map[string]bool) (TableMeta, error) {
	if ep.Dialect == nil {
		return TableMeta{}, newError(ErrUnsupported, "target is not a SQL engine", "")
	}
	if ep.Dialect.ID() == "clickhouse" {
		return TableMeta{}, newError(ErrUnsupported, "ClickHouse is compare-only; row-level sync is not supported", "")
	}
	inspector, ok := engine.As[engine.SchemaInspector](ep.Conn)
	if !ok {
		return TableMeta{}, newError(ErrUnsupported, "target engine cannot describe tables", "")
	}
	runCtx, finish, err := ep.Begin(ctx)
	if err != nil {
		return TableMeta{}, err
	}
	defer finish()

	ref := ep.Table
	details, err := inspector.DescribeTable(runCtx, ref.GetDatabase(), ref.GetSchema(), ref.GetTable())
	if err != nil {
		return TableMeta{}, redactEngineErr("describe target table", err)
	}

	meta := TableMeta{
		Details:          details,
		GeneratedCols:    make(map[string]bool),
		NonDeferrableFKs: make(map[string]bool),
		DML: sqldialect.DMLTable{
			Database: ref.GetDatabase(),
			Schema:   ref.GetSchema(),
			Table:    ref.GetTable(),
		},
	}

	if ex, hasExec := engine.As[engine.Executor](ep.Conn); hasExec {
		if err := inspectCatalogExtras(runCtx, ex, ep.Dialect, &meta); err != nil {
			return TableMeta{}, err
		}
	}
	for _, col := range details.Columns {
		if meta.DML.Identity == sqldialect.IdentityNone &&
			(col.Identity || (ep.Dialect.ID() == "duckdb" && col.DefaultValue != nil && strings.Contains(strings.ToLower(*col.DefaultValue), "nextval("))) {
			meta.DML.Identity = sqldialect.IdentityByDefault
			meta.DML.IdentityCol = col.Name
		}
	}
	for _, col := range details.Columns {
		if meta.GeneratedCols[col.Name] || mappedTargetCols[col.Name] {
			continue
		}
		if !col.Nullable && col.DefaultValue == nil && !col.Identity {
			meta.MissingNotNullCols = append(meta.MissingNotNullCols, col.Name)
		}
	}
	return meta, nil
}

func inspectCatalogExtras(ctx context.Context, ex engine.Executor, d sqldialect.Dialect, meta *TableMeta) error {
	schema := meta.DML.Schema
	if schema == "" && d.ID() == "mysql" {
		schema = meta.DML.Database
	}
	table := meta.DML.Table
	switch d.ID() {
	case "postgres":
		if err := queryExtras(ctx, ex,
			`SELECT a.attname, a.attgenerated::text, a.attidentity::text,
       COALESCE(pg_get_serial_sequence(quote_ident(n.nspname) || '.' || quote_ident(c.relname), a.attname), '')
FROM pg_attribute a
JOIN pg_class c ON c.oid = a.attrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = COALESCE(NULLIF($1, ''), current_schema()) AND c.relname = $2 AND a.attnum > 0 AND NOT a.attisdropped`,
			[]engine.Value{engine.Text(schema), engine.Text(table)},
			func(row []engine.Value) {
				if len(row) < 4 {
					return
				}
				name := row[0].Str
				if row[1].Str != "" {
					meta.addGenerated(name)
				}
				switch row[2].Str {
				case "a":
					meta.DML.Identity = sqldialect.IdentityAlways
					meta.DML.IdentityCol = name
				case "d":
					meta.DML.Identity = sqldialect.IdentityByDefault
					meta.DML.IdentityCol = name
				default:
					if row[3].Str != "" && meta.DML.Identity == sqldialect.IdentityNone {
						meta.DML.Identity = sqldialect.IdentityByDefault
						meta.DML.IdentityCol = name
					}
				}
			},
		); err != nil {
			return err
		}
		return queryExtras(ctx, ex,
			`SELECT con.conname, con.condeferrable
FROM pg_constraint con
JOIN pg_class c ON c.oid = con.conrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE con.contype = 'f' AND n.nspname = COALESCE(NULLIF($1, ''), current_schema()) AND c.relname = $2`,
			[]engine.Value{engine.Text(schema), engine.Text(table)},
			func(row []engine.Value) {
				if len(row) >= 2 && !row[1].Bool && row[1].Int == 0 {
					meta.NonDeferrableFKs[strings.ToLower(row[0].Str)] = true
				}
			},
		)
	case "sqlite":
		return queryExtras(ctx, ex,
			fmt.Sprintf("PRAGMA table_xinfo(%s)", d.QuoteIdent(table)),
			nil,
			func(row []engine.Value) {
				if len(row) < 7 {
					return
				}
				if row[6].Int == 2 || row[6].Int == 3 {
					meta.addGenerated(row[1].Str)
				}
			},
		)
	case "mysql":
		return queryExtras(ctx, ex,
			`SELECT COLUMN_NAME, EXTRA FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = COALESCE(NULLIF(?, ''), DATABASE()) AND TABLE_NAME = ?`,
			[]engine.Value{engine.Text(schema), engine.Text(table)},
			func(row []engine.Value) {
				if len(row) < 2 {
					return
				}
				if strings.Contains(strings.ToUpper(row[1].Str), "GENERATED") {
					meta.addGenerated(row[0].Str)
				}
			},
		)
	case "mssql":
		return queryExtras(ctx, ex,
			`SELECT c.name, c.is_computed, c.is_identity
FROM sys.columns c
JOIN sys.tables t ON t.object_id = c.object_id
JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE s.name = COALESCE(NULLIF(@p1, ''), SCHEMA_NAME()) AND t.name = @p2`,
			[]engine.Value{engine.Text(schema), engine.Text(table)},
			func(row []engine.Value) {
				if len(row) < 3 {
					return
				}
				if row[1].Bool || row[1].Int == 1 {
					meta.addGenerated(row[0].Str)
				}
				if row[2].Bool || row[2].Int == 1 {
					meta.DML.Identity = sqldialect.IdentityByDefault
					meta.DML.IdentityCol = row[0].Str
				}
			},
		)
	case "oracle":
		if err := queryExtras(ctx, ex,
			`SELECT column_name, virtual_column FROM all_tab_cols WHERE owner = COALESCE(NULLIF(:1, ''), USER) AND table_name = :2`,
			[]engine.Value{engine.Text(schema), engine.Text(table)},
			func(row []engine.Value) {
				if len(row) >= 2 && strings.EqualFold(row[1].Str, "YES") {
					meta.addGenerated(row[0].Str)
				}
			},
		); err != nil {
			return err
		}
		if err := queryExtras(ctx, ex,
			`SELECT column_name, generation_type FROM all_tab_identity_cols WHERE owner = COALESCE(NULLIF(:1, ''), USER) AND table_name = :2`,
			[]engine.Value{engine.Text(schema), engine.Text(table)},
			func(row []engine.Value) {
				if len(row) < 2 {
					return
				}
				meta.DML.IdentityCol = row[0].Str
				if strings.EqualFold(row[1].Str, "ALWAYS") {
					meta.DML.Identity = sqldialect.IdentityAlways
				} else {
					meta.DML.Identity = sqldialect.IdentityByDefault
				}
			},
		); err != nil {
			return err
		}
		return queryExtras(ctx, ex,
			`SELECT constraint_name, deferrable FROM all_constraints WHERE constraint_type = 'R' AND owner = COALESCE(NULLIF(:1, ''), USER) AND table_name = :2`,
			[]engine.Value{engine.Text(schema), engine.Text(table)},
			func(row []engine.Value) {
				if len(row) >= 2 && !strings.EqualFold(row[1].Str, "DEFERRABLE") {
					meta.NonDeferrableFKs[strings.ToLower(row[0].Str)] = true
				}
			},
		)
	case "duckdb":
		return queryExtras(ctx, ex,
			`SELECT column_name, is_generated FROM information_schema.columns WHERE table_schema = COALESCE(NULLIF(?, ''), current_schema()) AND table_name = ?`,
			[]engine.Value{engine.Text(schema), engine.Text(table)},
			func(row []engine.Value) {
				if len(row) >= 2 && strings.EqualFold(row[1].Str, "ALWAYS") {
					meta.addGenerated(row[0].Str)
				}
			},
		)
	}
	return nil
}

func (m *TableMeta) addGenerated(col string) {
	if !m.GeneratedCols[col] {
		m.GeneratedCols[col] = true
		m.GeneratedList = append(m.GeneratedList, col)
	}
}

type extraSink struct {
	handle func([]engine.Value)
}

func (*extraSink) Columns([]engine.Column) error { return nil }
func (s *extraSink) Batch(rows [][]engine.Value) error {
	for _, r := range rows {
		s.handle(r)
	}
	return nil
}

func queryExtras(ctx context.Context, ex engine.Executor, sql string, params []engine.Value, handle func([]engine.Value)) error {
	_, err := ex.Execute(ctx, engine.Statement{SQL: sql, Params: params}, &extraSink{handle: handle})
	if err != nil {
		return redactEngineErr("inspect target columns", err)
	}
	return nil
}
