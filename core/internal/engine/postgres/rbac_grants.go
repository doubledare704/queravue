package postgres

import (
	"context"
	"fmt"
	"strconv"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var grantKindNames = map[engine.GrantObjectKind]string{
	engine.GrantDatabase: "database", engine.GrantSchema: "schema", engine.GrantTable: "table",
	engine.GrantColumn: "column", engine.GrantRoutine: "routine", engine.GrantSequence: "sequence",
}

func grantKindByName(name string) engine.GrantObjectKind {
	for k, n := range grantKindNames {
		if n == name {
			return k
		}
	}
	return 0
}

const userSchemaFilter = `n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname !~ '^pg_toast'`

// aclRows lists every explicit ACL entry as (kind, path, grantee oid, privilege, grantable).
const aclRows = `
	SELECT 'table' AS kind, ARRAY[n.nspname::text, c.relname::text] AS path, x.grantee, x.privilege_type AS priv, x.is_grantable AS grantable
	  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace CROSS JOIN LATERAL aclexplode(c.relacl) x
	 WHERE c.relkind IN ('r', 'v', 'm', 'p', 'f') AND ` + userSchemaFilter + `
	UNION ALL
	SELECT 'sequence', ARRAY[n.nspname::text, c.relname::text], x.grantee, x.privilege_type, x.is_grantable
	  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace CROSS JOIN LATERAL aclexplode(c.relacl) x
	 WHERE c.relkind = 'S' AND ` + userSchemaFilter + `
	UNION ALL
	SELECT 'column', ARRAY[n.nspname::text, c.relname::text, a.attname::text], x.grantee, x.privilege_type, x.is_grantable
	  FROM pg_attribute a JOIN pg_class c ON c.oid = a.attrelid JOIN pg_namespace n ON n.oid = c.relnamespace
	       CROSS JOIN LATERAL aclexplode(a.attacl) x
	 WHERE NOT a.attisdropped AND ` + userSchemaFilter + `
	UNION ALL
	SELECT 'schema', ARRAY[n.nspname::text], x.grantee, x.privilege_type, x.is_grantable
	  FROM pg_namespace n CROSS JOIN LATERAL aclexplode(n.nspacl) x WHERE ` + userSchemaFilter + `
	UNION ALL
	SELECT 'database', ARRAY[d.datname::text], x.grantee, x.privilege_type, x.is_grantable
	  FROM pg_database d CROSS JOIN LATERAL aclexplode(d.datacl) x WHERE d.datname = current_database()
	UNION ALL
	SELECT 'routine', ARRAY[n.nspname::text, p.proname::text], x.grantee, x.privilege_type, x.is_grantable
	  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace CROSS JOIN LATERAL aclexplode(p.proacl) x
	 WHERE ` + userSchemaFilter

const principalGrantsSQL = `
	WITH RECURSIVE closure(oid, depth) AS (
		SELECT oid, 0 FROM pg_roles WHERE rolname = $1
		UNION
		SELECT m.roleid, c.depth + 1 FROM closure c JOIN pg_auth_members m ON m.member = c.oid
		 WHERE c.depth < 16 AND %s
	), acl AS (` + aclRows + `)
	SELECT g.rolname, a.kind, a.path, array_agg(a.priv ORDER BY a.priv), a.grantable
	  FROM acl a JOIN (SELECT DISTINCT oid FROM closure) c ON c.oid = a.grantee JOIN pg_roles g ON g.oid = a.grantee` + `
	GROUP BY g.rolname, a.kind, a.path, a.grantable
	ORDER BY a.kind, a.path, g.rolname, a.grantable LIMIT $2 OFFSET $3`

const objectGrantsSQL = `
	WITH acl AS (` + aclRows + `)
	SELECT g.rolname, a.kind, a.path, array_agg(a.priv ORDER BY a.priv), a.grantable
	  FROM acl a JOIN pg_roles g ON g.oid = a.grantee WHERE a.kind = $1 AND a.path = $2::text[]
	GROUP BY g.rolname, a.kind, a.path, a.grantable
	ORDER BY a.kind, a.path, g.rolname, a.grantable LIMIT $3 OFFSET $4`

func pageOffset(p engine.PageQuery) int {
	n, _ := strconv.Atoi(p.Token)
	return max(n, 0)
}

// ListGrants implements engine.UserManager. It lists explicit ACL entries;
// owners' implicit privileges and PUBLIC are not included.
func (c *Conn) ListGrants(ctx context.Context, scope engine.GrantScope, page engine.PageQuery) (engine.GrantPage, error) {
	conn, err := c.live("list grants")
	if err != nil {
		return engine.GrantPage{}, err
	}
	if c.variant == VariantCockroach {
		return c.cockroachGrants(ctx, conn, scope, page)
	}
	size, offset := pageSize(page), pageOffset(page)
	var rows pgx.Rows
	switch {
	case scope.Principal != nil:
		inherit := `(SELECT rolinherit FROM pg_roles WHERE oid = c.oid)`
		if c.hasMemberOptions(conn) {
			inherit = `m.inherit_option`
		}
		rows, err = conn.Query(ctx, fmt.Sprintf(principalGrantsSQL, inherit), scope.Principal.Name, size+1, offset)
	case scope.Object != nil:
		kind, ok := grantKindNames[scope.Object.Kind]
		if !ok {
			return engine.GrantPage{}, engine.Errorf(engine.KindUnsupported, c.id, "list grants", "grants on this object kind are not supported")
		}
		rows, err = conn.Query(ctx, objectGrantsSQL, kind, scope.Object.Path, size+1, offset)
	default:
		return engine.GrantPage{}, engine.Errorf(engine.KindInvalidConfig, c.id, "list grants", "scope needs a principal or an object")
	}
	if err != nil {
		return engine.GrantPage{}, classify(c.id, "list grants", err, engine.Secret{})
	}
	defer rows.Close()
	var out engine.GrantPage
	for rows.Next() {
		var holder, kind string
		var path, privs []string
		var grantable bool
		if err := rows.Scan(&holder, &kind, &path, &privs, &grantable); err != nil {
			return engine.GrantPage{}, classify(c.id, "list grants", err, engine.Secret{})
		}
		out.Grants = append(out.Grants, grantFor(scope, holder, kind, path, privs, grantable))
	}
	if err := rows.Err(); err != nil {
		return engine.GrantPage{}, classify(c.id, "list grants", err, engine.Secret{})
	}
	if len(out.Grants) > size {
		out.Grants = out.Grants[:size]
		out.NextToken = strconv.Itoa(offset + size)
	}
	return out, nil
}

func grantFor(scope engine.GrantScope, holder, kind string, path, privs []string, grantable bool) engine.Grant {
	g := engine.Grant{
		Grantee:     engine.PrincipalRef{Name: holder},
		Object:      engine.GrantObject{Kind: grantKindByName(kind), Path: path},
		Privileges:  privs,
		GrantOption: grantable,
	}
	if p := scope.Principal; p != nil && holder != p.Name {
		held := g.Grantee
		g.Grantee = *p
		g.InheritedFrom = &held
	}
	return g
}

var defaultACLKinds = map[string]engine.GrantObjectKind{
	"r": engine.GrantTable, "S": engine.GrantSequence, "f": engine.GrantRoutine, "n": engine.GrantSchema,
}

// DefaultPrivileges implements engine.UserManager. CockroachDB reports none.
func (c *Conn) DefaultPrivileges(ctx context.Context, ref engine.PrincipalRef) ([]engine.DefaultPrivilege, error) {
	conn, err := c.live("default privileges")
	if err != nil {
		return nil, err
	}
	if c.variant == VariantCockroach {
		return nil, nil
	}
	rows, err := conn.Query(ctx, `
		SELECT fr.rolname, COALESCE(n.nspname, ''), d.defaclobjtype::text, g.rolname,
		       array_agg(x.privilege_type ORDER BY x.privilege_type), x.is_grantable
		  FROM pg_default_acl d JOIN pg_roles fr ON fr.oid = d.defaclrole
		       LEFT JOIN pg_namespace n ON n.oid = d.defaclnamespace
		       CROSS JOIN LATERAL aclexplode(d.defaclacl) x JOIN pg_roles g ON g.oid = x.grantee
		 WHERE g.rolname = $1 OR fr.rolname = $1
		 GROUP BY fr.rolname, n.nspname, d.defaclobjtype, g.rolname, x.is_grantable
		 ORDER BY fr.rolname, n.nspname, d.defaclobjtype, g.rolname`, ref.Name)
	if err != nil {
		return nil, classify(c.id, "default privileges", err, engine.Secret{})
	}
	defer rows.Close()
	var out []engine.DefaultPrivilege
	for rows.Next() {
		var forRole, schema, objType, grantee string
		var privs []string
		var grantable bool
		if err := rows.Scan(&forRole, &schema, &objType, &grantee, &privs, &grantable); err != nil {
			return nil, classify(c.id, "default privileges", err, engine.Secret{})
		}
		kind, ok := defaultACLKinds[objType]
		if !ok {
			continue
		}
		out = append(out, engine.DefaultPrivilege{
			Grantee: engine.PrincipalRef{Name: grantee}, ForRole: engine.PrincipalRef{Name: forRole},
			Schema: schema, ObjectKind: kind, Privileges: privs, GrantOption: grantable,
		})
	}
	if err := rows.Err(); err != nil {
		return nil, classify(c.id, "default privileges", err, engine.Secret{})
	}
	return out, nil
}
