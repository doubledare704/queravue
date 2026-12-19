package mysql

import (
	"cmp"
	"context"
	"database/sql"
	"fmt"
	"slices"
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// grantEntry is one privilege set a holder has on one object.
type grantEntry struct {
	holder      engine.PrincipalRef
	object      engine.GrantObject
	privileges  []string
	grantOption bool
}

type grantFilter struct {
	holders []engine.PrincipalRef
	object  *engine.GrantObject
}

func privilegeFromColumn(column string) (string, bool) {
	name, ok := strings.CutSuffix(column, "_priv")
	if !ok || name == "grant" {
		return "", false
	}
	if mapped, ok := privilegeColumnNames[name]; ok {
		return mapped, true
	}
	return strings.ToUpper(strings.ReplaceAll(name, "_", " ")), true
}

func privilegesFromColumns(r row) []string {
	var out []string
	for column, value := range r {
		if name, ok := privilegeFromColumn(column); ok && truthy(value) {
			out = append(out, name)
		}
	}
	slices.Sort(out)
	return out
}

func privilegesFromSet(set string) (privileges []string, grantOption bool) {
	for _, p := range strings.Split(set, ",") {
		switch p = strings.ToUpper(strings.TrimSpace(p)); p {
		case "":
		case "GRANT":
			grantOption = true
		default:
			privileges = append(privileges, p)
		}
	}
	slices.Sort(privileges)
	return privileges, grantOption
}

func globalEntry(r row) (grantEntry, bool) {
	privs, option := privilegesFromColumns(r), truthy(r["grant_priv"])
	if len(privs) == 0 && option {
		privs = []string{"USAGE"}
	}
	return grantEntry{holder: r.ref("user", "host"), object: engine.GrantObject{Kind: engine.GrantGlobal}, privileges: privs, grantOption: option}, len(privs) > 0
}

func databaseEntry(r row) (grantEntry, bool) {
	privs := privilegesFromColumns(r)
	return grantEntry{holder: r.ref("user", "host"), object: engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{r["db"]}}, privileges: privs, grantOption: truthy(r["grant_priv"])}, len(privs) > 0 || truthy(r["grant_priv"])
}

func setEntry(r row, kind engine.GrantObjectKind, path []string, set string) (grantEntry, bool) {
	privs, option := privilegesFromSet(set)
	return grantEntry{holder: r.ref("user", "host"), object: engine.GrantObject{Kind: kind, Path: path}, privileges: privs, grantOption: option}, len(privs) > 0 || option
}

// grantLevel reads one grant table; match says which filter columns apply.
type grantLevel struct {
	kind   engine.GrantObjectKind
	query  string
	match  []string
	entry  func(row) (grantEntry, bool)
	absent func(Variant) bool
}

var grantLevels = []grantLevel{
	{kind: engine.GrantGlobal, query: "SELECT * FROM mysql.user", entry: globalEntry},
	{kind: engine.GrantDatabase, query: "SELECT * FROM mysql.db", match: []string{"Db"}, entry: databaseEntry},
	{kind: engine.GrantTable, query: "SELECT User, Host, Db, Table_name, Table_priv FROM mysql.tables_priv", match: []string{"Db", "Table_name"},
		entry: func(r row) (grantEntry, bool) {
			return setEntry(r, engine.GrantTable, []string{r["db"], r["table_name"]}, r["table_priv"])
		}},
	{kind: engine.GrantColumn, query: "SELECT User, Host, Db, Table_name, Column_name, Column_priv FROM mysql.columns_priv", match: []string{"Db", "Table_name", "Column_name"},
		entry: func(r row) (grantEntry, bool) {
			return setEntry(r, engine.GrantColumn, []string{r["db"], r["table_name"], r["column_name"]}, r["column_priv"])
		}},
	{kind: engine.GrantRoutine, query: "SELECT User, Host, Db, Routine_name, Proc_priv FROM mysql.procs_priv", match: []string{"Db", "Routine_name"},
		absent: func(v Variant) bool { return v == VariantTiDB },
		entry: func(r row) (grantEntry, bool) {
			return setEntry(r, engine.GrantRoutine, []string{r["db"], r["routine_name"]}, r["proc_priv"])
		}},
}

func (l grantLevel) where(f grantFilter) (string, []any) {
	var conds []string
	var args []any
	if len(f.holders) > 0 {
		cond, a := tupleIn("User, Host", f.holders)
		conds, args = append(conds, cond), append(args, a...)
	}
	if f.object != nil {
		for i, col := range l.match {
			conds, args = append(conds, col+" = ?"), append(args, f.object.Path[i])
		}
	}
	if len(conds) == 0 {
		return "", nil
	}
	return " WHERE " + strings.Join(conds, " AND "), args
}

func (c *Conn) dynamicGrantEntries(ctx context.Context, conn *sql.Conn, f grantFilter) ([]grantEntry, error) {
	if c.variant == VariantMariaDB || (f.object != nil && f.object.Kind != engine.GrantGlobal) {
		return nil, nil
	}
	query, args := "SELECT USER AS user, HOST AS host, PRIV AS priv, WITH_GRANT_OPTION AS option_flag FROM mysql.global_grants", []any(nil)
	if len(f.holders) > 0 {
		cond, a := tupleIn("USER, HOST", f.holders)
		query, args = query+" WHERE "+cond, a
	}
	rows, err := c.queryRows(ctx, conn, "list grants", fmt.Sprintf("%s LIMIT %d", query, maxSystemRows), args...)
	if err != nil {
		return nil, err
	}
	var out []grantEntry
	for _, r := range rows {
		out = append(out, grantEntry{holder: r.ref("user", "host"), object: engine.GrantObject{Kind: engine.GrantGlobal}, privileges: []string{r["priv"]}, grantOption: truthy(r["option_flag"])})
	}
	return out, nil
}

// readGrants reads the grant tables, one query per level, never per holder.
func (c *Conn) readGrants(ctx context.Context, conn *sql.Conn, f grantFilter) ([]grantEntry, error) {
	var entries []grantEntry
	for _, level := range grantLevels {
		if (f.object != nil && f.object.Kind != level.kind) || (level.absent != nil && level.absent(c.variant)) {
			continue
		}
		where, args := level.where(f)
		rows, err := c.queryRows(ctx, conn, "list grants", fmt.Sprintf("%s%s LIMIT %d", level.query, where, maxSystemRows), args...)
		if err != nil {
			return nil, err
		}
		for _, r := range rows {
			if e, ok := level.entry(r); ok {
				entries = append(entries, e)
			}
		}
	}
	dynamic, err := c.dynamicGrantEntries(ctx, conn, f)
	if err != nil {
		return nil, err
	}
	return mergeEntries(append(entries, dynamic...)), nil
}

// mergeEntries joins entries of one holder, object and grant option.
func mergeEntries(entries []grantEntry) []grantEntry {
	index := map[string]int{}
	var out []grantEntry
	for _, e := range entries {
		key := strings.Join([]string{e.holder.Name, e.holder.Host, strconv.Itoa(int(e.object.Kind)), strings.Join(e.object.Path, "\x00"), strconv.FormatBool(e.grantOption)}, "\x01")
		if i, ok := index[key]; ok {
			out[i].privileges = append(out[i].privileges, e.privileges...)
			continue
		}
		index[key] = len(out)
		out = append(out, e)
	}
	for i := range out {
		slices.Sort(out[i].privileges)
		out[i].privileges = slices.Compact(out[i].privileges)
	}
	return out
}

func sortEntries(entries []grantEntry) {
	slices.SortFunc(entries, func(a, b grantEntry) int {
		return cmp.Or(
			cmp.Compare(a.object.Kind, b.object.Kind),
			slices.Compare(a.object.Path, b.object.Path),
			strings.Compare(a.holder.Name, b.holder.Name),
			strings.Compare(a.holder.Host, b.holder.Host),
			boolCompare(a.grantOption, b.grantOption),
		)
	})
}

func boolCompare(a, b bool) int {
	switch {
	case a == b:
		return 0
	case b:
		return -1
	}
	return 1
}

func grantsFromEntries(entries []grantEntry, principal *engine.PrincipalRef) []engine.Grant {
	out := make([]engine.Grant, len(entries))
	for i, e := range entries {
		g := engine.Grant{Grantee: e.holder, Object: e.object, Privileges: e.privileges, GrantOption: e.grantOption}
		if principal != nil && e.holder != *principal {
			held := e.holder
			g.Grantee, g.InheritedFrom = *principal, &held
		}
		out[i] = g
	}
	return out
}

func pageOffset(p engine.PageQuery) int {
	n, _ := strconv.Atoi(p.Token)
	return max(n, 0)
}

// ListGrants implements engine.UserManager. It reads the grant tables, not SHOW GRANTS.
func (c *Conn) ListGrants(ctx context.Context, scope engine.GrantScope, page engine.PageQuery) (engine.GrantPage, error) {
	conn, err := c.live("list grants")
	if err != nil {
		return engine.GrantPage{}, err
	}
	var filter grantFilter
	switch {
	case scope.Principal != nil:
		roles, err := c.roleClosure(ctx, conn, *scope.Principal)
		if err != nil {
			return engine.GrantPage{}, err
		}
		filter.holders = append([]engine.PrincipalRef{*scope.Principal}, roles...)
	case scope.Object != nil:
		if want, ok := pathLengths[scope.Object.Kind]; !ok || len(scope.Object.Path) != want {
			return engine.GrantPage{}, engine.Errorf(engine.KindUnsupported, c.id, "list grants", "grants on this object are not supported")
		}
		filter.object = scope.Object
	default:
		return engine.GrantPage{}, engine.Errorf(engine.KindInvalidConfig, c.id, "list grants", "scope needs a principal or an object")
	}
	entries, err := c.readGrants(ctx, conn, filter)
	if err != nil {
		return engine.GrantPage{}, err
	}
	sortEntries(entries)
	size, offset := pageSize(page), min(pageOffset(page), len(entries))
	end := min(offset+size, len(entries))
	out := engine.GrantPage{Grants: grantsFromEntries(entries[offset:end], scope.Principal)}
	if end < len(entries) {
		out.NextToken = strconv.Itoa(end)
	}
	return out, nil
}

// DefaultPrivileges implements engine.UserManager; MySQL and MariaDB have none.
func (c *Conn) DefaultPrivileges(_ context.Context, _ engine.PrincipalRef) ([]engine.DefaultPrivilege, error) {
	if _, err := c.live("default privileges"); err != nil {
		return nil, err
	}
	return []engine.DefaultPrivilege{}, nil
}
