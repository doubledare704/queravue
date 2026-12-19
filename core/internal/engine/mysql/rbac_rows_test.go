package mysql

import (
	"slices"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func attrs(p engine.Principal) map[string]string {
	out := map[string]string{}
	for _, a := range p.Attributes {
		out[a.Key] = a.Value
	}
	return out
}

func TestPrincipalFromRow(t *testing.T) {
	session := ref("root", "%")
	tests := []struct {
		name     string
		variant  Variant
		row      row
		kind     engine.PrincipalKind
		builtIn  bool
		session  bool
		wantAttr map[string]string
	}{
		{"mysql user", VariantMySQL, row{"user": "root", "host": "%", "account_locked": "N", "authentication_string": "$A$005$x", "password_expired": "N", "password_lifetime": "",
			"max_questions": "0", "max_updates": "0", "max_connections": "0", "max_user_connections": "3", "plugin": "caching_sha2_password", "ssl_type": "ANY", "x_default_roles": "r@%"},
			engine.PrincipalUser, false, true, map[string]string{"account_locked": "false", "password_lifetime": "default", "max_user_connections": "3", "require_ssl": "true", "default_roles": "r@%", "plugin": "caching_sha2_password"}},
		{"mysql role by edge", VariantMySQL, row{"user": "readers", "host": "%", "account_locked": "N", "authentication_string": "x", "x_has_members": "1"}, engine.PrincipalRole, false, false, nil},
		{"mysql role by lock and empty secret", VariantMySQL, row{"user": "r", "host": "%", "account_locked": "Y", "authentication_string": ""}, engine.PrincipalRole, false, false, map[string]string{"account_locked": "true"}},
		{"mysql locked system user", VariantMySQL, row{"user": "mysql.sys", "host": "localhost", "account_locked": "Y", "authentication_string": "*THISISNOTAVALIDPASSWORD"}, engine.PrincipalUser, true, false, nil},
		{"mysql unlocked empty password is a user", VariantMySQL, row{"user": "nopw", "host": "%", "account_locked": "N", "authentication_string": ""}, engine.PrincipalUser, false, false, nil},
		{"mariadb role", VariantMariaDB, row{"user": "readers", "host": "", "is_role": "Y", "x_locked": "", "default_role": ""}, engine.PrincipalRole, false, false, map[string]string{"account_locked": "false"}},
		{"mariadb user from global_priv json", VariantMariaDB, row{"user": "u", "host": "%", "is_role": "N", "x_locked": "true", "x_lifetime": "-1", "default_role": "readers", "password_expired": "N", "max_connections": "5"},
			engine.PrincipalUser, false, false, map[string]string{"account_locked": "true", "password_lifetime": "default", "default_roles": "readers", "max_connections_per_hour": "5"}},
		{"mariadb built-in", VariantMariaDB, row{"user": "mariadb.sys", "host": "localhost", "is_role": "N"}, engine.PrincipalUser, true, false, nil},
		{"mariadb PUBLIC", VariantMariaDB, row{"user": "PUBLIC", "host": "", "is_role": "Y"}, engine.PrincipalRole, true, false, nil},
		{"tidb has no limits", VariantTiDB, row{"user": "root", "host": "%", "account_locked": "N", "authentication_string": "", "plugin": "mysql_native_password"}, engine.PrincipalUser, false, true, map[string]string{"plugin": "mysql_native_password"}},
		{"partial revokes", VariantMySQL, row{"user": "u", "host": "%", "account_locked": "N", "authentication_string": "x", "user_attributes": `{"Restrictions": [{"Database": "mysql", "Privileges": ["INSERT", "UPDATE"]}, {"Database": "pr", "Privileges": ["SELECT"]}]}`},
			engine.PrincipalUser, false, false, map[string]string{"partial_revokes": "mysql(INSERT,UPDATE); pr(SELECT)"}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			p := principalFromRow(tt.variant, tt.row, session)
			if p.Kind != tt.kind || p.BuiltIn != tt.builtIn || p.IsSessionLogin != tt.session {
				t.Fatalf("principal = %+v", p)
			}
			got := attrs(p)
			for k, v := range tt.wantAttr {
				if got[k] != v {
					t.Fatalf("attribute %s = %q, want %q (all: %v)", k, got[k], v, got)
				}
			}
		})
	}
	if _, ok := attrs(principalFromRow(VariantTiDB, row{"user": "root", "host": "%"}, session))["max_user_connections"]; ok {
		t.Fatal("tidb must not report limits it does not store")
	}
}

func TestGrantEntries(t *testing.T) {
	global, ok := globalEntry(row{"user": "u", "host": "%", "select_priv": "Y", "create_tmp_table_priv": "Y", "repl_slave_priv": "Y", "show_db_priv": "N", "grant_priv": "Y", "plugin": "x"})
	if !ok || !slices.Equal(global.privileges, []string{"CREATE TEMPORARY TABLES", "REPLICATION SLAVE", "SELECT"}) || !global.grantOption {
		t.Fatalf("global = %+v", global)
	}
	if _, ok := globalEntry(row{"user": "u", "host": "%", "select_priv": "N", "grant_priv": "N"}); ok {
		t.Fatal("usage only must be skipped")
	}
	usage, _ := globalEntry(row{"user": "u", "host": "%", "select_priv": "N", "grant_priv": "Y"})
	if !slices.Equal(usage.privileges, []string{"USAGE"}) {
		t.Fatalf("grant option alone = %+v", usage)
	}
	db, _ := databaseEntry(row{"user": "u", "host": "%", "db": `qv\_%`, "select_priv": "Y", "lock_tables_priv": "Y", "grant_priv": "N"})
	if db.object.Path[0] != `qv\_%` || !slices.Equal(db.privileges, []string{"LOCK TABLES", "SELECT"}) {
		t.Fatalf("db = %+v", db)
	}
	table, _ := setEntry(row{"user": "u", "host": "%"}, engine.GrantTable, []string{"d", "t"}, "Select,Create View,Grant")
	if !slices.Equal(table.privileges, []string{"CREATE VIEW", "SELECT"}) || !table.grantOption {
		t.Fatalf("table = %+v", table)
	}
}

func TestMergeEntriesAndInheritance(t *testing.T) {
	user, role := ref("u", "%"), ref("r", "%")
	obj := engine.GrantObject{Kind: engine.GrantTable, Path: []string{"d", "t"}}
	merged := mergeEntries([]grantEntry{
		{holder: user, object: obj, privileges: []string{"SELECT"}},
		{holder: user, object: obj, privileges: []string{"INSERT", "SELECT"}},
		{holder: user, object: obj, privileges: []string{"DELETE"}, grantOption: true},
		{holder: role, object: obj, privileges: []string{"UPDATE"}},
	})
	if len(merged) != 3 || !slices.Equal(merged[0].privileges, []string{"INSERT", "SELECT"}) {
		t.Fatalf("merged = %+v", merged)
	}
	grants := grantsFromEntries(merged, &user)
	if grants[0].InheritedFrom != nil || grants[2].InheritedFrom == nil || *grants[2].InheritedFrom != role || grants[2].Grantee != user {
		t.Fatalf("grants = %+v", grants)
	}
}

func TestTupleInAndSplitAccount(t *testing.T) {
	cond, args := tupleIn("User, Host", []engine.PrincipalRef{ref("a", "%"), ref("b", "h")})
	if cond != "(User, Host) IN ((?, ?), (?, ?))" || len(args) != 4 {
		t.Fatalf("tuple = %q %v", cond, args)
	}
	if got := splitAccount("we@ird@10.%"); got != ref("we@ird", "10.%") {
		t.Fatalf("split = %+v", got)
	}
	if got := joinAccount(ref("a", "%")); splitAccount(got) != ref("a", "%") {
		t.Fatalf("round trip = %q", got)
	}
}
