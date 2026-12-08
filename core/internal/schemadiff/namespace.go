package schemadiff

import (
	"context"
	"errors"
	"fmt"
	"strings"
)

// Namespace sentinel errors for CheckDatabaseAndSchema.
var (
	ErrDatabaseMismatch = errors.New("schemadiff: database mismatch")
	ErrSchemaNotFound   = errors.New("schemadiff: schema not found")
)

// NamespaceError describes a database or schema mismatch on a compare side.
type NamespaceError struct {
	Err     error
	Message string
	Hint    string
}

func (e *NamespaceError) Error() string { return e.Message }
func (e *NamespaceError) Unwrap() error { return e.Err }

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

// CheckDatabaseAndSchema verifies the connection's database (when set outside MySQL)
// and that the target schema exists.
func CheckDatabaseAndSchema(ctx context.Context, q Querier, family Family, database, schema string) error {
	if database != "" && family != MySQL {
		current, err := CurrentDatabase(ctx, q, family)
		if err != nil {
			return fmt.Errorf("schemadiff: read current database: %w", err)
		}
		if current == "" {
			current = "main"
		}
		if !strings.EqualFold(database, current) {
			return &NamespaceError{
				Err:     ErrDatabaseMismatch,
				Message: fmt.Sprintf("the connection is open on database %q, not %q", current, database),
				Hint:    "use a saved connection for that database",
			}
		}
	}
	exists, err := SchemaExists(ctx, q, family, schema)
	if err != nil {
		return fmt.Errorf("schemadiff: check schema: %w", err)
	}
	if !exists {
		return &NamespaceError{
			Err:     ErrSchemaNotFound,
			Message: fmt.Sprintf("schema %q does not exist or is not visible", schema),
			Hint:    "check the name",
		}
	}
	return nil
}
