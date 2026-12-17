package postgres

import (
	"fmt"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func ref(name string) engine.PrincipalRef { return engine.PrincipalRef{Name: name} }

func ptr[T any](v T) *T { return &v }

func TestStringLiteral(t *testing.T) {
	if got, want := stringLiteral(`a'b\c`), `E'a''b\\c'`; got != want {
		t.Fatalf("got %s want %s", got, want)
	}
}

func TestBuildSteps(t *testing.T) {
	table := engine.GrantObject{Kind: engine.GrantTable, Path: []string{"public", `or"ders`}}
	tests := []struct {
		name          string
		change        engine.PrincipalChange
		memberOptions bool
		want          string
		wantErr       string
	}{
		{name: "create user", change: engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("alice"), Kind: engine.PrincipalUser,
			Attributes: []engine.Attribute{{Key: "connection_limit", Value: "5"}, {Key: "createdb", Value: "true"}}}},
			want: `CREATE ROLE "alice" WITH LOGIN CREATEDB CONNECTION LIMIT 5;`},
		{name: "create role no login", change: engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("readers"), Kind: engine.PrincipalRole}},
			want: `CREATE ROLE "readers";`},
		{name: "hostile name", change: engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: `x"; DROP ROLE y; --`}},
			want: `DROP ROLE "x""; DROP ROLE y; --";`},
		{name: "alter valid until", change: engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("alice"),
			Attributes: []engine.Attribute{{Key: "valid_until", Value: "2030-01-02"}, {Key: "login", Value: "false"}}}},
			want: `ALTER ROLE "alice" WITH NOLOGIN VALID UNTIL E'2030-01-02';`},
		{name: "alter unknown attribute", change: engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("a"), Attributes: []engine.Attribute{{Key: "x; DROP", Value: "1"}}}},
			wantErr: "unknown attribute"},
		{name: "alter empty", change: engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("a")}}, wantErr: "no attributes"},
		{name: "grant table", change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("alice"), Object: table, Privileges: []string{"select", "update"}, GrantOption: true}},
			want: `GRANT SELECT, UPDATE ON TABLE "public"."or""ders" TO "alice" WITH GRANT OPTION;`},
		{name: "grant all on schema", change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("alice"), Object: engine.GrantObject{Kind: engine.GrantSchema, Path: []string{"app"}}, Privileges: []string{"ALL"}}},
			want: `GRANT ALL PRIVILEGES ON SCHEMA "app" TO "alice";`},
		{name: "grant column", change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("alice"), Object: engine.GrantObject{Kind: engine.GrantColumn, Path: []string{"public", "t", "c"}}, Privileges: []string{"SELECT"}}},
			want: `GRANT SELECT ("c") ON TABLE "public"."t" TO "alice";`},
		{name: "revoke database", change: engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: ref("alice"), Object: engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"shop"}}, Privileges: []string{"CONNECT"}}},
			want: `REVOKE CONNECT ON DATABASE "shop" FROM "alice";`},
		{name: "privilege injection", change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("a"), Object: table, Privileges: []string{"SELECT; DROP TABLE x"}}},
			wantErr: "does not apply"},
		{name: "wrong privilege for kind", change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("a"), Object: engine.GrantObject{Kind: engine.GrantSchema, Path: []string{"s"}}, Privileges: []string{"SELECT"}}},
			wantErr: "does not apply"},
		{name: "bad path", change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("a"), Object: engine.GrantObject{Kind: engine.GrantTable, Path: []string{"t"}}, Privileges: []string{"SELECT"}}},
			wantErr: "needs 2 names"},
		{name: "membership pg15", change: engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("alice"), Role: ref("readers"), Granted: true, Admin: true}},
			want: `GRANT "readers" TO "alice" WITH ADMIN OPTION;`},
		{name: "membership pg15 rejects inherit", change: engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("alice"), Role: ref("readers"), Granted: true, Inherit: ptr(false)}},
			wantErr: "PostgreSQL 16"},
		{name: "membership pg16 options", memberOptions: true, change: engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("alice"), Role: ref("readers"), Granted: true, Inherit: ptr(false), Set: ptr(true)}},
			want: `GRANT "readers" TO "alice" WITH ADMIN FALSE, INHERIT FALSE, SET TRUE;`},
		{name: "membership revoke", change: engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("alice"), Role: ref("readers")}},
			want: `REVOKE "readers" FROM "alice";`},
		{name: "two operations", change: engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "a"}, Create: &engine.CreatePrincipal{Ref: ref("b")}}, wantErr: "exactly one"},
		{name: "empty password", change: engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: ref("a")}}, wantErr: "password"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			steps, err := buildSteps(tc.change, tc.memberOptions)
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("err = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatal(err)
			}
			if got := scriptText(steps); got != tc.want {
				t.Fatalf("got  %s\nwant %s", got, tc.want)
			}
		})
	}
}

func TestPasswordNeverShown(t *testing.T) {
	const password = `s3cr'et\canary`
	changes := []engine.PrincipalChange{
		{Create: &engine.CreatePrincipal{Ref: ref("alice"), Kind: engine.PrincipalUser, Password: engine.NewSecret(password)}},
		{SetPassword: &engine.SetPassword{Ref: ref("alice"), Password: engine.NewSecret(password)}},
	}
	for _, change := range changes {
		steps, err := buildSteps(change, false)
		if err != nil {
			t.Fatal(err)
		}
		shown := scriptText(steps)
		if strings.Contains(shown, "s3cr") || !strings.Contains(shown, "PASSWORD '********'") {
			t.Fatalf("preview leaks or lacks mask: %s", shown)
		}
		if !strings.Contains(steps[0].sql, `E's3cr''et\\canary'`) {
			t.Fatalf("executed statement lacks escaped password: %s", steps[0].sql)
		}
		if out := fmt.Sprintf("%v %+v %#v", change.Create, change.SetPassword, change); strings.Contains(out, "s3cr") {
			t.Fatalf("change prints password: %s", out)
		}
	}
}

func TestSelfLockoutReason(t *testing.T) {
	session := sessionRoles{login: "me", roles: map[string]bool{"me": true, "ops": true}}
	now := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)
	attrs := func(k, v string) []engine.Attribute { return []engine.Attribute{{Key: k, Value: v}} }
	tests := []struct {
		name   string
		change engine.PrincipalChange
		locked bool
	}{
		{"drop self", engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "me"}}, true},
		{"drop role it depends on", engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "ops"}}, true},
		{"drop other", engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "bob"}}, false},
		{"nologin self", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("me"), Attributes: attrs("login", "false")}}, true},
		{"nologin other", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("bob"), Attributes: attrs("login", "false")}}, false},
		{"connection limit zero", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("me"), Attributes: attrs("connection_limit", "0")}}, true},
		{"connection limit five", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("me"), Attributes: attrs("connection_limit", "5")}}, false},
		{"expired", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("me"), Attributes: attrs("valid_until", "2020-01-01")}}, true},
		{"future expiry", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("me"), Attributes: attrs("valid_until", "2099-01-01")}}, false},
		{"drop superuser", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("me"), Attributes: attrs("superuser", "false")}}, true},
		{"leave role", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("me"), Role: ref("ops")}}, true},
		{"join role", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("me"), Role: ref("ops"), Granted: true}}, false},
		{"other leaves role", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("bob"), Role: ref("ops")}}, false},
		{"revoke connect", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: ref("me"), Object: engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"d"}}, Privileges: []string{"connect"}}}, true},
		{"revoke select", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: ref("me"), Object: engine.GrantObject{Kind: engine.GrantTable, Path: []string{"s", "t"}}, Privileges: []string{"SELECT"}}}, false},
		{"set own password", engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: ref("me"), Password: engine.NewSecret("x")}}, false},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			if got := selfLockoutReason(tc.change, session, now) != ""; got != tc.locked {
				t.Fatalf("locked = %v, want %v", got, tc.locked)
			}
		})
	}
}
