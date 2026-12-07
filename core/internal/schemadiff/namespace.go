package schemadiff

import "context"

var currentDatabaseQuery = map[Family]string{
	Postgres: `SELECT current_database()`,
	MSSQL:    `SELECT DB_NAME()`,
}

var schemaExistsQuery = map[Family]string{
	Postgres: `SELECT 1 FROM pg_namespace WHERE nspname = COALESCE(NULLIF($1, ''), current_schema())`,
	MySQL:    `SELECT 1 FROM information_schema.SCHEMATA WHERE SCHEMA_NAME = COALESCE(NULLIF(?, ''), DATABASE())`,
	MSSQL:    `SELECT 1 FROM sys.schemas WHERE name = COALESCE(NULLIF(@p1, ''), SCHEMA_NAME())`,
}

// CurrentDatabase names the database the connection is open on; empty for families without one.
func CurrentDatabase(ctx context.Context, q Querier, family Family) (string, error) {
	query, ok := currentDatabaseQuery[family]
	if !ok {
		return "", nil
	}
	var name string
	err := each(ctx, q, query, nil, func(r Rows) error { return r.Scan(&name) })
	return name, err
}

// SchemaExists tells a missing schema from an empty one, since a catalog read returns no rows for both.
func SchemaExists(ctx context.Context, q Querier, family Family, schema string) (bool, error) {
	query, ok := schemaExistsQuery[family]
	if !ok {
		return true, nil
	}
	found := false
	err := each(ctx, q, query, []any{schema}, func(Rows) error { found = true; return nil })
	return found, err
}
