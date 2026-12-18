package mysql

import (
	"database/sql"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestSelfLockoutReason(t *testing.T) {
	me := ref("admin", "%")
	readers := ref("readers", "%")
	session := sessionState{variant: VariantMySQL, account: me, roles: map[engine.PrincipalRef]bool{readers: true}}
	global := engine.GrantObject{Kind: engine.GrantGlobal}
	table := engine.GrantObject{Kind: engine.GrantTable, Path: []string{"a", "b"}}
	tests := []struct {
		name   string
		change engine.PrincipalChange
		want   string
	}{
		{"drop self", engine.PrincipalChange{Drop: &me}, "drops"},
		{"drop role it holds", engine.PrincipalChange{Drop: &readers}, "drops"},
		{"drop other", engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "other", Host: "%"}}, ""},
		{"lock self", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: me, Attributes: []engine.Attribute{attr("account_locked", "true")}}}, "locks"},
		{"unlock self", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: me, Attributes: []engine.Attribute{attr("account_locked", "false")}}}, ""},
		{"expire self", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: me, Attributes: []engine.Attribute{attr("password_expired", "true")}}}, "expires"},
		{"lifetime on self", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: me, Attributes: []engine.Attribute{attr("password_lifetime", "30")}}}, "lifetime"},
		{"lock other", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("other", "%"), Attributes: []engine.Attribute{attr("account_locked", "true")}}}, ""},
		{"same name other host", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: ref("admin", "localhost"), Attributes: []engine.Attribute{attr("account_locked", "true")}}}, ""},
		{"revoke role from self", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: me, Role: ref("readers", "")}}, "removes"},
		{"revoke other role from self", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: me, Role: ref("unused", "%")}}, ""},
		{"grant role to self", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: me, Role: readers, Granted: true}}, ""},
		{"revoke role from another user", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("other", "%"), Role: readers}}, ""},
		{"revoke global from self", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: me, Object: global, Privileges: []string{"SELECT"}}}, "revokes"},
		{"revoke grant option from self", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: me, Object: table, Privileges: []string{"grant option"}}}, "revokes"},
		{"revoke create user from self", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: me, Object: table, Privileges: []string{"CREATE USER"}}}, "revokes"},
		{"revoke all from self", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: me, Object: table, Privileges: []string{"all"}}}, "revokes"},
		{"revoke select on table from self", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: me, Object: table, Privileges: []string{"SELECT"}}}, ""},
		{"revoke global from other", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: ref("other", "%"), Object: global, Privileges: []string{"SELECT"}}}, ""},
		{"set own password", engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: me, Password: engine.NewSecret("x")}}, ""},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := selfLockoutReason(tt.change, session)
			if (tt.want == "") != (got == "") || !strings.Contains(got, tt.want) {
				t.Fatalf("reason = %q, want it to contain %q", got, tt.want)
			}
		})
	}
}

func TestActiveRoles(t *testing.T) {
	tests := []struct {
		name    string
		variant Variant
		in      sql.NullString
		want    []engine.PrincipalRef
	}{
		{"null", VariantMariaDB, sql.NullString{}, nil},
		{"none", VariantMySQL, sql.NullString{String: "NONE", Valid: true}, nil},
		{"mysql list", VariantMySQL, sql.NullString{String: "`r1`@`%`,`we``ird`@`10.%`", Valid: true}, []engine.PrincipalRef{ref("r1", "%"), ref("we`ird", "10.%")}},
		{"mariadb name", VariantMariaDB, sql.NullString{String: "readers", Valid: true}, []engine.PrincipalRef{ref("readers", "")}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := activeRoles(tt.variant, tt.in)
			if len(got) != len(tt.want) {
				t.Fatalf("got %v, want %v", got, tt.want)
			}
			for i := range got {
				if got[i] != tt.want[i] {
					t.Fatalf("got %v, want %v", got, tt.want)
				}
			}
		})
	}
}
