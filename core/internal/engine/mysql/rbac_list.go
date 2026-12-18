package mysql

import (
	"cmp"
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var likeEscaper = strings.NewReplacer("|", "||", "%", "|%", "_", "|_")

func (c *Conn) principalSelect() string {
	if c.variant == VariantMariaDB {
		return `SELECT u.*, JSON_VALUE(g.Priv, '$.account_locked') AS x_locked, JSON_VALUE(g.Priv, '$.password_lifetime') AS x_lifetime
			FROM mysql.user u LEFT JOIN mysql.global_priv g ON g.User = u.User AND g.Host = u.Host`
	}
	return `SELECT u.*,
			EXISTS(SELECT 1 FROM mysql.role_edges e WHERE e.FROM_USER = u.User AND e.FROM_HOST = u.Host) AS x_has_members,
			(SELECT GROUP_CONCAT(CONCAT(d.DEFAULT_ROLE_USER, '@', d.DEFAULT_ROLE_HOST) ORDER BY d.DEFAULT_ROLE_USER, d.DEFAULT_ROLE_HOST)
			   FROM mysql.default_roles d WHERE d.USER = u.User AND d.HOST = u.Host) AS x_default_roles
			FROM mysql.user u`
}

// isRole applies the role heuristic documented in docs/engines/mysql-rbac.md.
func isRole(v Variant, r row) bool {
	if v == VariantMariaDB {
		return truthy(r["is_role"])
	}
	locked := truthy(r["account_locked"])
	return truthy(r["x_has_members"]) || (locked && r["authentication_string"] == "")
}

func firstPresent(r row, keys ...string) (string, bool) {
	for _, k := range keys {
		if v, ok := r[k]; ok {
			return v, true
		}
	}
	return "", false
}

func lifetimeValue(v string) string {
	if n, err := strconv.Atoi(v); err != nil || n < 0 {
		return "default"
	}
	return v
}

func restrictionsText(userAttributes string) string {
	var doc struct {
		Restrictions []struct {
			Database   string
			Privileges []string
		}
	}
	if userAttributes == "" || json.Unmarshal([]byte(userAttributes), &doc) != nil {
		return ""
	}
	parts := make([]string, len(doc.Restrictions))
	for i, r := range doc.Restrictions {
		parts[i] = r.Database + "(" + strings.Join(r.Privileges, ",") + ")"
	}
	return strings.Join(parts, "; ")
}

func principalFromRow(v Variant, r row, session engine.PrincipalRef) engine.Principal {
	ref := r.ref("user", "host")
	kind := engine.PrincipalUser
	if isRole(v, r) {
		kind = engine.PrincipalRole
	}
	var attrs []engine.Attribute
	add := func(key, value string, ok bool) {
		if ok {
			attrs = append(attrs, engine.Attribute{Key: key, Value: value})
		}
	}
	locked, ok := firstPresent(r, "account_locked", "x_locked")
	add("account_locked", strconv.FormatBool(truthy(locked)), ok)
	expired, ok := firstPresent(r, "password_expired")
	add("password_expired", strconv.FormatBool(truthy(expired)), ok)
	lifetime, ok := firstPresent(r, "password_lifetime", "x_lifetime")
	add("password_lifetime", lifetimeValue(lifetime), ok)
	for _, l := range resourceLimits {
		value, ok := r[l.column]
		add(l.key, cmp.Or(value, "0"), ok)
	}
	plugin, ok := r["plugin"]
	add("plugin", plugin, ok)
	ssl, ok := r["ssl_type"]
	add("require_ssl", strconv.FormatBool(ssl != ""), ok)
	add("default_roles", cmp.Or(r["x_default_roles"], r["default_role"]), true)
	if text := restrictionsText(r["user_attributes"]); text != "" {
		add("partial_revokes", text, true)
	}
	return engine.Principal{Ref: ref, Kind: kind, BuiltIn: isBuiltIn(v, ref.Name), IsSessionLogin: ref == session, Attributes: attrs}
}

// ListPrincipals implements engine.UserManager, paging by user and host.
func (c *Conn) ListPrincipals(ctx context.Context, q engine.ListPrincipalsQuery) (engine.PrincipalPage, error) {
	conn, err := c.live("list principals")
	if err != nil {
		return engine.PrincipalPage{}, err
	}
	session, err := c.sessionAccount(ctx, conn)
	if err != nil {
		return engine.PrincipalPage{}, err
	}
	size := pageSize(q.Page)
	where, args := []string{"1 = 1"}, []any{}
	if q.Search != "" {
		where = append(where, "LOWER(u.User) LIKE ? ESCAPE '|'")
		args = append(args, "%"+strings.ToLower(likeEscaper.Replace(q.Search))+"%")
	}
	if q.Page.Token != "" {
		after := splitAccount(q.Page.Token)
		where = append(where, "(u.User, u.Host) > (?, ?)")
		args = append(args, after.Name, after.Host)
	}
	query := fmt.Sprintf("%s WHERE %s ORDER BY u.User, u.Host LIMIT %d", c.principalSelect(), strings.Join(where, " AND "), size+1)
	rows, err := c.queryRows(ctx, conn, "list principals", query, args...)
	if err != nil {
		return engine.PrincipalPage{}, err
	}
	var page engine.PrincipalPage
	for _, r := range rows {
		page.Principals = append(page.Principals, principalFromRow(c.variant, r, session))
	}
	if len(page.Principals) > size {
		page.Principals = page.Principals[:size]
		page.NextToken = joinAccount(page.Principals[size-1].Ref)
	}
	return page, nil
}

func (c *Conn) principalRow(ctx context.Context, conn *sql.Conn, ref engine.PrincipalRef) (row, bool, error) {
	rows, err := c.queryRows(ctx, conn, "describe principal", c.principalSelect()+" WHERE u.User = ? AND u.Host = ?", ref.Name, ref.Host)
	if err != nil || len(rows) == 0 {
		return nil, false, err
	}
	return rows[0], true, nil
}

// DescribePrincipal implements engine.UserManager.
func (c *Conn) DescribePrincipal(ctx context.Context, ref engine.PrincipalRef) (engine.PrincipalDetails, error) {
	conn, err := c.live("describe principal")
	if err != nil {
		return engine.PrincipalDetails{}, err
	}
	session, err := c.sessionAccount(ctx, conn)
	if err != nil {
		return engine.PrincipalDetails{}, err
	}
	r, found, err := c.principalRow(ctx, conn, ref)
	if err != nil {
		return engine.PrincipalDetails{}, err
	}
	if !found {
		return engine.PrincipalDetails{}, engine.Errorf(engine.KindNotFound, c.id, "describe principal", "account %s does not exist", joinAccount(ref))
	}
	edges, err := c.edgesOf(ctx, conn, []engine.PrincipalRef{ref})
	if err != nil {
		return engine.PrincipalDetails{}, err
	}
	details := engine.PrincipalDetails{Principal: principalFromRow(c.variant, r, session)}
	for _, e := range edges {
		details.Memberships = append(details.Memberships, engine.Membership{Role: e.role, Admin: e.admin})
	}
	return details, nil
}
