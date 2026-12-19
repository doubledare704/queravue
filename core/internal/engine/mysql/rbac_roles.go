package mysql

import (
	"context"
	"database/sql"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const (
	maxRoleDepth    = 16
	maxClosureRoles = 256
)

type roleEdge struct {
	member, role engine.PrincipalRef
	admin        bool
}

// edgesOf returns the roles granted directly to members, in one query.
func (c *Conn) edgesOf(ctx context.Context, conn *sql.Conn, members []engine.PrincipalRef) ([]roleEdge, error) {
	var query string
	var cond string
	var args []any
	if c.variant == VariantMariaDB {
		cond, args = tupleIn("User, Host", members)
		query = `SELECT User AS member_user, Host AS member_host, Role AS role_user, '' AS role_host, Admin_option AS admin_option
			FROM mysql.roles_mapping WHERE ` + cond + ` ORDER BY User, Host, Role`
	} else {
		cond, args = tupleIn("TO_USER, TO_HOST", members)
		query = `SELECT TO_USER AS member_user, TO_HOST AS member_host, FROM_USER AS role_user, FROM_HOST AS role_host, WITH_ADMIN_OPTION AS admin_option
			FROM mysql.role_edges WHERE ` + cond + ` ORDER BY TO_USER, TO_HOST, FROM_USER, FROM_HOST`
	}
	rows, err := c.queryRows(ctx, conn, "list memberships", query, args...)
	if err != nil {
		return nil, err
	}
	edges := make([]roleEdge, len(rows))
	for i, r := range rows {
		edges[i] = roleEdge{member: r.ref("member_user", "member_host"), role: r.ref("role_user", "role_host"), admin: truthy(r["admin_option"])}
	}
	return edges, nil
}

// roleClosure walks role edges breadth first, one query per level, and is
// bounded in depth and size, so cycles end.
func (c *Conn) roleClosure(ctx context.Context, conn *sql.Conn, start engine.PrincipalRef) ([]engine.PrincipalRef, error) {
	seen := map[engine.PrincipalRef]bool{start: true}
	frontier := []engine.PrincipalRef{start}
	var out []engine.PrincipalRef
	for depth := 0; depth < maxRoleDepth && len(frontier) > 0 && len(out) < maxClosureRoles; depth++ {
		edges, err := c.edgesOf(ctx, conn, frontier)
		if err != nil {
			return nil, err
		}
		frontier = nil
		for _, e := range edges {
			if !seen[e.role] && len(out) < maxClosureRoles {
				seen[e.role] = true
				out = append(out, e.role)
				frontier = append(frontier, e.role)
			}
		}
	}
	return out, nil
}

func (c *Conn) sessionAccount(ctx context.Context, conn *sql.Conn) (engine.PrincipalRef, error) {
	var account string
	if err := conn.QueryRowContext(ctx, "SELECT CURRENT_USER()").Scan(&account); err != nil {
		return engine.PrincipalRef{}, classify(c.id, "session account", err, engine.Secret{})
	}
	return splitAccount(account), nil
}

// activeRoles parses CURRENT_ROLE(): `r`@`h` pairs on MySQL and TiDB, a bare name on MariaDB.
func activeRoles(v Variant, s sql.NullString) []engine.PrincipalRef {
	if !s.Valid || s.String == "" || s.String == "NONE" {
		return nil
	}
	if v == VariantMariaDB {
		return []engine.PrincipalRef{{Name: s.String}}
	}
	var out []engine.PrincipalRef
	rest := s.String
	for rest != "" {
		name, after, ok := cutQuoted(rest)
		if !ok || !strings.HasPrefix(after, "@") {
			return out
		}
		host, after, ok := cutQuoted(after[1:])
		if !ok {
			return out
		}
		out = append(out, engine.PrincipalRef{Name: name, Host: host})
		rest = strings.TrimPrefix(after, ",")
	}
	return out
}

// cutQuoted reads one backtick-quoted identifier from the start of s.
func cutQuoted(s string) (ident, rest string, ok bool) {
	if !strings.HasPrefix(s, "`") {
		return "", "", false
	}
	var b strings.Builder
	for i := 1; i < len(s); i++ {
		if s[i] != '`' {
			b.WriteByte(s[i])
			continue
		}
		if i+1 < len(s) && s[i+1] == '`' {
			b.WriteByte('`')
			i++
			continue
		}
		return b.String(), s[i+1:], true
	}
	return "", "", false
}

func (c *Conn) defaultRoles(ctx context.Context, conn *sql.Conn, ref engine.PrincipalRef) ([]engine.PrincipalRef, error) {
	query := `SELECT DEFAULT_ROLE_USER AS role_user, DEFAULT_ROLE_HOST AS role_host FROM mysql.default_roles WHERE USER = ? AND HOST = ?`
	if c.variant == VariantMariaDB {
		query = `SELECT default_role AS role_user, '' AS role_host FROM mysql.user WHERE User = ? AND Host = ? AND default_role <> ''`
	}
	rows, err := c.queryRows(ctx, conn, "default roles", query, ref.Name, ref.Host)
	if err != nil {
		return nil, err
	}
	out := make([]engine.PrincipalRef, len(rows))
	for i, r := range rows {
		out[i] = r.ref("role_user", "role_host")
	}
	return out, nil
}
