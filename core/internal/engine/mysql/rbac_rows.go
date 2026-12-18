package mysql

import (
	"context"
	"database/sql"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const maxSystemRows = 50000

type row map[string]string

func scanRows(rows *sql.Rows) ([]row, error) {
	defer func() { _ = rows.Close() }()
	cols, err := rows.Columns()
	if err != nil {
		return nil, fmt.Errorf("columns: %w", err)
	}
	names := make([]string, len(cols))
	for i, c := range cols {
		names[i] = strings.ToLower(c)
	}
	var out []row
	for rows.Next() {
		vals := make([]sql.NullString, len(cols))
		dest := make([]any, len(cols))
		for i := range vals {
			dest[i] = &vals[i]
		}
		if err := rows.Scan(dest...); err != nil {
			return nil, fmt.Errorf("scan: %w", err)
		}
		r := make(row, len(cols))
		for i, v := range vals {
			r[names[i]] = v.String
		}
		out = append(out, r)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("rows: %w", err)
	}
	return out, nil
}

func (c *Conn) queryRows(ctx context.Context, conn *sql.Conn, op, query string, args ...any) ([]row, error) {
	rows, err := conn.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, classify(c.id, op, err, engine.Secret{})
	}
	out, err := scanRows(rows)
	if err != nil {
		return nil, classify(c.id, op, err, engine.Secret{})
	}
	return out, nil
}

func (r row) ref(userKey, hostKey string) engine.PrincipalRef {
	return engine.PrincipalRef{Name: r[userKey], Host: r[hostKey]}
}

func truthy(s string) bool {
	switch strings.ToLower(s) {
	case "y", "yes", "true", "1":
		return true
	}
	return false
}

func tupleIn(cols string, refs []engine.PrincipalRef) (string, []any) {
	marks := strings.TrimSuffix(strings.Repeat("(?, ?), ", len(refs)), ", ")
	args := make([]any, 0, 2*len(refs))
	for _, r := range refs {
		args = append(args, r.Name, r.Host)
	}
	return "(" + cols + ") IN (" + marks + ")", args
}

// splitAccount splits "user@host" at the last "@", since host patterns hold none.
func splitAccount(s string) engine.PrincipalRef {
	i := strings.LastIndex(s, "@")
	if i < 0 {
		return engine.PrincipalRef{Name: s}
	}
	return engine.PrincipalRef{Name: s[:i], Host: s[i+1:]}
}

func joinAccount(ref engine.PrincipalRef) string { return ref.Name + "@" + ref.Host }

func pageSize(p engine.PageQuery) int {
	if p.Size <= 0 {
		return engine.DefaultPageSize
	}
	return min(p.Size, engine.MaxPageSize)
}

func isBuiltIn(v Variant, name string) bool {
	switch v {
	case VariantMariaDB:
		return name == "mariadb.sys" || strings.EqualFold(name, "PUBLIC")
	case VariantMySQL:
		return name == "mysql.sys" || name == "mysql.session" || name == "mysql.infoschema"
	}
	return false
}

// roleRef gives a MySQL role without a host the default host '%'.
func roleRef(v Variant, ref engine.PrincipalRef) engine.PrincipalRef {
	if v != VariantMariaDB && ref.Host == "" {
		ref.Host = "%"
	}
	return ref
}
