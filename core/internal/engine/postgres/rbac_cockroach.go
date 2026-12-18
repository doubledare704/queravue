package postgres

import (
	"cmp"
	"context"
	"slices"
	"strconv"
	"strings"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

type crdbGrantKey struct {
	holder    string
	kind      engine.GrantObjectKind
	path      string
	grantable bool
}

// cockroachGrants reads SHOW GRANTS; it lists direct grants only, because
// CockroachDB membership inheritance is not walked here.
func (c *Conn) cockroachGrants(ctx context.Context, conn *pgx.Conn, scope engine.GrantScope, page engine.PageQuery) (engine.GrantPage, error) {
	show, err := cockroachShowGrants(scope)
	if err != nil {
		return engine.GrantPage{}, engine.Errorf(engine.KindUnsupported, c.id, "list grants", "%s", err.Error())
	}
	rows, err := conn.Query(ctx, `SELECT * FROM [`+show+`]`)
	if err != nil {
		return engine.GrantPage{}, classify(c.id, "list grants", err, engine.Secret{})
	}
	defer rows.Close()
	privs := map[crdbGrantKey][]string{}
	paths := map[crdbGrantKey][]string{}
	for rows.Next() {
		values, err := rows.Values()
		if err != nil {
			return engine.GrantPage{}, classify(c.id, "list grants", err, engine.Secret{})
		}
		row := crdbRow{}
		for i, fd := range rows.FieldDescriptions() {
			row[fd.Name] = values[i]
		}
		kind, path, ok := row.object()
		if !ok {
			continue
		}
		grantable, _ := row["is_grantable"].(bool)
		key := crdbGrantKey{holder: row.text("grantee"), kind: kind, path: strings.Join(path, "\x00"), grantable: grantable}
		privs[key] = append(privs[key], row.text("privilege_type"))
		paths[key] = path
	}
	if err := rows.Err(); err != nil {
		return engine.GrantPage{}, classify(c.id, "list grants", err, engine.Secret{})
	}
	grants := make([]engine.Grant, 0, len(privs))
	for key, list := range privs {
		slices.Sort(list)
		grants = append(grants, grantFor(scope, key.holder, grantKindNames[key.kind], paths[key], list, key.grantable))
	}
	slices.SortFunc(grants, func(a, b engine.Grant) int {
		return strings.Compare(grantSortKey(a), grantSortKey(b))
	})
	return slicePage(grants, page), nil
}

func grantSortKey(g engine.Grant) string {
	return strconv.Itoa(int(g.Object.Kind)) + "\x00" + strings.Join(g.Object.Path, "\x00") + "\x00" + g.Grantee.Name + "\x00" + strconv.FormatBool(g.GrantOption)
}

func slicePage(grants []engine.Grant, page engine.PageQuery) engine.GrantPage {
	size, offset := pageSize(page), min(pageOffset(page), len(grants))
	end := min(offset+size, len(grants))
	out := engine.GrantPage{Grants: grants[offset:end]}
	if end < len(grants) {
		out.NextToken = strconv.Itoa(end)
	}
	return out
}

type crdbRow map[string]any

func (r crdbRow) text(key string) string {
	v, _ := r[key].(string)
	return v
}

var crdbSystemSchemas = []string{"pg_catalog", "information_schema", "crdb_internal", "pg_extension"}

// object maps one SHOW GRANTS row; the column set differs between SHOW GRANTS forms.
func (r crdbRow) object() (engine.GrantObjectKind, []string, bool) {
	schema, name := r.text("schema_name"), cmp.Or(r.text("object_name"), r.text("relation_name"), r.text("table_name"))
	if slices.Contains(crdbSystemSchemas, schema) {
		return 0, nil, false
	}
	switch r.text("object_type") {
	case "database":
		return engine.GrantDatabase, []string{r.text("database_name")}, true
	case "schema":
		return engine.GrantSchema, []string{schema}, true
	case "table":
		return engine.GrantTable, []string{schema, name}, true
	case "sequence":
		return engine.GrantSequence, []string{schema, name}, true
	case "":
		switch {
		case name != "":
			return engine.GrantTable, []string{schema, name}, true
		case schema != "":
			return engine.GrantSchema, []string{schema}, true
		}
		return engine.GrantDatabase, []string{r.text("database_name")}, true
	}
	return 0, nil, false
}

func cockroachShowGrants(scope engine.GrantScope) (string, error) {
	q := sqldialect.Postgres.QuoteIdent
	switch {
	case scope.Principal != nil:
		return "SHOW GRANTS FOR " + q(scope.Principal.Name), nil
	case scope.Object == nil:
		return "", errScope
	}
	path := scope.Object.Path
	switch {
	case scope.Object.Kind == engine.GrantDatabase && len(path) == 1:
		return "SHOW GRANTS ON DATABASE " + q(path[0]), nil
	case scope.Object.Kind == engine.GrantSchema && len(path) == 1:
		return "SHOW GRANTS ON SCHEMA " + q(path[0]), nil
	case scope.Object.Kind == engine.GrantTable && len(path) == 2:
		return "SHOW GRANTS ON TABLE " + sqldialect.Postgres.QualifyTable(path[0], path[1]), nil
	}
	return "", errScope
}
