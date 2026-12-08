package syncpg

import (
	"context"
	"fmt"
	"slices"
	"strings"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// TablePair describes one source table mapped to one target table.
type TablePair struct {
	Source               changesource.Table
	Target               changesource.Table
	SourceDatabase       string
	TargetDatabase       string
	KeyColumns           []string
	ColumnMap            map[string]string
	IgnoredColumns       []string
	IgnoredTargetColumns []string
}

// ColumnMeta describes a PostgreSQL table column.
type ColumnMeta struct {
	Name       string
	TypeName   string
	NotNull    bool
	HasDefault bool
	Generated  bool
	Identity   string // "", "a" (always), "d" (by default)
	IsPK       bool
}

// ColumnMapping maps one source column to one target column.
type ColumnMapping struct {
	SourceName string
	TargetName string
}

// ResolvedTable holds validated column and key mappings for one synced table.
type ResolvedTable struct {
	Source            changesource.Table
	Target            changesource.Table
	Columns           []ColumnMapping
	SourceColumns     []string
	TargetColumns     []string
	SourceToTarget    map[string]string
	TargetToSource    map[string]string
	SourceKeyColumns  []string
	TargetKeyColumns  []string
	HasAlwaysIdentity bool
	SequenceColumns   []string
	AllSourceColumns  []string
}

// ResolveMappings inspects source and target catalogs and validates column
// mappings, ignored columns, nullability, keys, and type compatibility.
func ResolveMappings(ctx context.Context, srcConn, dstConn *pgx.Conn, pairs []TablePair) ([]*ResolvedTable, error) {
	resolved := make([]*ResolvedTable, 0, len(pairs))
	sourceDB, targetDB := srcConn.Config().Database, dstConn.Config().Database
	for _, pair := range pairs {
		if (pair.SourceDatabase != "" && pair.SourceDatabase != sourceDB) || (pair.TargetDatabase != "" && pair.TargetDatabase != targetDB) {
			return nil, &PreflightFailure{Kind: ErrKindInvalid, Message: "a table refers to a different database than its saved connection"}
		}
		srcTbl := normTable(pair.Source)
		dstTbl := normTable(pair.Target)
		if dstTbl.Name == "" {
			dstTbl = srcTbl
		}
		srcCols, err := loadTableColumns(ctx, srcConn, srcTbl)
		if err != nil {
			return nil, &PreflightFailure{
				Kind:    ErrKindPreflightFailed,
				Message: fmt.Sprintf("source table %s: %v", sqldialect.Postgres.QualifyTable(srcTbl.Schema, srcTbl.Name), err),
				Hint:    "Ensure the source table exists and is accessible.",
			}
		}
		dstCols, err := loadTableColumns(ctx, dstConn, dstTbl)
		if err != nil {
			return nil, &PreflightFailure{
				Kind:    ErrKindPreflightFailed,
				Message: fmt.Sprintf("target table %s: %v", sqldialect.Postgres.QualifyTable(dstTbl.Schema, dstTbl.Name), err),
				Hint:    "Run schema diff and apply the migration to create the target table first.",
			}
		}
		rt, err := resolveTable(srcTbl, dstTbl, srcCols, dstCols, pair)
		if err != nil {
			return nil, err
		}
		replIdent, covered, err := loadSourceReplicaIdentity(ctx, srcConn, srcTbl, srcCols)
		if err != nil {
			return nil, &PreflightFailure{
				Kind:    ErrKindPreflightFailed,
				Message: fmt.Sprintf("source table %s replica identity: %v", sqldialect.Postgres.QualifyTable(srcTbl.Schema, srcTbl.Name), err),
			}
		}
		if err := validateKeyReplicaIdentity(srcTbl, rt.SourceKeyColumns, replIdent, covered); err != nil {
			return nil, err
		}
		resolved = append(resolved, rt)
	}
	return resolved, nil
}

func resolveTable(srcTbl, dstTbl changesource.Table, srcCols, dstCols []ColumnMeta, pair TablePair) (*ResolvedTable, error) {
	ignored := make(map[string]bool, len(pair.IgnoredColumns))
	for _, c := range pair.IgnoredColumns {
		ignored[c] = true
	}

	dstByName := make(map[string]ColumnMeta, len(dstCols))
	for _, c := range dstCols {
		dstByName[c.Name] = c
	}
	srcByName := make(map[string]ColumnMeta, len(srcCols))
	allSrcNames := make([]string, 0, len(srcCols))
	for _, c := range srcCols {
		srcByName[c.Name] = c
		if !c.Generated {
			allSrcNames = append(allSrcNames, c.Name)
		}
	}

	rt := &ResolvedTable{
		Source:           srcTbl,
		Target:           dstTbl,
		SourceToTarget:   make(map[string]string),
		TargetToSource:   make(map[string]string),
		AllSourceColumns: allSrcNames,
	}

	var unmappedSrc []string
	for _, sc := range srcCols {
		if sc.Generated || ignored[sc.Name] {
			continue
		}
		targetName := sc.Name
		if mapped, ok := pair.ColumnMap[sc.Name]; ok && mapped != "" {
			targetName = mapped
		}
		dc, ok := dstByName[targetName]
		if !ok || dc.Generated {
			unmappedSrc = append(unmappedSrc, sc.Name)
			continue
		}
		if !compatibleTypes(sc.TypeName, dc.TypeName) {
			return nil, &PreflightFailure{
				Kind: ErrKindTypesNotComparable,
				Message: fmt.Sprintf("column %s.%s (%s) is not compatible with target %s.%s (%s)",
					srcTbl.Name, sc.Name, sc.TypeName, dstTbl.Name, dc.Name, dc.TypeName),
				Hint: "Align the column types with a schema migration or ignore the column.",
			}
		}
		rt.Columns = append(rt.Columns, ColumnMapping{SourceName: sc.Name, TargetName: dc.Name})
		rt.SourceColumns = append(rt.SourceColumns, sc.Name)
		rt.TargetColumns = append(rt.TargetColumns, dc.Name)
		rt.SourceToTarget[sc.Name] = dc.Name
		rt.TargetToSource[dc.Name] = sc.Name
		if dc.Identity == "a" {
			rt.HasAlwaysIdentity = true
		}
		if dc.Identity != "" || dc.HasDefault {
			rt.SequenceColumns = append(rt.SequenceColumns, dc.Name)
		}
	}

	var unmappedDst []string
	for _, dc := range dstCols {
		if dc.Generated {
			continue
		}
		if _, mapped := rt.TargetToSource[dc.Name]; mapped {
			continue
		}
		if dc.NotNull && !dc.HasDefault && dc.Identity == "" {
			return nil, &PreflightFailure{
				Kind:    ErrKindUnmappedColumns,
				Message: fmt.Sprintf("target column %s.%s is NOT NULL without a default and has no mapped source column", dstTbl.Name, dc.Name),
				Hint:    "Map a source column to it, add a DEFAULT on the target, or make it nullable.",
			}
		}
		if !slices.Contains(pair.IgnoredTargetColumns, dc.Name) {
			unmappedDst = append(unmappedDst, dc.Name)
		}
	}

	if len(unmappedSrc) > 0 || len(unmappedDst) > 0 {
		return nil, &PreflightFailure{
			Kind: ErrKindUnmappedColumns,
			Message: fmt.Sprintf("table %s has unmapped columns (source: %v, target: %v)",
				srcTbl.Name, unmappedSrc, unmappedDst),
			Hint: "Map every column or add unmapped columns to ignored_columns.",
		}
	}

	if len(rt.Columns) == 0 {
		return nil, &PreflightFailure{
			Kind:    ErrKindInvalid,
			Message: fmt.Sprintf("table %s has no mapped columns", srcTbl.Name),
			Hint:    "Keep at least the key columns mapped.",
		}
	}

	srcKeys := pair.KeyColumns
	if len(srcKeys) == 0 {
		for _, sc := range srcCols {
			if sc.IsPK {
				srcKeys = append(srcKeys, sc.Name)
			}
		}
	}
	if len(srcKeys) == 0 {
		return nil, &PreflightFailure{
			Kind:    ErrKindKeyMissing,
			Message: fmt.Sprintf("table %s has no primary key and no key_columns specified", srcTbl.Name),
			Hint:    "Add a primary key or specify unique key_columns in the table pair.",
		}
	}

	for _, sk := range srcKeys {
		if _, ok := srcByName[sk]; !ok {
			return nil, &PreflightFailure{
				Kind:    ErrKindKeyMissing,
				Message: fmt.Sprintf("key column %s.%s does not exist on source", srcTbl.Name, sk),
			}
		}
		tk, ok := rt.SourceToTarget[sk]
		if !ok {
			return nil, &PreflightFailure{
				Kind:    ErrKindKeyMissing,
				Message: fmt.Sprintf("key column %s.%s must be mapped (cannot be ignored)", srcTbl.Name, sk),
			}
		}
		rt.SourceKeyColumns = append(rt.SourceKeyColumns, sk)
		rt.TargetKeyColumns = append(rt.TargetKeyColumns, tk)
	}

	return rt, nil
}

func loadTableColumns(ctx context.Context, conn *pgx.Conn, tbl changesource.Table) ([]ColumnMeta, error) {
	var exists bool
	if err := conn.QueryRow(ctx, `
		SELECT EXISTS (
			SELECT 1 FROM pg_class c
			JOIN pg_namespace n ON n.oid = c.relnamespace
			WHERE n.nspname = $1 AND c.relname = $2 AND c.relkind IN ('r', 'p')
		)`, tbl.Schema, tbl.Name).Scan(&exists); err != nil {
		return nil, fmt.Errorf("check table existence: %w", err)
	}
	if !exists {
		return nil, fmt.Errorf("table does not exist")
	}

	rows, err := conn.Query(ctx, `
		SELECT a.attname,
		       format_type(a.atttypid, a.atttypmod),
		       a.attnotnull,
		       a.atthasdef,
		       a.attgenerated::text,
		       a.attidentity::text,
		       COALESCE(EXISTS (
		           SELECT 1 FROM pg_index i
		           WHERE i.indrelid = a.attrelid
		             AND i.indisprimary
		             AND a.attnum = ANY(i.indkey)
		       ), false)
		FROM pg_attribute a
		JOIN pg_class c ON c.oid = a.attrelid
		JOIN pg_namespace n ON n.oid = c.relnamespace
		WHERE n.nspname = $1 AND c.relname = $2
		  AND a.attnum > 0 AND NOT a.attisdropped
		ORDER BY a.attnum`,
		tbl.Schema, tbl.Name,
	)
	if err != nil {
		return nil, fmt.Errorf("query columns: %w", err)
	}
	defer rows.Close()

	var cols []ColumnMeta
	for rows.Next() {
		var col ColumnMeta
		var gen string
		if err := rows.Scan(&col.Name, &col.TypeName, &col.NotNull, &col.HasDefault, &gen, &col.Identity, &col.IsPK); err != nil {
			return nil, fmt.Errorf("scan column: %w", err)
		}
		col.Generated = gen != ""
		cols = append(cols, col)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterate columns: %w", err)
	}
	return cols, nil
}

func loadSourceReplicaIdentity(ctx context.Context, conn *pgx.Conn, tbl changesource.Table, cols []ColumnMeta) (string, map[string]bool, error) {
	var replIdent string
	if err := conn.QueryRow(ctx, `
		SELECT c.relreplident::text
		FROM pg_class c
		JOIN pg_namespace n ON n.oid = c.relnamespace
		WHERE n.nspname = $1 AND c.relname = $2 AND c.relkind IN ('r', 'p')`,
		tbl.Schema, tbl.Name,
	).Scan(&replIdent); err != nil {
		return "", nil, fmt.Errorf("read replica identity: %w", err)
	}

	covered := make(map[string]bool, len(cols))
	switch replIdent {
	case "f":
		for _, c := range cols {
			covered[c.Name] = true
		}
	case "d":
		for _, c := range cols {
			if c.IsPK {
				covered[c.Name] = true
			}
		}
	case "i":
		rows, err := conn.Query(ctx, `
			SELECT a.attname
			FROM pg_index i
			JOIN pg_class c ON c.oid = i.indrelid
			JOIN pg_namespace n ON n.oid = c.relnamespace
			JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum = ANY(i.indkey)
			WHERE n.nspname = $1 AND c.relname = $2 AND i.indisreplident`,
			tbl.Schema, tbl.Name,
		)
		if err != nil {
			return "", nil, fmt.Errorf("query replica identity index: %w", err)
		}
		defer rows.Close()
		for rows.Next() {
			var name string
			if err := rows.Scan(&name); err != nil {
				return "", nil, fmt.Errorf("scan replica identity column: %w", err)
			}
			covered[name] = true
		}
		if err := rows.Err(); err != nil {
			return "", nil, fmt.Errorf("iterate replica identity columns: %w", err)
		}
	}
	return replIdent, covered, nil
}

func validateKeyReplicaIdentity(srcTbl changesource.Table, keyCols []string, replIdent string, covered map[string]bool) error {
	for _, k := range keyCols {
		if !covered[k] {
			qName := sqldialect.Postgres.QualifyTable(srcTbl.Schema, srcTbl.Name)
			return &PreflightFailure{
				Kind:    ErrKindKeyMissing,
				Message: fmt.Sprintf("key column %s.%s is not carried by source replica identity (%s)", srcTbl.Name, k, replIdent),
				Hint:    fmt.Sprintf("Use the table's primary key or run ALTER TABLE %s REPLICA IDENTITY FULL;", qName),
			}
		}
	}
	return nil
}

func normTable(t changesource.Table) changesource.Table {
	if t.Schema == "" {
		t.Schema = "public"
	}
	return t
}

func compatibleTypes(srcType, dstType string) bool {
	return typeFamily(srcType) == typeFamily(dstType)
}

func typeFamily(pgType string) string {
	t := strings.ToLower(strings.TrimSpace(pgType))
	if idx := strings.IndexByte(t, '('); idx >= 0 && !strings.HasSuffix(t, "[]") {
		t = strings.TrimSpace(t[:idx])
	}
	if strings.HasSuffix(t, "[]") {
		return "array:" + typeFamily(strings.TrimSuffix(t, "[]"))
	}
	switch t {
	case "smallint", "int2", "integer", "int", "int4", "bigint", "int8", "smallserial", "serial2", "serial", "serial4", "bigserial", "serial8":
		return "int"
	case "real", "float4", "double precision", "float8", "numeric", "decimal":
		return "number"
	case "boolean", "bool":
		return "bool"
	case "text", "character varying", "varchar", "character", "char", "bpchar", "citext", "name":
		return "text"
	case "bytea":
		return "bytea"
	case "uuid":
		return "uuid"
	case "date":
		return "date"
	case "time", "time without time zone", "time with time zone", "timetz":
		return "time"
	case "timestamp", "timestamp without time zone", "timestamp with time zone", "timestamptz":
		return "timestamp"
	case "json", "jsonb":
		return "json"
	default:
		return t
	}
}
