package mongo

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"
	"testing"

	"github.com/google/uuid"
	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func mref(db, name string) engine.PrincipalRef {
	return engine.PrincipalRef{Database: db, Name: name}
}

func bptr(v bool) *bool { return &v }

func TestBuildCommand(t *testing.T) {
	coll := engine.GrantObject{Kind: engine.GrantCollection, Path: []string{"app", "orders"}}
	tests := []struct {
		name    string
		change  engine.PrincipalChange
		kind    engine.PrincipalKind
		wantDB  string
		want    string
		wantErr string
	}{
		{
			name:   "create user with password only",
			change: engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: mref("app", "rbac_e2e"), Kind: engine.PrincipalUser, Password: engine.NewSecret("canary-secret")}},
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"createUser":"rbac_e2e","pwd":"********","roles":[]})`,
		},
		{
			name: "create user with attributes fixed order",
			change: engine.PrincipalChange{Create: &engine.CreatePrincipal{
				Ref:      mref("app", "alice"),
				Kind:     engine.PrincipalUser,
				Password: engine.NewSecret("canary-secret"),
				Attributes: []engine.Attribute{
					{Key: "authentication_restrictions", Value: `[{"serverAddress":["10.0.0.1"],"clientSource":["127.0.0.1/32"]}]`},
					{Key: "mechanisms", Value: "SCRAM-SHA-256, SCRAM-SHA-1"},
				},
			}},
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"createUser":"alice","pwd":"********","roles":[],"mechanisms":["SCRAM-SHA-1","SCRAM-SHA-256"],"authenticationRestrictions":[{"clientSource":["127.0.0.1/32"],"serverAddress":["10.0.0.1"]}]})`,
		},
		{
			name:   "create external user without password",
			change: engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: mref("$external", "CN=svc"), Kind: engine.PrincipalUser}},
			wantDB: "$external",
			want:   `db.getSiblingDB("$external").runCommand({"createUser":"CN=svc","roles":[]})`,
		},
		{
			name:    "create external user rejects password",
			change:  engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: mref("$external", "CN=svc"), Kind: engine.PrincipalUser, Password: engine.NewSecret("pw")}},
			wantErr: "must not have a password",
		},
		{
			name:    "create user requires password",
			change:  engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: mref("app", "alice"), Kind: engine.PrincipalUser}},
			wantErr: "password must not be empty",
		},
		{
			name:   "create role",
			change: engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: mref("app", "readers"), Kind: engine.PrincipalRole}},
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"createRole":"readers","privileges":[],"roles":[]})`,
		},
		{
			name:    "create role rejects password",
			change:  engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: mref("app", "readers"), Kind: engine.PrincipalRole, Password: engine.NewSecret("pw")}},
			wantErr: "cannot have a password",
		},
		{
			name: "alter user",
			change: engine.PrincipalChange{Alter: &engine.AlterPrincipal{
				Ref: mref("app", "alice"),
				Attributes: []engine.Attribute{
					{Key: "mechanisms", Value: "SCRAM-SHA-256"},
					{Key: "authentication_restrictions", Value: `[]`},
				},
			}},
			kind:   engine.PrincipalUser,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"updateUser":"alice","mechanisms":["SCRAM-SHA-256"],"authenticationRestrictions":[]})`,
		},
		{
			name:    "alter user rejects empty attributes",
			change:  engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: mref("app", "alice")}},
			kind:    engine.PrincipalUser,
			wantErr: "no attributes",
		},
		{
			name:    "alter user rejects unknown attribute",
			change:  engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: mref("app", "alice"), Attributes: []engine.Attribute{{Key: "customData", Value: "{}"}}}},
			kind:    engine.PrincipalUser,
			wantErr: "unsupported attribute",
		},
		{
			name:    "alter user rejects bad restrictions json",
			change:  engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: mref("app", "alice"), Attributes: []engine.Attribute{{Key: "authentication_restrictions", Value: `[{"unknown":["x"]}]`}}}},
			kind:    engine.PrincipalUser,
			wantErr: "authentication_restrictions",
		},
		{
			name:    "alter role refused",
			change:  engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: mref("app", "readers"), Attributes: []engine.Attribute{{Key: "mechanisms", Value: "SCRAM-SHA-256"}}}},
			kind:    engine.PrincipalRole,
			wantErr: "updateRole",
		},
		{
			name:   "drop user",
			change: engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: "app", Name: "alice"}},
			kind:   engine.PrincipalUser,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"dropUser":"alice"})`,
		},
		{
			name:   "drop role",
			change: engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: "app", Name: "readers"}},
			kind:   engine.PrincipalRole,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"dropRole":"readers"})`,
		},
		{
			name:   "set password",
			change: engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: mref("app", "alice"), Password: engine.NewSecret("new-canary")}},
			kind:   engine.PrincipalUser,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"updateUser":"alice","pwd":"********"})`,
		},
		{
			name:    "set password on role refused",
			change:  engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: mref("app", "readers"), Password: engine.NewSecret("pw")}},
			kind:    engine.PrincipalRole,
			wantErr: "cannot have a password",
		},
		{
			name:   "grant role to user",
			change: engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("app", "alice"), Role: mref("app", "read"), Granted: true}},
			kind:   engine.PrincipalUser,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"grantRolesToUser":"alice","roles":[{"role":"read","db":"app"}]})`,
		},
		{
			name:   "revoke role from user",
			change: engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("app", "alice"), Role: mref("app", "read"), Granted: false}},
			kind:   engine.PrincipalUser,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"revokeRolesFromUser":"alice","roles":[{"role":"read","db":"app"}]})`,
		},
		{
			name:   "grant role to role",
			change: engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("app", "editors"), Role: mref("app", "readers"), Granted: true}},
			kind:   engine.PrincipalRole,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"grantRolesToRole":"editors","roles":[{"role":"readers","db":"app"}]})`,
		},
		{
			name:   "revoke role from role",
			change: engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("app", "editors"), Role: mref("app", "readers"), Granted: false}},
			kind:   engine.PrincipalRole,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"revokeRolesFromRole":"editors","roles":[{"role":"readers","db":"app"}]})`,
		},
		{
			name:    "membership rejects admin",
			change:  engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("app", "alice"), Role: mref("app", "read"), Granted: true, Admin: true}},
			kind:    engine.PrincipalUser,
			wantErr: "admin option",
		},
		{
			name:    "membership rejects inherit",
			change:  engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("app", "alice"), Role: mref("app", "read"), Granted: true, Inherit: bptr(true)}},
			kind:    engine.PrincipalUser,
			wantErr: "inherit or set",
		},
		{
			name:    "membership rejects set",
			change:  engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("app", "alice"), Role: mref("app", "read"), Granted: true, Set: bptr(false)}},
			kind:    engine.PrincipalUser,
			wantErr: "inherit or set",
		},
		{
			name:   "grant privileges to role collection",
			change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: mref("app", "readers"), Object: coll, Privileges: []string{"insert", "find", "find"}}},
			kind:   engine.PrincipalRole,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"grantPrivilegesToRole":"readers","privileges":[{"resource":{"db":"app","collection":"orders"},"actions":["find","insert"]}]})`,
		},
		{
			name:   "revoke privileges from role database",
			change: engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: mref("app", "readers"), Object: engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"app"}}, Privileges: []string{"find"}}},
			kind:   engine.PrincipalRole,
			wantDB: "app",
			want:   `db.getSiblingDB("app").runCommand({"revokePrivilegesFromRole":"readers","privileges":[{"resource":{"db":"app","collection":""},"actions":["find"]}]})`,
		},
		{
			name:   "grant privileges all databases",
			change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: mref("admin", "ops"), Object: engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"*"}}, Privileges: []string{"find"}}},
			kind:   engine.PrincipalRole,
			wantDB: "admin",
			want:   `db.getSiblingDB("admin").runCommand({"grantPrivilegesToRole":"ops","privileges":[{"resource":{"db":"","collection":""},"actions":["find"]}]})`,
		},
		{
			name:   "grant privileges cluster",
			change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: mref("admin", "ops"), Object: engine.GrantObject{Kind: engine.GrantGlobal}, Privileges: []string{"serverStatus"}}},
			kind:   engine.PrincipalRole,
			wantDB: "admin",
			want:   `db.getSiblingDB("admin").runCommand({"grantPrivilegesToRole":"ops","privileges":[{"resource":{"cluster":true},"actions":["serverStatus"]}]})`,
		},
		{
			name:   "grant privileges anyResource",
			change: engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: mref("admin", "ops"), Object: engine.GrantObject{Kind: engine.GrantGlobal, Path: []string{"anyResource"}}, Privileges: []string{"find"}}},
			kind:   engine.PrincipalRole,
			wantDB: "admin",
			want:   `db.getSiblingDB("admin").runCommand({"grantPrivilegesToRole":"ops","privileges":[{"resource":{"anyResource":true},"actions":["find"]}]})`,
		},
		{
			name:    "grant privileges to user rejected",
			change:  engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: mref("app", "alice"), Object: coll, Privileges: []string{"find"}}},
			kind:    engine.PrincipalUser,
			wantErr: "through roles",
		},
		{
			name:    "revoke privileges from user rejected",
			change:  engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: mref("app", "alice"), Object: coll, Privileges: []string{"find"}}},
			kind:    engine.PrincipalUser,
			wantErr: "through roles",
		},
		{
			name:    "grant rejects unknown action",
			change:  engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: mref("app", "readers"), Object: coll, Privileges: []string{"dropAllTheThings"}}},
			kind:    engine.PrincipalRole,
			wantErr: "unknown MongoDB privilege action",
		},
		{
			name:    "grant rejects grant option",
			change:  engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: mref("app", "readers"), Object: coll, Privileges: []string{"find"}, GrantOption: true}},
			kind:    engine.PrincipalRole,
			wantErr: "grant option",
		},
		{
			name:    "grant rejects unsupported kind",
			change:  engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: mref("app", "readers"), Object: engine.GrantObject{Kind: engine.GrantTable, Path: []string{"s", "t"}}, Privileges: []string{"find"}}},
			kind:    engine.PrincipalRole,
			wantErr: "unsupported grant object kind",
		},
		{
			name:    "ref rejects empty database",
			change:  engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "alice"}},
			kind:    engine.PrincipalUser,
			wantErr: "database must not be empty",
		},
		{
			name:    "ref rejects host",
			change:  engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "alice", Database: "app", Host: "%"}},
			kind:    engine.PrincipalUser,
			wantErr: "host patterns",
		},
		{
			name:    "multiple operations rejected",
			change:  engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "a", Database: "app"}, Create: &engine.CreatePrincipal{Ref: mref("app", "b"), Kind: engine.PrincipalRole}},
			wantErr: "exactly one",
		},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			cmd, err := buildCommand(tc.change, tc.kind)
			if tc.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
					t.Fatalf("err = %v, want containing %q", err, tc.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatal(err)
			}
			if cmd.db != tc.wantDB {
				t.Fatalf("db = %q, want %q", cmd.db, tc.wantDB)
			}
			got, err := cmd.render()
			if err != nil {
				t.Fatal(err)
			}
			if got != tc.want {
				t.Fatalf("got  %s\nwant %s", got, tc.want)
			}
		})
	}
}

func TestPasswordRedaction(t *testing.T) {
	const pw = "canary-Secret-42!"
	changes := []engine.PrincipalChange{
		{Create: &engine.CreatePrincipal{Ref: mref("app", "alice"), Kind: engine.PrincipalUser, Password: engine.NewSecret(pw)}},
		{SetPassword: &engine.SetPassword{Ref: mref("app", "alice"), Password: engine.NewSecret(pw)}},
	}
	for _, ch := range changes {
		cmd, err := buildCommand(ch, engine.PrincipalUser)
		if err != nil {
			t.Fatal(err)
		}
		rendered, err := cmd.render()
		if err != nil {
			t.Fatal(err)
		}
		if strings.Contains(rendered, pw) || !strings.Contains(rendered, passwordMask) {
			t.Fatalf("script leaks or omits mask: %s", rendered)
		}
		var gotPw string
		for _, elem := range cmd.cmd {
			if elem.Key == "pwd" {
				gotPw, _ = elem.Value.(string)
			}
		}
		if gotPw != pw {
			t.Fatalf("sent command lacks real password")
		}
		if printed := fmt.Sprintf("%v %+v %#v", ch.Create, ch.SetPassword, ch); strings.Contains(printed, pw) {
			t.Fatalf("change prints password: %s", printed)
		}
	}
	rawErr := mongo.CommandError{Code: 51003, Message: "failed with " + pw + " full response: {pwd: \"" + pw + "\"}"}
	redacted := redactedError(ID, "apply change", rawErr, engine.NewSecret(pw))
	if strings.Contains(redacted.Error(), pw) || strings.Contains(redacted.Error(), "full response") {
		t.Fatalf("redactedError leaked details: %s", redacted)
	}
	var ee *engine.Error
	if !errors.As(redacted, &ee) || ee.Err != nil {
		t.Fatalf("redactedError retained cause: %#v", redacted)
	}
}

func TestResourceRoundTripAndCover(t *testing.T) {
	cases := []struct {
		name string
		res  mongoResource
		obj  engine.GrantObject
	}{
		{"collection", mongoResource{DB: "app", Collection: "orders"}, engine.GrantObject{Kind: engine.GrantCollection, Path: []string{"app", "orders"}}},
		{"database", mongoResource{DB: "app"}, engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"app"}}},
		{"all databases", mongoResource{}, engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"*"}}},
		{"collection across all dbs", mongoResource{Collection: "system.profile"}, engine.GrantObject{Kind: engine.GrantCollection, Path: []string{"*", "system.profile"}}},
		{"cluster", mongoResource{Cluster: true}, engine.GrantObject{Kind: engine.GrantGlobal, Path: []string{}}},
		{"anyResource", mongoResource{AnyResource: true}, engine.GrantObject{Kind: engine.GrantGlobal, Path: []string{"anyResource"}}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			gotObj := tc.res.toGrantObject()
			if gotObj.Kind != tc.obj.Kind || !slices.Equal(gotObj.Path, tc.obj.Path) {
				t.Fatalf("toGrantObject = %+v, want %+v", gotObj, tc.obj)
			}
			gotRes, err := resourceFromGrantObject(tc.obj)
			if err != nil || gotRes != tc.res {
				t.Fatalf("resourceFromGrantObject = %+v, %v, want %+v", gotRes, err, tc.res)
			}
			b, err := bson.Marshal(tc.res.toBSON())
			if err != nil {
				t.Fatal(err)
			}
			decoded, ok := decodeResource(b)
			if !ok || decoded != tc.res {
				t.Fatalf("decodeResource = %+v, %v, want %+v", decoded, ok, tc.res)
			}
		})
	}
	target := mongoResource{DB: "app", Collection: "orders"}
	coverCases := []struct {
		name  string
		res   mongoResource
		match bool
		rank  int
	}{
		{"exact", mongoResource{DB: "app", Collection: "orders"}, true, 0},
		{"same db", mongoResource{DB: "app"}, true, 1},
		{"all dbs", mongoResource{}, true, 2},
		{"same coll all dbs", mongoResource{Collection: "orders"}, true, 2},
		{"anyResource", mongoResource{AnyResource: true}, true, 3},
		{"other db", mongoResource{DB: "other"}, false, 0},
		{"other coll", mongoResource{DB: "app", Collection: "users"}, false, 0},
		{"cluster", mongoResource{Cluster: true}, false, 0},
	}
	for _, tc := range coverCases {
		t.Run("cover/"+tc.name, func(t *testing.T) {
			rank, ok := resourceCoverRank(tc.res, target)
			if ok != tc.match || rank != tc.rank {
				t.Fatalf("got (%d, %v), want (%d, %v)", rank, ok, tc.rank, tc.match)
			}
		})
	}
}

func TestResolveRoleGraphBatchedAndCycleSafe(t *testing.T) {
	makeRole := func(db, name string, privs bson.A, parents bson.A) bson.Raw {
		b, err := bson.Marshal(bson.D{{Key: "role", Value: name}, {Key: "db", Value: db}, {Key: "privileges", Value: privs}, {Key: "roles", Value: parents}})
		if err != nil {
			t.Fatal(err)
		}
		return b
	}
	store := map[roleKey]bson.Raw{
		{Database: "app", Name: "r1"}: makeRole("app", "r1",
			bson.A{bson.D{{Key: "resource", Value: bson.D{{Key: "db", Value: "app"}, {Key: "collection", Value: "a"}}}, {Key: "actions", Value: bson.A{"find"}}}},
			bson.A{bson.D{{Key: "role", Value: "r2"}, {Key: "db", Value: "app"}}},
		),
		{Database: "app", Name: "r2"}: makeRole("app", "r2",
			bson.A{bson.D{{Key: "resource", Value: bson.D{{Key: "db", Value: "app"}, {Key: "collection", Value: "b"}}}, {Key: "actions", Value: bson.A{"insert"}}}},
			bson.A{bson.D{{Key: "role", Value: "r1"}, {Key: "db", Value: "app"}}},
		),
		{Database: "app", Name: "r3"}: makeRole("app", "r3",
			bson.A{bson.D{{Key: "resource", Value: bson.D{{Key: "db", Value: "app"}, {Key: "collection", Value: "c"}}}, {Key: "actions", Value: bson.A{"update"}}}},
			bson.A{},
		),
	}
	calls := 0
	var seen []roleKey
	err := resolveRoleGraph([]roleKey{{Database: "app", Name: "r1"}, {Database: "app", Name: "r3"}}, nil, func(wave []roleKey) ([]bson.Raw, error) {
		calls++
		var docs []bson.Raw
		for _, k := range wave {
			if d, ok := store[k]; ok {
				docs = append(docs, d)
			}
		}
		return docs, nil
	}, func(k roleKey, _ bson.Raw) {
		seen = append(seen, k)
	})
	if err != nil {
		t.Fatal(err)
	}
	if calls != 2 || len(seen) != 3 {
		t.Fatalf("calls = %d, seen = %v (want 2 batched waves and 3 unique roles)", calls, seen)
	}
}

func TestDecodeUserAndRolePrincipals(t *testing.T) {
	id := uuid.New()
	userDoc, err := bson.Marshal(bson.D{
		{Key: "user", Value: "alice"},
		{Key: "db", Value: "app"},
		{Key: "userId", Value: bson.Binary{Subtype: bson.TypeBinaryUUID, Data: id[:]}},
		{Key: "mechanisms", Value: bson.A{"SCRAM-SHA-256", "SCRAM-SHA-1"}},
		{Key: "authenticationRestrictions", Value: bson.A{bson.D{{Key: "clientSource", Value: bson.A{"127.0.0.1/32"}}}}},
		{Key: "customData", Value: bson.D{{Key: "secret", Value: "must-not-expose"}}},
		{Key: "credentials", Value: bson.D{{Key: "SCRAM-SHA-256", Value: "hash"}}},
		{Key: "roles", Value: bson.A{bson.D{{Key: "role", Value: "read"}, {Key: "db", Value: "app"}}}},
	})
	if err != nil {
		t.Fatal(err)
	}
	p, memberships := decodeUserPrincipal(userDoc, map[roleKey]bool{{Database: "app", Name: "alice"}: true})
	if p.Kind != engine.PrincipalUser || p.BuiltIn || !p.IsSessionLogin || p.Ref.Host != "" {
		t.Fatalf("user principal = %+v", p)
	}
	if len(memberships) != 1 || memberships[0].Admin || memberships[0].Inherit != nil || memberships[0].Set != nil {
		t.Fatalf("memberships = %+v", memberships)
	}
	attrMap := map[string]string{}
	for _, a := range p.Attributes {
		attrMap[a.Key] = a.Value
	}
	if attrMap["mechanisms"] != "SCRAM-SHA-1,SCRAM-SHA-256" || attrMap["user_id"] != id.String() || !strings.Contains(attrMap["authentication_restrictions"], "127.0.0.1/32") {
		t.Fatalf("attributes = %+v", attrMap)
	}
	if strings.Contains(fmt.Sprint(p), "must-not-expose") || strings.Contains(fmt.Sprint(p), "hash") {
		t.Fatalf("exposed customData or credentials: %+v", p)
	}

	roleDoc, err := bson.Marshal(bson.D{
		{Key: "role", Value: "read"},
		{Key: "db", Value: "app"},
		{Key: "isBuiltin", Value: true},
		{Key: "roles", Value: bson.A{}},
	})
	if err != nil {
		t.Fatal(err)
	}
	rp, _ := decodeRolePrincipal(roleDoc)
	if rp.Kind != engine.PrincipalRole || !rp.BuiltIn || rp.IsSessionLogin {
		t.Fatalf("role principal = %+v", rp)
	}

	docDBUser, err := bson.Marshal(bson.D{
		{Key: "user", Value: "queravue"},
		{Key: "db", Value: "admin"},
		{Key: "userId", Value: "admin.queravue"},
	})
	if err != nil {
		t.Fatal(err)
	}
	dp, _ := decodeUserPrincipal(docDBUser, nil)
	if !slices.ContainsFunc(dp.Attributes, func(a engine.Attribute) bool { return a.Key == "user_id" && a.Value == "admin.queravue" }) {
		t.Fatalf("documentdb string user_id missing: %+v", dp.Attributes)
	}
}

func TestSelfLockoutReason(t *testing.T) {
	s := sessionInfo{
		users: map[roleKey]bool{{Database: "admin", Name: "me"}: true},
		roles: map[roleKey]bool{
			{Database: "admin", Name: "ops"}:       true,
			{Database: "admin", Name: "userAdmin"}: true,
			{Database: "app", Name: "reader"}:      true,
		},
		userAdminRoles: map[roleKey]bool{
			{Database: "admin", Name: "ops"}:       true,
			{Database: "admin", Name: "userAdmin"}: true,
		},
	}
	coll := engine.GrantObject{Kind: engine.GrantCollection, Path: []string{"app", "orders"}}
	tests := []struct {
		name   string
		change engine.PrincipalChange
		locked bool
	}{
		{"drop session user", engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: "admin", Name: "me"}}, true},
		{"drop other user", engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: "app", Name: "bob"}}, false},
		{"drop transitive userAdmin role", engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: "admin", Name: "ops"}}, true},
		{"drop direct userAdmin role", engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: "admin", Name: "userAdmin"}}, true},
		{"drop non-admin held role", engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: "app", Name: "reader"}}, false},
		{"revoke admin role from session user", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("admin", "me"), Role: mref("admin", "ops"), Granted: false}}, true},
		{"revoke admin role from held role", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("admin", "ops"), Role: mref("admin", "userAdmin"), Granted: false}}, true},
		{"grant admin role to session user", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("admin", "me"), Role: mref("admin", "ops"), Granted: true}}, false},
		{"revoke non-admin role from session user", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: mref("admin", "me"), Role: mref("app", "reader"), Granted: false}}, false},
		{"change own password", engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: mref("admin", "me"), Password: engine.NewSecret("pw")}}, true},
		{"change other password", engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: mref("app", "bob"), Password: engine.NewSecret("pw")}}, false},
		{"revoke changeOwnPassword from held role", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: mref("app", "reader"), Object: coll, Privileges: []string{"changeOwnPassword"}}}, true},
		{"revoke grantRole from held role", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: mref("admin", "ops"), Object: coll, Privileges: []string{"grantRole"}}}, true},
		{"revoke revokeRole from held role", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: mref("admin", "ops"), Object: coll, Privileges: []string{"revokeRole"}}}, true},
		{"revoke find from held role", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: mref("app", "reader"), Object: coll, Privileges: []string{"find"}}}, false},
		{"revoke grantRole from unheld role", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: mref("app", "other"), Object: coll, Privileges: []string{"grantRole"}}}, false},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			if got := selfLockoutReason(tc.change, s) != ""; got != tc.locked {
				t.Fatalf("locked = %v, want %v", got, tc.locked)
			}
		})
	}
}

func TestPageTokenRoundTripAndWindow(t *testing.T) {
	k := principalSortKey{Database: "app", Name: "user_0499", Kind: engine.PrincipalUser}
	tok := encodeOpaqueToken(k)
	got, ok, err := decodeOpaqueToken[principalSortKey](tok)
	if err != nil || !ok || got != k {
		t.Fatalf("round trip = %+v, %v, %v", got, ok, err)
	}
	if _, _, err := decodeOpaqueToken[principalSortKey]("%%%not-base64%%%"); err == nil {
		t.Fatal("expected error for corrupt token")
	}

	var all []engine.Principal
	for i := 1199; i >= 0; i-- {
		all = append(all, engine.Principal{Ref: mref("app", fmt.Sprintf("u%04d", i)), Kind: engine.PrincipalUser})
	}
	var collected []string
	token := ""
	for {
		after, hasAfter, err := decodeOpaqueToken[principalSortKey](token)
		if err != nil {
			t.Fatal(err)
		}
		win := newTopWindow(501, after, hasAfter, sortKeyOf, comparePrincipalKey)
		for _, p := range all {
			win.add(p)
		}
		items := win.sorted()
		if len(items) > 500 {
			for _, p := range items[:500] {
				collected = append(collected, p.Ref.Name)
			}
			token = encodeOpaqueToken(sortKeyOf(items[499]))
		} else {
			for _, p := range items {
				collected = append(collected, p.Ref.Name)
			}
			break
		}
	}
	if len(collected) != 1200 || collected[0] != "u0000" || collected[1199] != "u1199" {
		t.Fatalf("paged len=%d first=%s last=%s", len(collected), collected[0], collected[len(collected)-1])
	}
}

func TestReadOnlyVariantGating(t *testing.T) {
	ctx := context.Background()
	change := engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: "app", Name: "alice"}}
	for _, v := range []Variant{VariantCosmos, VariantDocumentDB} {
		c := &Conn{variant: v, id: New(v).desc.ID}
		if _, err := c.BuildChange(ctx, change); engine.KindOf(err) != engine.KindUnsupported {
			t.Fatalf("%s BuildChange = %v, want unsupported", c.id, err)
		}
		if _, err := c.ApplyChange(ctx, change); engine.KindOf(err) != engine.KindUnsupported {
			t.Fatalf("%s ApplyChange = %v, want unsupported", c.id, err)
		}
		err := c.classifyRBACRead("list users", mongo.CommandError{Code: codeCommandNotSupported, Message: "usersInfo not supported"})
		if engine.KindOf(err) != engine.KindUnsupported {
			t.Fatalf("%s classifyRBACRead = %v, want unsupported", c.id, err)
		}
	}
}
