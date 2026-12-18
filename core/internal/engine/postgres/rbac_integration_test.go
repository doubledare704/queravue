//go:build integration

package postgres

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const rbacCanary = "canary-Pw-9f3x"

func rbacExec(t *testing.T, ctx context.Context, c engine.Conn, sql string) error {
	t.Helper()
	_, err := c.(engine.Executor).Execute(ctx, engine.Statement{SQL: sql}, nopSink{})
	return err
}

func rbacApply(t *testing.T, ctx context.Context, um engine.UserManager, change engine.PrincipalChange) engine.ChangePlan {
	t.Helper()
	plan, err := um.BuildChange(ctx, change)
	if err != nil {
		t.Fatalf("build: %v", err)
	}
	if strings.Contains(plan.Script, rbacCanary) {
		t.Fatalf("preview leaks the password: %s", plan.Script)
	}
	applied, err := um.ApplyChange(ctx, change)
	if err != nil {
		t.Fatalf("apply %q: %v", plan.Script, err)
	}
	return applied
}

func TestIntegrationRbacPostgres(t *testing.T) {
	var logs bytes.Buffer
	previous := slog.Default()
	slog.SetDefault(slog.New(slog.NewTextHandler(&logs, &slog.HandlerOptions{Level: slog.LevelDebug})))
	t.Cleanup(func() { slog.SetDefault(previous) })

	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	params, secret := pgParams()
	admin, err := connectPG(ctx, params, secret)
	if err != nil {
		t.Fatalf("connect: %v (is `make db-up` running?)", err)
	}
	defer func() { _ = admin.Close() }()
	um, ok := admin.(engine.UserManager)
	if !ok || !engine.Provides(admin, engine.CapUserManager) {
		t.Fatal("postgres conn must implement UserManager")
	}

	cleanup := func() {
		bg := context.Background()
		for _, sql := range []string{
			"DROP SCHEMA IF EXISTS rbac_it CASCADE",
			"DROP ROLE IF EXISTS rbac_alice", "DROP ROLE IF EXISTS rbac_readers",
		} {
			_ = rbacExec(t, bg, admin, sql)
		}
	}
	cleanup()
	t.Cleanup(cleanup)
	for _, sql := range []string{
		"CREATE SCHEMA rbac_it", "CREATE TABLE rbac_it.orders (id int)", "INSERT INTO rbac_it.orders VALUES (1)",
	} {
		if err := rbacExec(t, ctx, admin, sql); err != nil {
			t.Fatal(err)
		}
	}

	rbacApply(t, ctx, um, engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: ref("rbac_alice"), Kind: engine.PrincipalUser, Password: engine.NewSecret(rbacCanary)}})

	aliceParams := with(params, ParamUser, "rbac_alice")
	alice, err := connectPG(ctx, aliceParams, engine.NewSecret(rbacCanary))
	if err != nil {
		t.Fatalf("login as created user: %v", err)
	}
	defer func() { _ = alice.Close() }()
	if err := rbacExec(t, ctx, alice, "SELECT id FROM rbac_it.orders"); err == nil {
		t.Fatal("alice must not read orders before any grant")
	}

	orders := engine.GrantObject{Kind: engine.GrantTable, Path: []string{"rbac_it", "orders"}}
	rbacApply(t, ctx, um, engine.PrincipalChange{Grant: &engine.GrantPrivileges{
		Grantee: ref("rbac_alice"), Object: engine.GrantObject{Kind: engine.GrantSchema, Path: []string{"rbac_it"}}, Privileges: []string{"USAGE"}}})
	rbacApply(t, ctx, um, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("rbac_alice"), Object: orders, Privileges: []string{"SELECT"}}})
	if err := rbacExec(t, ctx, alice, "SELECT id FROM rbac_it.orders"); err != nil {
		t.Fatalf("alice must read orders after grant: %v", err)
	}
	direct := grantsOf(t, ctx, um, "rbac_alice")
	if g := findGrant(direct, orders); g == nil || !slices.Equal(g.Privileges, []string{"SELECT"}) || g.InheritedFrom != nil {
		t.Fatalf("direct grant missing: %+v", direct)
	}
	rbacApply(t, ctx, um, engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: ref("rbac_alice"), Object: orders, Privileges: []string{"SELECT"}}})
	if err := rbacExec(t, ctx, alice, "SELECT id FROM rbac_it.orders"); err == nil {
		t.Fatal("alice must not read orders after revoke")
	}

	rbacApply(t, ctx, um, engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref("rbac_readers"), Kind: engine.PrincipalRole}})
	rbacApply(t, ctx, um, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("rbac_readers"), Object: orders, Privileges: []string{"SELECT"}}})
	rbacApply(t, ctx, um, engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("rbac_alice"), Role: ref("rbac_readers"), Granted: true}})
	if err := rbacExec(t, ctx, alice, "SELECT id FROM rbac_it.orders"); err != nil {
		t.Fatalf("alice must read orders through the role: %v", err)
	}
	inherited := findGrant(grantsOf(t, ctx, um, "rbac_alice"), orders)
	if inherited == nil || inherited.InheritedFrom == nil || inherited.InheritedFrom.Name != "rbac_readers" || inherited.Grantee.Name != "rbac_alice" {
		t.Fatalf("inherited grant missing: %+v", inherited)
	}
	onObject, err := um.ListGrants(ctx, engine.GrantScope{Object: &orders}, engine.PageQuery{})
	if err != nil || findGrant(onObject.Grants, orders) == nil {
		t.Fatalf("grants on object: %+v %v", onObject, err)
	}

	details, err := um.DescribePrincipal(ctx, ref("rbac_alice"))
	if err != nil || details.Principal.Kind != engine.PrincipalUser || details.Principal.BuiltIn || len(details.Memberships) != 1 || details.Memberships[0].Role.Name != "rbac_readers" {
		t.Fatalf("describe: %+v %v", details, err)
	}
	if _, err := um.DescribePrincipal(ctx, ref("rbac_missing")); engine.KindOf(err) != engine.KindNotFound {
		t.Fatalf("missing principal: %v", err)
	}

	if err := rbacExec(t, ctx, admin, "ALTER DEFAULT PRIVILEGES IN SCHEMA rbac_it GRANT SELECT ON TABLES TO rbac_readers"); err != nil {
		t.Fatal(err)
	}
	defaults, err := um.DefaultPrivileges(ctx, ref("rbac_readers"))
	if err != nil || len(defaults) != 1 || defaults[0].Schema != "rbac_it" || defaults[0].ObjectKind != engine.GrantTable || !slices.Equal(defaults[0].Privileges, []string{"SELECT"}) {
		t.Fatalf("default privileges: %+v %v", defaults, err)
	}

	page, err := um.ListPrincipals(ctx, engine.ListPrincipalsQuery{Search: "rbac_", Page: engine.PageQuery{Size: 1}})
	if err != nil || len(page.Principals) != 1 || page.NextToken == "" {
		t.Fatalf("first page: %+v %v", page, err)
	}
	next, err := um.ListPrincipals(ctx, engine.ListPrincipalsQuery{Search: "rbac_", Page: engine.PageQuery{Size: 1, Token: page.NextToken}})
	if err != nil || len(next.Principals) != 1 || next.Principals[0].Ref.Name <= page.Principals[0].Ref.Name {
		t.Fatalf("second page: %+v %v", next, err)
	}
	all, err := um.ListPrincipals(ctx, engine.ListPrincipalsQuery{})
	if err != nil || !slices.ContainsFunc(all.Principals, func(p engine.Principal) bool { return p.BuiltIn && strings.HasPrefix(p.Ref.Name, "pg_") }) ||
		!slices.ContainsFunc(all.Principals, func(p engine.Principal) bool { return p.IsSessionLogin && p.Ref.Name == params[ParamUser] }) {
		t.Fatalf("built-in or session flag missing: %v", err)
	}

	assertSelfLockout(t, ctx, um, params[ParamUser])
	assertBuiltInRefused(t, ctx, um)

	_, err = um.ApplyChange(ctx, engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: ref("rbac_alice"), Kind: engine.PrincipalUser, Password: engine.NewSecret(rbacCanary)}})
	if err == nil || strings.Contains(err.Error(), rbacCanary) {
		t.Fatalf("duplicate create must fail without the password: %v", err)
	}
	var engineErr *engine.Error
	if errors.As(err, &engineErr) && engineErr.Err != nil {
		t.Fatalf("redacted error keeps its cause: %v", engineErr.Err)
	}

	rbacApply(t, ctx, um, engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: ref("rbac_alice"), Password: engine.NewSecret(rbacCanary + "-2")}})
	rbacApply(t, ctx, um, engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: ref("rbac_alice"), Role: ref("rbac_readers")}})
	rbacApply(t, ctx, um, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: ref("rbac_readers"), Object: orders, Privileges: []string{"SELECT"}}})
	_ = rbacExec(t, ctx, admin, "DROP OWNED BY rbac_readers")
	rbacApply(t, ctx, um, engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "rbac_readers"}})
	if strings.Contains(logs.String(), rbacCanary) {
		t.Fatalf("password reached the logs: %s", logs.String())
	}
}

func grantsOf(t *testing.T, ctx context.Context, um engine.UserManager, name string) []engine.Grant {
	t.Helper()
	page, err := um.ListGrants(ctx, engine.GrantScope{Principal: &engine.PrincipalRef{Name: name}}, engine.PageQuery{})
	if err != nil {
		t.Fatal(err)
	}
	return page.Grants
}

func findGrant(grants []engine.Grant, obj engine.GrantObject) *engine.Grant {
	i := slices.IndexFunc(grants, func(g engine.Grant) bool { return g.Object.Kind == obj.Kind && slices.Equal(g.Object.Path, obj.Path) })
	if i < 0 {
		return nil
	}
	return &grants[i]
}

func assertSelfLockout(t *testing.T, ctx context.Context, um engine.UserManager, login string) {
	t.Helper()
	for _, change := range []engine.PrincipalChange{
		{Drop: &engine.PrincipalRef{Name: login}},
		{Alter: &engine.AlterPrincipal{Ref: ref(login), Attributes: []engine.Attribute{{Key: "login", Value: "false"}}}},
	} {
		plan, err := um.BuildChange(ctx, change)
		if err != nil {
			t.Fatal(err)
		}
		if !slices.ContainsFunc(plan.Warnings, func(w engine.ChangeWarning) bool { return w.Kind == engine.WarnSelfLockout }) {
			t.Fatalf("no self-lockout warning for %q: %+v", plan.Script, plan.Warnings)
		}
	}
	plan, err := um.BuildChange(ctx, engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "rbac_alice"}})
	if err != nil || len(plan.Warnings) != 0 || plan.Fingerprint == "" {
		t.Fatalf("dropping another role: %+v %v", plan, err)
	}
	again, _ := um.BuildChange(ctx, engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "rbac_alice"}})
	if again.Fingerprint != plan.Fingerprint {
		t.Fatal("fingerprint must be stable while the server state is unchanged")
	}
}

func assertBuiltInRefused(t *testing.T, ctx context.Context, um engine.UserManager) {
	t.Helper()
	change := engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "pg_monitor"}}
	plan, err := um.BuildChange(ctx, change)
	if err != nil || !slices.ContainsFunc(plan.Warnings, func(w engine.ChangeWarning) bool { return w.Kind == engine.WarnBuiltIn }) {
		t.Fatalf("built-in warning missing: %+v %v", plan, err)
	}
	if _, err := um.ApplyChange(ctx, change); !errors.Is(err, engine.ErrBuiltIn) {
		t.Fatalf("apply on built-in: %v", err)
	}
}

func TestIntegrationRbacCockroachReadOnly(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	c, err := New(VariantCockroach).Connect(ctx, engine.Config{EngineID: IDCockroach, Params: map[string]string{
		ParamHost: "127.0.0.1", ParamPort: "26257", ParamUser: "root", ParamDatabase: "defaultdb", ParamSSLMode: "disable"}}, engine.Secret{})
	if err != nil {
		t.Fatalf("connect: %v", err)
	}
	defer func() { _ = c.Close() }()
	um := c.(engine.UserManager)
	page, err := um.ListPrincipals(ctx, engine.ListPrincipalsQuery{})
	if err != nil || !slices.ContainsFunc(page.Principals, func(p engine.Principal) bool { return p.Ref.Name == "root" && p.BuiltIn && p.IsSessionLogin }) {
		t.Fatalf("list: %+v %v", page, err)
	}
	if _, err := um.DescribePrincipal(ctx, ref("root")); err != nil {
		t.Fatalf("describe: %v", err)
	}
	if _, err := um.ListGrants(ctx, engine.GrantScope{Principal: &engine.PrincipalRef{Name: "root"}}, engine.PageQuery{}); err != nil {
		t.Fatalf("grants: %v", err)
	}
	if _, err := um.DefaultPrivileges(ctx, ref("root")); err != nil {
		t.Fatalf("default privileges: %v", err)
	}
	change := engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "x"}}
	if _, err := um.BuildChange(ctx, change); engine.KindOf(err) != engine.KindUnsupported {
		t.Fatalf("build: %v", err)
	}
	if _, err := um.ApplyChange(ctx, change); engine.KindOf(err) != engine.KindUnsupported {
		t.Fatalf("apply: %v", err)
	}
}
