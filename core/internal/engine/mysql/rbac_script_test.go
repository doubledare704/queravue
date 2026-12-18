package mysql

import (
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func ref(name, host string) engine.PrincipalRef { return engine.PrincipalRef{Name: name, Host: host} }

func attr(k, v string) engine.Attribute { return engine.Attribute{Key: k, Value: v} }

func TestBuildStepsScript(t *testing.T) {
	mysqlEnv := scriptEnv{variant: VariantMySQL}
	mariaEnv := scriptEnv{variant: VariantMariaDB}
	tableObj := engine.GrantObject{Kind: engine.GrantTable, Path: []string{"app", "orders"}}
	tests := []struct {
		name   string
		env    scriptEnv
		change engine.PrincipalChange
		want   string
		shown  string
	}{
		{"create user with options", mysqlEnv, engine.PrincipalChange{Create: &engine.CreatePrincipal{
			Ref: ref("al'ice", "10.%"), Kind: engine.PrincipalUser, Password: engine.NewSecret("s3cret"),
			Attributes: []engine.Attribute{attr("account_locked", "true"), attr("max_user_connections", "5"), attr("require_ssl", "true"), attr("password_lifetime", "90")}}},
			`CREATE USER 'al''ice'@'10.%' IDENTIFIED BY 's3cret' REQUIRE SSL WITH MAX_USER_CONNECTIONS 5 PASSWORD EXPIRE INTERVAL 90 DAY ACCOUNT LOCK`,
			`CREATE USER 'al''ice'@'10.%' IDENTIFIED BY '********' REQUIRE SSL WITH MAX_USER_CONNECTIONS 5 PASSWORD EXPIRE INTERVAL 90 DAY ACCOUNT LOCK`},
		{"create user without password", mysqlEnv, engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("bob", "%"), Kind: engine.PrincipalUser}},
			`CREATE USER 'bob'@'%'`, ""},
		{"backslash escaped by default", mysqlEnv, engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: ref(`a\b`, "%"), Password: engine.NewSecret(`p\w'x`)}},
			`ALTER USER 'a\\b'@'%' IDENTIFIED BY 'p\\w''x'`, `ALTER USER 'a\\b'@'%' IDENTIFIED BY '********'`},
		{"backslash kept with NO_BACKSLASH_ESCAPES", scriptEnv{variant: VariantMySQL, noBackslash: true}, engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: ref(`a\b`, "%"), Password: engine.NewSecret(`p\w'x`)}},
			`ALTER USER 'a\b'@'%' IDENTIFIED BY 'p\w''x'`, `ALTER USER 'a\b'@'%' IDENTIFIED BY '********'`},
		{"mysql role defaults host", mysqlEnv, engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("readers", ""), Kind: engine.PrincipalRole}}, "CREATE ROLE 'readers'@'%'", ""},
		{"mariadb role is bare", mariaEnv, engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("readers", ""), Kind: engine.PrincipalRole}}, "CREATE ROLE 'readers'", ""},
		{"mariadb user", mariaEnv, engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("u", "%"), Kind: engine.PrincipalUser, Password: engine.NewSecret("x")}},
			"CREATE USER 'u'@'%' IDENTIFIED BY 'x'", "CREATE USER 'u'@'%' IDENTIFIED BY '********'"},
		{"alter attributes", mysqlEnv, engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%"), Attributes: []engine.Attribute{
			attr("account_locked", "false"), attr("max_queries_per_hour", "10"), attr("max_updates_per_hour", "20"), attr("max_connections_per_hour", "30"), attr("require_ssl", "false"), attr("password_expired", "true")}}},
			"ALTER USER 'u'@'%' REQUIRE NONE WITH MAX_QUERIES_PER_HOUR 10 MAX_UPDATES_PER_HOUR 20 MAX_CONNECTIONS_PER_HOUR 30 PASSWORD EXPIRE ACCOUNT UNLOCK", ""},
		{"password lifetime never", mysqlEnv, engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%"), Attributes: []engine.Attribute{attr("password_lifetime", "never")}}},
			"ALTER USER 'u'@'%' PASSWORD EXPIRE NEVER", ""},
		{"drop user", mysqlEnv, engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "u", Host: "h"}}, "DROP USER 'u'@'h'", ""},
		{"drop role", scriptEnv{variant: VariantMySQL, dropsRole: true}, engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "r", Host: "%"}}, "DROP ROLE 'r'@'%'", ""},
		{"drop mariadb role", scriptEnv{variant: VariantMariaDB, dropsRole: true}, engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "r"}}, "DROP ROLE 'r'", ""},
		{"table grant", mysqlEnv, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: tableObj, Privileges: []string{"select", "insert"}, GrantOption: true}},
			"GRANT SELECT, INSERT ON `app`.`orders` TO 'u'@'%' WITH GRANT OPTION", ""},
		{"database revoke all", mysqlEnv, engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: ref("u", "%"), Object: engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"we`ird"}}, Privileges: []string{"ALL"}}},
			"REVOKE ALL PRIVILEGES ON `we``ird`.* FROM 'u'@'%'", ""},
		{"global grant", mysqlEnv, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: engine.GrantObject{Kind: engine.GrantGlobal}, Privileges: []string{"process", "BACKUP_ADMIN"}}},
			"GRANT PROCESS, BACKUP_ADMIN ON *.* TO 'u'@'%'", ""},
		{"mariadb global privilege", mariaEnv, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("r", ""), Object: engine.GrantObject{Kind: engine.GrantGlobal}, Privileges: []string{"binlog  monitor"}}},
			"GRANT BINLOG MONITOR ON *.* TO 'r'", ""},
		{"column grant", mysqlEnv, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: engine.GrantObject{Kind: engine.GrantColumn, Path: []string{"app", "orders", "total"}}, Privileges: []string{"SELECT", "UPDATE"}}},
			"GRANT SELECT (`total`), UPDATE (`total`) ON `app`.`orders` TO 'u'@'%'", ""},
		{"routine grant", scriptEnv{variant: VariantMySQL, routineType: "PROCEDURE"}, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: engine.GrantObject{Kind: engine.GrantRoutine, Path: []string{"app", "p"}}, Privileges: []string{"EXECUTE"}}},
			"GRANT EXECUTE ON PROCEDURE `app`.`p` TO 'u'@'%'", ""},
		{"revoke grant option", mysqlEnv, engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: ref("u", "%"), Object: tableObj, Privileges: []string{"SELECT", "GRANT OPTION"}}},
			"REVOKE SELECT, GRANT OPTION ON `app`.`orders` FROM 'u'@'%'", ""},
		{"role grant with admin", mysqlEnv, engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("u", "%"), Role: ref("r", ""), Granted: true, Admin: true}},
			"GRANT 'r'@'%' TO 'u'@'%' WITH ADMIN OPTION", ""},
		{"mariadb role grant", mariaEnv, engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("u", "%"), Role: ref("r", ""), Granted: true}},
			"GRANT 'r' TO 'u'@'%'", ""},
		{"role revoke", mysqlEnv, engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("u", "%"), Role: ref("r", "%")}},
			"REVOKE 'r'@'%' FROM 'u'@'%'", ""},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			steps, err := buildSteps(tt.change, tt.env)
			if err != nil {
				t.Fatal(err)
			}
			if len(steps) != 1 || steps[0].sql != tt.want {
				t.Fatalf("sql = %+v, want %q", steps, tt.want)
			}
			wantShown := tt.shown
			if wantShown == "" {
				wantShown = tt.want
			}
			if steps[0].shown != wantShown {
				t.Fatalf("shown = %q, want %q", steps[0].shown, wantShown)
			}
		})
	}
}

func TestBuildStepsRefusals(t *testing.T) {
	yes := true
	mysqlEnv := scriptEnv{variant: VariantMySQL}
	table := engine.GrantObject{Kind: engine.GrantTable, Path: []string{"app", "orders"}}
	tests := []struct {
		name   string
		change engine.PrincipalChange
	}{
		{"no operation", engine.PrincipalChange{}},
		{"two operations", engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "u", Host: "%"}, Alter: &engine.AlterPrincipal{}}},
		{"user without host", engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("u", ""), Kind: engine.PrincipalUser}}},
		{"empty name", engine.PrincipalChange{Drop: &engine.PrincipalRef{Host: "%"}}},
		{"NUL in name", engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "a\x00b", Host: "%"}}},
		{"NUL in password", engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: ref("u", "%"), Password: engine.NewSecret("a\x00b")}}},
		{"empty password", engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: ref("u", "%")}}},
		{"role with password", engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("r", "%"), Kind: engine.PrincipalRole, Password: engine.NewSecret("x")}}},
		{"unknown privilege", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: table, Privileges: []string{"SELECT, DROP USER"}}}},
		{"privilege of wrong level", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: table, Privileges: []string{"SUPER"}}}},
		{"grant option as privilege", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: table, Privileges: []string{"GRANT OPTION"}}}},
		{"no privileges", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: table}}},
		{"ALL on column", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: engine.GrantObject{Kind: engine.GrantColumn, Path: []string{"a", "b", "c"}}, Privileges: []string{"ALL"}}}},
		{"short path", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: engine.GrantObject{Kind: engine.GrantTable, Path: []string{"a"}}, Privileges: []string{"SELECT"}}}},
		{"schema kind", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: engine.GrantObject{Kind: engine.GrantSchema, Path: []string{"a"}}, Privileges: []string{"SELECT"}}}},
		{"routine of unknown type", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("u", "%"), Object: engine.GrantObject{Kind: engine.GrantRoutine, Path: []string{"a", "p"}}, Privileges: []string{"EXECUTE"}}}},
		{"inherit option", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("u", "%"), Role: ref("r", "%"), Granted: true, Inherit: &yes}}},
		{"set option", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("u", "%"), Role: ref("r", "%"), Granted: true, Set: &yes}}},
		{"unknown attribute", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%"), Attributes: []engine.Attribute{attr("superuser", "true")}}}},
		{"read-only attribute", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%"), Attributes: []engine.Attribute{attr("plugin", "x")}}}},
		{"bad number", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%"), Attributes: []engine.Attribute{attr("max_user_connections", "-1")}}}},
		{"bad flag", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%"), Attributes: []engine.Attribute{attr("account_locked", "maybe")}}}},
		{"clear expired", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%"), Attributes: []engine.Attribute{attr("password_expired", "false")}}}},
		{"expire twice", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%"), Attributes: []engine.Attribute{attr("password_expired", "true"), attr("password_lifetime", "3")}}}},
		{"duplicate attribute", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%"), Attributes: []engine.Attribute{attr("account_locked", "true"), attr("account_locked", "false")}}}},
		{"empty alter", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("u", "%")}}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if steps, err := buildSteps(tt.change, mysqlEnv); err == nil {
				t.Fatalf("want error, got %+v", steps)
			}
		})
	}
}

func TestRedactPassword(t *testing.T) {
	for _, pw := range []string{"plain-canary", "it's-canary", `back\slash-canary`, `dq"-canary`, "per%cent-canary", "ünï-canary", "new\nline-canary", `\'-canary`} {
		for _, noBackslash := range []bool{false, true} {
			literal := quoteLiteral(pw, noBackslash)
			serverMsg := "You have an error in your SQL syntax near " + literal + " at line 1; raw " + pw
			got := redactPassword(serverMsg, engine.NewSecret(pw))
			if strings.Contains(got, "canary") {
				t.Fatalf("password %q leaks (noBackslash=%v): %s", pw, noBackslash, got)
			}
		}
	}
	steps, err := buildSteps(engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("u", "%"), Kind: engine.PrincipalUser, Password: engine.NewSecret("canary-9")}}, scriptEnv{variant: VariantMySQL})
	if err != nil || strings.Contains(scriptText(steps), "canary-9") || !strings.Contains(scriptText(steps), passwordMask) {
		t.Fatalf("script text: %q %v", scriptText(steps), err)
	}
}

func TestRedactedErrorDropsCause(t *testing.T) {
	pw := engine.NewSecret("canary-pw")
	cause := errors.New("near 'canary-pw'")
	in := &engine.Error{Kind: engine.KindUnknown, Engine: "mysql", Op: "execute", Msg: "near 'canary-pw'", Code: 1064, Err: cause}
	err := redactedError("mysql", &stepError{step: 1, total: 1, err: in}, pw)
	var out *engine.Error
	if !errors.As(err, &out) || out.Err != nil || out.Code != 1064 || strings.Contains(err.Error(), "canary-pw") {
		t.Fatalf("redacted error = %#v", err)
	}
}

func TestRunStepsNamesFailingStep(t *testing.T) {
	steps := []scriptStep{plainStep("a"), plainStep("b"), plainStep("c")}
	var ran []string
	err := runSteps(context.Background(), steps, func(_ context.Context, sql string) error {
		ran = append(ran, sql)
		if sql == "b" {
			return &engine.Error{Kind: engine.KindAuth, Engine: "mysql", Msg: "denied"}
		}
		return nil
	})
	if strings.Join(ran, "") != "ab" {
		t.Fatalf("ran %v, want to stop after the failing step", ran)
	}
	redacted := redactedError("mysql", err, engine.Secret{})
	if !strings.Contains(redacted.Error(), "step 2 of 3 failed after 1 ran") || engine.KindOf(redacted) != engine.KindAuth {
		t.Fatalf("error = %v", redacted)
	}
}
