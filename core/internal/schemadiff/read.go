package schemadiff

import (
	"context"
	"database/sql"
	"fmt"
	"sort"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

// queries holds one catalog query per kind of object; each returns the row
// layout documented on its scan method. An empty query is skipped.
type queries struct {
	columns, indexes, uniques, checks, foreignKeys string
	views, viewDeps, unsupported                   string
	takesSchema                                    bool
}

// argsFor binds the schema once per placeholder; $1 and @p1 are numbered, ? is positional.
func (qs queries) argsFor(query, schema string) []any {
	if !qs.takesSchema {
		return nil
	}
	args := make([]any, max(strings.Count(query, "?"), 1))
	for i := range args {
		args[i] = schema
	}
	return args
}

func queriesFor(f Family) (queries, error) {
	switch f {
	case Postgres:
		return postgresQueries, nil
	case MySQL:
		return mysqlQueries, nil
	case MSSQL:
		return mssqlQueries, nil
	case SQLite:
		return sqliteQueries, nil
	}
	return queries{}, fmt.Errorf("schemadiff: no snapshot reader for %q", f)
}

// Read builds the snapshot of one schema with one query per kind of object,
// whatever the number of tables.
func Read(ctx context.Context, q Querier, family Family, schema string) (*Snapshot, error) {
	qs, err := queriesFor(family)
	if err != nil {
		return nil, err
	}
	if family == SQLite && schema != "" && schema != "main" {
		return nil, fmt.Errorf("schemadiff: sqlite: only the main schema is read, not %q", schema)
	}
	if family == MySQL {
		isMariaDB, err := probeMariaDB(ctx, q)
		if err != nil {
			return nil, fmt.Errorf("schemadiff: mysql: detect flavor: %w", err)
		}
		if isMariaDB {
			qs.checks = mariadbChecks
		}
	}
	b := &builder{snap: &Snapshot{Family: family, Schema: schema, Unsupported: map[string]uint64{}}, byName: map[string]int{}}
	steps := []struct {
		query string
		scan  func(Rows) error
	}{
		{qs.columns, b.scanColumn},
		{qs.indexes, b.scanIndex},
		{qs.uniques, b.scanUnique},
		{qs.checks, b.scanCheck},
		{qs.foreignKeys, b.scanForeignKey},
		{qs.views, b.scanView},
		{qs.viewDeps, b.scanViewDependency},
		{qs.unsupported, b.scanUnsupported},
	}
	for _, s := range steps {
		if s.query == "" {
			continue
		}
		if err := each(ctx, q, s.query, qs.argsFor(s.query, schema), s.scan); err != nil {
			return nil, fmt.Errorf("schemadiff: %s: read catalog: %w", family, err)
		}
	}
	switch family {
	case SQLite:
		finishSQLite(b)
	case MySQL:
		guessViewDependencies(b, sqlsplit.MySQL)
	}
	sort.Slice(b.snap.Tables, func(i, j int) bool { return b.snap.Tables[i].Name < b.snap.Tables[j].Name })
	sort.Strings(b.snap.Views)
	Normalize(b.snap)
	return b.snap, nil
}

func probeMariaDB(ctx context.Context, q Querier) (bool, error) {
	var isMariaDB bool
	err := each(ctx, q, mysqlIsMariaDB, nil, func(r Rows) error { return r.Scan(&isMariaDB) })
	return isMariaDB, err
}

func each(ctx context.Context, q Querier, query string, args []any, scan func(Rows) error) error {
	rows, err := q.Query(ctx, query, args...)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		if err := scan(rows); err != nil {
			return err
		}
	}
	return rows.Err()
}

type builder struct {
	snap       *Snapshot
	byName     map[string]int
	viewSource map[string]string
}

func (b *builder) table(name string) *Table {
	i, ok := b.byName[name]
	if !ok {
		return nil
	}
	return &b.snap.Tables[i]
}

// scanColumn: table, column, ordinal, type, nullable, default, identity, collation, primary key position.
func (b *builder) scanColumn(r Rows) error {
	var table string
	var ordinal, pk int64
	var c engine.ColumnDef
	var def, coll sql.NullString
	if err := r.Scan(&table, &c.Name, &ordinal, &c.TypeName, &c.Nullable, &def, &c.Identity, &coll, &pk); err != nil {
		return err
	}
	if def.Valid {
		c.DefaultValue = &def.String
	}
	if coll.Valid {
		c.Collation = &coll.String
	}
	c.PrimaryKeyOrder = int(pk)
	c.IsPrimaryKey = pk > 0
	i, ok := b.byName[table]
	if !ok {
		i = len(b.snap.Tables)
		b.byName[table] = i
		b.snap.Tables = append(b.snap.Tables, Table{Name: table})
	}
	b.snap.Tables[i].Columns = append(b.snap.Tables[i].Columns, c)
	return nil
}

// scanIndex: table, index, unique, method, predicate, position, descending, column.
func (b *builder) scanIndex(r Rows) error {
	var table, name, column string
	var method, predicate sql.NullString
	var unique, descending bool
	var pos int64
	if err := r.Scan(&table, &name, &unique, &method, &predicate, &pos, &descending, &column); err != nil {
		return err
	}
	t := b.table(table)
	if t == nil {
		return nil
	}
	if n := len(t.Indexes); n > 0 && t.Indexes[n-1].Name == name {
		t.Indexes[n-1].Columns = append(t.Indexes[n-1].Columns, column)
		t.Indexes[n-1].Descending = append(t.Indexes[n-1].Descending, descending)
		return nil
	}
	t.Indexes = append(t.Indexes, Index{
		IndexDef: engine.IndexDef{Name: name, Columns: []string{column}, IsUnique: unique},
		Method:   method.String, Predicate: predicate.String, Descending: []bool{descending},
	})
	return nil
}

// scanUnique: table, constraint, position, column.
func (b *builder) scanUnique(r Rows) error {
	var table, name, column string
	var pos int64
	if err := r.Scan(&table, &name, &pos, &column); err != nil {
		return err
	}
	t := b.table(table)
	if t == nil {
		return nil
	}
	if n := len(t.Uniques); n > 0 && t.Uniques[n-1].Name == name {
		t.Uniques[n-1].Columns = append(t.Uniques[n-1].Columns, column)
		return nil
	}
	t.Uniques = append(t.Uniques, Unique{Name: name, Columns: []string{column}})
	return nil
}

// scanCheck: table, constraint, expression.
func (b *builder) scanCheck(r Rows) error {
	var table string
	var c Check
	if err := r.Scan(&table, &c.Name, &c.Expression); err != nil {
		return err
	}
	if t := b.table(table); t != nil {
		t.Checks = append(t.Checks, c)
	}
	return nil
}

// scanForeignKey: table, constraint, position, column, referenced schema
// (empty for the same schema), referenced table, referenced column, delete
// action, update action.
func (b *builder) scanForeignKey(r Rows) error {
	var table, name, column, refSchema, refTable string
	var refColumn, onDelete, onUpdate sql.NullString
	var pos int64
	if err := r.Scan(&table, &name, &pos, &column, &refSchema, &refTable, &refColumn, &onDelete, &onUpdate); err != nil {
		return err
	}
	t := b.table(table)
	if t == nil {
		return nil
	}
	if n := len(t.ForeignKeys); n > 0 && t.ForeignKeys[n-1].Name == name {
		fk := &t.ForeignKeys[n-1]
		fk.Columns = append(fk.Columns, column)
		fk.ReferencedColumns = append(fk.ReferencedColumns, refColumn.String)
		return nil
	}
	t.ForeignKeys = append(t.ForeignKeys, engine.ForeignKeyDef{
		Name: name, Columns: []string{column}, ReferencedSchema: refSchema, ReferencedTable: refTable,
		ReferencedColumns: []string{refColumn.String},
		OnDelete:          parseAction(onDelete.String), OnUpdate: parseAction(onUpdate.String),
	})
	return nil
}

func parseAction(code string) engine.ReferentialAction {
	switch code {
	case "a":
		return engine.ReferentialNoAction
	case "r":
		return engine.ReferentialRestrict
	case "c":
		return engine.ReferentialCascade
	case "n":
		return engine.ReferentialSetNull
	case "d":
		return engine.ReferentialSetDefault
	}
	return engine.ParseReferentialAction(code)
}

// scanView: name, definition (only where the catalog has no dependency view).
func (b *builder) scanView(r Rows) error {
	var name string
	var definition sql.NullString
	if err := r.Scan(&name, &definition); err != nil {
		return err
	}
	b.snap.Views = append(b.snap.Views, name)
	if definition.Valid {
		if b.viewSource == nil {
			b.viewSource = map[string]string{}
		}
		b.viewSource[name] = definition.String
	}
	return nil
}

// scanViewDependency: view, table, column (null for the table as a whole).
func (b *builder) scanViewDependency(r Rows) error {
	var d ViewDependency
	var column sql.NullString
	if err := r.Scan(&d.View, &d.Table, &column); err != nil {
		return err
	}
	d.Column = column.String
	b.snap.ViewDeps = append(b.snap.ViewDeps, d)
	return nil
}

// scanUnsupported: kind, count.
func (b *builder) scanUnsupported(r Rows) error {
	var kind string
	var n int64
	if err := r.Scan(&kind, &n); err != nil {
		return err
	}
	if n > 0 {
		b.snap.Unsupported[kind] += uint64(n)
	}
	return nil
}
