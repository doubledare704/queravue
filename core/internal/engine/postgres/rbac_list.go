package postgres

import (
	"context"
	"fmt"
	"strconv"
	"strings"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const roleColumns = `r.rolname, r.rolcanlogin, r.rolsuper, r.rolcreatedb, r.rolcreaterole, r.rolinherit,
	r.rolreplication, r.rolbypassrls, r.rolconnlimit, COALESCE(r.rolvaliduntil::text, ''), r.oid::int8,
	r.rolname = session_user`

var likeEscaper = strings.NewReplacer(`\`, `\\`, `%`, `\%`, `_`, `\_`)

func (c *Conn) serverMajor(conn *pgx.Conn) int {
	return postgresMajorVersion(conn.PgConn().ParameterStatus("server_version"))
}

func (c *Conn) hasMemberOptions(conn *pgx.Conn) bool {
	return c.variant == VariantPostgres && c.serverMajor(conn) >= 16
}

func (c *Conn) isBuiltIn(name string, oid int64) bool {
	if c.variant == VariantCockroach {
		return name == "admin" || name == "root" || name == "node" || name == "public"
	}
	return oid < 16384 || strings.HasPrefix(name, "pg_")
}

func (c *Conn) scanPrincipal(rows pgx.Rows) (engine.Principal, error) {
	var (
		name, validUntil                                                    string
		login, super, createDB, createRole, inherit, replication, bypassRLS bool
		connLimit                                                           int32
		oid                                                                 int64
		session                                                             bool
	)
	if err := rows.Scan(&name, &login, &super, &createDB, &createRole, &inherit, &replication, &bypassRLS, &connLimit, &validUntil, &oid, &session); err != nil {
		return engine.Principal{}, fmt.Errorf("postgres: scan role: %w", err)
	}
	kind := engine.PrincipalRole
	if login {
		kind = engine.PrincipalUser
	}
	flag := func(key string, v bool) engine.Attribute {
		return engine.Attribute{Key: key, Value: strconv.FormatBool(v)}
	}
	return engine.Principal{
		Ref:            engine.PrincipalRef{Name: name},
		Kind:           kind,
		BuiltIn:        c.isBuiltIn(name, oid),
		IsSessionLogin: session,
		Attributes: []engine.Attribute{
			flag("login", login), flag("superuser", super), flag("createdb", createDB), flag("createrole", createRole),
			flag("inherit", inherit), flag("replication", replication), flag("bypass_rls", bypassRLS),
			{Key: "connection_limit", Value: strconv.Itoa(int(connLimit))}, {Key: "valid_until", Value: validUntil},
		},
	}, nil
}

func pageSize(p engine.PageQuery) int {
	if p.Size <= 0 {
		return engine.DefaultPageSize
	}
	return min(p.Size, engine.MaxPageSize)
}

// ListPrincipals implements engine.UserManager, paging by role name.
func (c *Conn) ListPrincipals(ctx context.Context, q engine.ListPrincipalsQuery) (engine.PrincipalPage, error) {
	conn, err := c.live("list principals")
	if err != nil {
		return engine.PrincipalPage{}, err
	}
	size := pageSize(q.Page)
	rows, err := conn.Query(ctx, `SELECT `+roleColumns+` FROM pg_roles r
		WHERE ($1 = '' OR r.rolname ILIKE '%' || $1 || '%') AND ($2 = '' OR r.rolname > $2)
		ORDER BY r.rolname LIMIT $3`, likeEscaper.Replace(q.Search), q.Page.Token, size+1)
	if err != nil {
		return engine.PrincipalPage{}, classify(c.id, "list principals", err, engine.Secret{})
	}
	defer rows.Close()
	var page engine.PrincipalPage
	for rows.Next() {
		p, err := c.scanPrincipal(rows)
		if err != nil {
			return engine.PrincipalPage{}, classify(c.id, "list principals", err, engine.Secret{})
		}
		page.Principals = append(page.Principals, p)
	}
	if err := rows.Err(); err != nil {
		return engine.PrincipalPage{}, classify(c.id, "list principals", err, engine.Secret{})
	}
	if len(page.Principals) > size {
		page.Principals = page.Principals[:size]
		page.NextToken = page.Principals[size-1].Ref.Name
	}
	return page, nil
}

// DescribePrincipal implements engine.UserManager.
func (c *Conn) DescribePrincipal(ctx context.Context, ref engine.PrincipalRef) (engine.PrincipalDetails, error) {
	conn, err := c.live("describe principal")
	if err != nil {
		return engine.PrincipalDetails{}, err
	}
	rows, err := conn.Query(ctx, `SELECT `+roleColumns+` FROM pg_roles r WHERE r.rolname = $1`, ref.Name)
	if err != nil {
		return engine.PrincipalDetails{}, classify(c.id, "describe principal", err, engine.Secret{})
	}
	defer rows.Close()
	if !rows.Next() {
		if err := rows.Err(); err != nil {
			return engine.PrincipalDetails{}, classify(c.id, "describe principal", err, engine.Secret{})
		}
		return engine.PrincipalDetails{}, engine.Errorf(engine.KindNotFound, c.id, "describe principal", "role %q does not exist", ref.Name)
	}
	principal, err := c.scanPrincipal(rows)
	rows.Close()
	if err != nil {
		return engine.PrincipalDetails{}, classify(c.id, "describe principal", err, engine.Secret{})
	}
	memberships, err := c.memberships(ctx, conn, ref.Name)
	if err != nil {
		return engine.PrincipalDetails{}, err
	}
	return engine.PrincipalDetails{Principal: principal, Memberships: memberships}, nil
}

func (c *Conn) memberships(ctx context.Context, conn *pgx.Conn, member string) ([]engine.Membership, error) {
	withOptions := c.hasMemberOptions(conn)
	query := `SELECT g.rolname, bool_or(m.admin_option), false, false
		FROM pg_auth_members m JOIN pg_roles g ON g.oid = m.roleid JOIN pg_roles u ON u.oid = m.member
		WHERE u.rolname = $1 GROUP BY g.rolname ORDER BY g.rolname`
	if withOptions {
		query = `SELECT g.rolname, bool_or(m.admin_option), bool_or(m.inherit_option), bool_or(m.set_option)
			FROM pg_auth_members m JOIN pg_roles g ON g.oid = m.roleid JOIN pg_roles u ON u.oid = m.member
			WHERE u.rolname = $1 GROUP BY g.rolname ORDER BY g.rolname`
	}
	rows, err := conn.Query(ctx, query, member)
	if err != nil {
		return nil, classify(c.id, "list memberships", err, engine.Secret{})
	}
	defer rows.Close()
	var out []engine.Membership
	for rows.Next() {
		var role string
		var admin, inherit, set bool
		if err := rows.Scan(&role, &admin, &inherit, &set); err != nil {
			return nil, classify(c.id, "list memberships", err, engine.Secret{})
		}
		m := engine.Membership{Role: engine.PrincipalRef{Name: role}, Admin: admin}
		if withOptions {
			m.Inherit, m.Set = &inherit, &set
		}
		out = append(out, m)
	}
	if err := rows.Err(); err != nil {
		return nil, classify(c.id, "list memberships", err, engine.Secret{})
	}
	return out, nil
}
