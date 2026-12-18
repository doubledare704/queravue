//go:build integration

package mysql

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const rbacCanary = "canary-Pw-9f3x"

type rbacTarget struct {
	variant  Variant
	prefix   string
	port     string
	password string
	builtIn  string
}

func (rt rbacTarget) connect(t *testing.T, ctx context.Context, user string, password string) engine.Conn {
	t.Helper()
	e := New(rt.variant)
	cfg := engine.Config{EngineID: e.Descriptor().ID, Params: map[string]string{
		ParamHost: env(rt.prefix+"_HOST", "127.0.0.1"), ParamPort: env(rt.prefix+"_PORT", rt.port),
		ParamUser: user, ParamTLS: "disable",
	}}
	c, err := e.Connect(ctx, cfg, engine.NewSecret(password))
	if err != nil {
		t.Fatalf("connect as %s: %v (is `docker compose -f dev/docker-compose.yml up -d` running?)", user, err)
	}
	return c
}

func (rt rbacTarget) host() string {
	if rt.variant == VariantMariaDB {
		return ""
	}
	return "%"
}

func rbacExec(ctx context.Context, c engine.Conn, sql string) error {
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
	if _, err := um.ApplyChange(ctx, change); err != nil {
		t.Fatalf("apply %q: %v", plan.Script, err)
	}
	return plan
}

func hasWarning(plan engine.ChangePlan, kind engine.ChangeWarningKind) bool {
	return slices.ContainsFunc(plan.Warnings, func(w engine.ChangeWarning) bool { return w.Kind == kind })
}

func findGrant(grants []engine.Grant, obj engine.GrantObject) *engine.Grant {
	i := slices.IndexFunc(grants, func(g engine.Grant) bool { return g.Object.Kind == obj.Kind && slices.Equal(g.Object.Path, obj.Path) })
	if i < 0 {
		return nil
	}
	return &grants[i]
}

func grantsOf(t *testing.T, ctx context.Context, um engine.UserManager, ref engine.PrincipalRef) []engine.Grant {
	t.Helper()
	page, err := um.ListGrants(ctx, engine.GrantScope{Principal: &ref}, engine.PageQuery{})
	if err != nil {
		t.Fatal(err)
	}
	return page.Grants
}

func TestIntegrationRbacMySQL(t *testing.T) {
	runRbacIntegration(t, rbacTarget{VariantMySQL, "MYSQL", "3306", "queravue", "mysql.sys"})
}

func TestIntegrationRbacMariaDB(t *testing.T) {
	runRbacIntegration(t, rbacTarget{VariantMariaDB, "MARIADB", "3307", "queravue", "mariadb.sys"})
}

func runRbacIntegration(t *testing.T, rt rbacTarget) {
	var logs bytes.Buffer
	previous := slog.Default()
	slog.SetDefault(slog.New(slog.NewTextHandler(&logs, &slog.HandlerOptions{Level: slog.LevelDebug})))
	t.Cleanup(func() { slog.SetDefault(previous) })

	ctx, cancel := context.WithTimeout(context.Background(), 4*time.Minute)
	defer cancel()
	admin := rt.connect(t, ctx, "root", rt.password)
	t.Cleanup(func() { _ = admin.Close() })
	um, ok := admin.(engine.UserManager)
	if !ok || !engine.Provides(admin, engine.CapUserManager) {
		t.Fatal("conn must implement UserManager")
	}
	host := rt.host()
	e2e := engine.PrincipalRef{Name: "rbac_e2e", Host: "%"}
	readers := engine.PrincipalRef{Name: "rbac_readers", Host: host}
	root := engine.PrincipalRef{Name: "root", Host: "%"}
	customers := engine.GrantObject{Kind: engine.GrantTable, Path: []string{"queravue", "customers"}}

	cleanup := func() {
		bg := context.Background()
		_ = rbacExec(bg, admin, "SET SESSION sql_mode = DEFAULT")
		_ = rbacExec(bg, admin, "DROP USER IF EXISTS 'rbac_e2e'@'%'")
		_ = rbacExec(bg, admin, "DROP PROCEDURE IF EXISTS queravue.rbac_proc")
		if rt.variant == VariantMariaDB {
			_ = rbacExec(bg, admin, "DROP ROLE IF EXISTS 'rbac_readers'")
		} else {
			_ = rbacExec(bg, admin, "DROP ROLE IF EXISTS 'rbac_readers'@'%'")
		}
		for i := range 8 {
			_ = rbacExec(bg, admin, fmt.Sprintf("DROP USER IF EXISTS 'rbac_pw%d'@'%%'", i))
		}
	}
	cleanup()
	t.Cleanup(cleanup)

	var list engine.PrincipalPage
	for token := ""; ; {
		page, err := um.ListPrincipals(ctx, engine.ListPrincipalsQuery{Page: engine.PageQuery{Token: token}})
		if err != nil {
			t.Fatal(err)
		}
		list.Principals = append(list.Principals, page.Principals...)
		if token = page.NextToken; token == "" {
			break
		}
	}
	find := func(name string) *engine.Principal {
		i := slices.IndexFunc(list.Principals, func(p engine.Principal) bool { return p.Ref.Name == name })
		if i < 0 {
			return nil
		}
		return &list.Principals[i]
	}
	if p := find(rt.builtIn); p == nil || !p.BuiltIn || p.Kind != engine.PrincipalUser {
		t.Fatalf("built-in %s missing or not locked: %+v", rt.builtIn, p)
	}
	if p := find("queravue"); p == nil || p.BuiltIn || p.IsSessionLogin {
		t.Fatalf("seeded user: %+v", p)
	}
	if p := find("root"); p == nil || p.BuiltIn {
		t.Fatalf("root must not be built-in: %+v", p)
	}
	if !slices.ContainsFunc(list.Principals, func(p engine.Principal) bool { return p.IsSessionLogin && p.Ref == root }) {
		t.Fatal("session login root@% not flagged")
	}

	rbacApply(t, ctx, um, engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: e2e, Kind: engine.PrincipalUser, Password: engine.NewSecret(rbacCanary)}})
	alice := rt.connect(t, ctx, "rbac_e2e", rbacCanary)
	defer func() { _ = alice.Close() }()
	if err := rbacExec(ctx, alice, "SELECT id FROM queravue.customers"); err == nil {
		t.Fatal("must not read before any grant")
	}
	rbacApply(t, ctx, um, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: e2e, Object: customers, Privileges: []string{"select"}}})
	if err := rbacExec(ctx, alice, "SELECT id FROM queravue.customers"); err != nil {
		t.Fatalf("select after grant: %v", err)
	}
	if err := rbacExec(ctx, alice, "INSERT INTO queravue.customers (name, email) VALUES ('x', 'rbac@example.com')"); err == nil {
		t.Fatal("insert must be refused")
	}
	if g := findGrant(grantsOf(t, ctx, um, e2e), customers); g == nil || !slices.Equal(g.Privileges, []string{"SELECT"}) || g.InheritedFrom != nil || g.GrantOption {
		t.Fatalf("direct grant: %+v", g)
	}
	onObject, err := um.ListGrants(ctx, engine.GrantScope{Object: &customers}, engine.PageQuery{})
	if err != nil || !slices.ContainsFunc(onObject.Grants, func(g engine.Grant) bool { return g.Grantee == e2e }) {
		t.Fatalf("grants on object: %+v %v", onObject, err)
	}
	rbacApply(t, ctx, um, engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: e2e, Object: customers, Privileges: []string{"SELECT"}}})
	if err := rbacExec(ctx, alice, "SELECT id FROM queravue.customers"); err == nil {
		t.Fatal("select must fail after revoke")
	}

	column := engine.GrantObject{Kind: engine.GrantColumn, Path: []string{"queravue", "customers", "name"}}
	rbacApply(t, ctx, um, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: e2e, Object: column, Privileges: []string{"SELECT"}, GrantOption: true}})
	if err := rbacExec(ctx, alice, "SELECT name FROM queravue.customers"); err != nil {
		t.Fatalf("column select: %v", err)
	}
	if g := findGrant(grantsOf(t, ctx, um, e2e), column); g == nil || !slices.Equal(g.Privileges, []string{"SELECT"}) {
		t.Fatalf("column grant: %+v", g)
	}
	if err := rbacExec(ctx, admin, "CREATE PROCEDURE queravue.rbac_proc() SELECT 1"); err != nil {
		t.Fatal(err)
	}
	proc := engine.GrantObject{Kind: engine.GrantRoutine, Path: []string{"queravue", "rbac_proc"}}
	rbacApply(t, ctx, um, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: e2e, Object: proc, Privileges: []string{"EXECUTE"}}})
	if g := findGrant(grantsOf(t, ctx, um, e2e), proc); g == nil || !slices.Equal(g.Privileges, []string{"EXECUTE"}) {
		t.Fatalf("routine grant: %+v", g)
	}
	db := engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"queravue"}}
	rbacApply(t, ctx, um, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: e2e, Object: db, Privileges: []string{"SELECT", "SHOW VIEW"}}})
	if g := findGrant(grantsOf(t, ctx, um, e2e), db); g == nil || !slices.Equal(g.Privileges, []string{"SELECT", "SHOW VIEW"}) {
		t.Fatalf("database grant: %+v", g)
	}
	rbacApply(t, ctx, um, engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: e2e, Object: db, Privileges: []string{"ALL"}}})

	rbacApply(t, ctx, um, engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: readers, Kind: engine.PrincipalRole}})
	rbacApply(t, ctx, um, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: readers, Object: customers, Privileges: []string{"SELECT"}}})
	rbacApply(t, ctx, um, engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: e2e, Role: readers, Granted: true, Admin: true}})
	setRole := "SET ROLE 'rbac_readers'"
	if rt.variant == VariantMySQL {
		setRole = "SET ROLE 'rbac_readers'@'%'"
	}
	if err := rbacExec(ctx, alice, setRole); err != nil {
		t.Fatal(err)
	}
	if err := rbacExec(ctx, alice, "SELECT id FROM queravue.customers"); err != nil {
		t.Fatalf("select through role: %v", err)
	}
	var inherited *engine.Grant
	for _, g := range grantsOf(t, ctx, um, e2e) {
		if g.InheritedFrom != nil && g.Object.Kind == customers.Kind && slices.Equal(g.Object.Path, customers.Path) {
			inherited = &g
		}
	}
	if inherited == nil || inherited.InheritedFrom == nil || *inherited.InheritedFrom != readers || inherited.Grantee != e2e {
		t.Fatalf("inherited grant: %+v", inherited)
	}
	setDefault := "SET DEFAULT ROLE 'rbac_readers'@'%' TO 'rbac_e2e'@'%'"
	if rt.variant == VariantMariaDB {
		setDefault = "SET DEFAULT ROLE 'rbac_readers' FOR 'rbac_e2e'@'%'"
	}
	if err := rbacExec(ctx, admin, setDefault); err != nil {
		t.Fatal(err)
	}
	details, err := um.DescribePrincipal(ctx, e2e)
	if err != nil || details.Principal.Kind != engine.PrincipalUser || len(details.Memberships) != 1 ||
		details.Memberships[0].Role != readers || !details.Memberships[0].Admin || details.Memberships[0].Inherit != nil || details.Memberships[0].Set != nil {
		t.Fatalf("describe user: %+v %v", details, err)
	}
	if v, _ := attributeValue(details.Principal.Attributes, "default_roles"); !strings.Contains(v, "rbac_readers") {
		t.Fatalf("default_roles attribute: %q", v)
	}
	roleDetails, err := um.DescribePrincipal(ctx, readers)
	if err != nil || roleDetails.Principal.Kind != engine.PrincipalRole {
		t.Fatalf("describe role: %+v %v", roleDetails, err)
	}
	if _, err := um.DescribePrincipal(ctx, engine.PrincipalRef{Name: "rbac_missing", Host: "%"}); engine.KindOf(err) != engine.KindNotFound {
		t.Fatalf("missing principal: %v", err)
	}
	if defaults, err := um.DefaultPrivileges(ctx, e2e); err != nil || defaults == nil || len(defaults) != 0 {
		t.Fatalf("default privileges: %v %v", defaults, err)
	}

	for _, tc := range []struct {
		name   string
		change engine.PrincipalChange
	}{
		{"drop session account", engine.PrincipalChange{Drop: &root}},
		{"lock session account", engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: root, Attributes: []engine.Attribute{{Key: "account_locked", Value: "true"}}}}},
		{"revoke global from session", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: root, Object: engine.GrantObject{Kind: engine.GrantGlobal}, Privileges: []string{"SELECT"}}}},
	} {
		plan, err := um.BuildChange(ctx, tc.change)
		if err != nil || !hasWarning(plan, engine.WarnSelfLockout) {
			t.Fatalf("%s: no self-lockout warning: %+v %v", tc.name, plan, err)
		}
	}
	plan, err := um.BuildChange(ctx, engine.PrincipalChange{Drop: &e2e})
	if err != nil || len(plan.Warnings) != 0 || plan.Fingerprint == "" {
		t.Fatalf("drop another account: %+v %v", plan, err)
	}
	if again, _ := um.BuildChange(ctx, engine.PrincipalChange{Drop: &e2e}); again.Fingerprint != plan.Fingerprint {
		t.Fatal("fingerprint must be stable")
	}
	if !strings.HasPrefix(plan.Script, "DROP USER ") {
		t.Fatalf("script: %s", plan.Script)
	}
	if plan, _ := um.BuildChange(ctx, engine.PrincipalChange{Drop: &readers}); !strings.HasPrefix(plan.Script, "DROP ROLE ") {
		t.Fatalf("script for role: %s", plan.Script)
	}

	builtIn := engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: rt.builtIn, Host: "localhost"}}
	if plan, err := um.BuildChange(ctx, builtIn); err != nil || !hasWarning(plan, engine.WarnBuiltIn) {
		t.Fatalf("built-in warning: %+v %v", plan, err)
	}
	if _, err := um.ApplyChange(ctx, builtIn); !errors.Is(err, engine.ErrBuiltIn) {
		t.Fatalf("apply on built-in: %v", err)
	}
	yes := true
	if _, err := um.BuildChange(ctx, engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: e2e, Role: readers, Granted: true, Inherit: &yes}}); engine.KindOf(err) != engine.KindInvalidConfig {
		t.Fatalf("inherit option: %v", err)
	}
	if _, err := um.BuildChange(ctx, engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: e2e, Object: customers, Privileges: []string{"SELECT; DROP"}}}); engine.KindOf(err) != engine.KindInvalidConfig {
		t.Fatalf("unknown privilege: %v", err)
	}

	rbacApply(t, ctx, um, engine.PrincipalChange{Alter: &engine.AlterPrincipal{Ref: e2e, Attributes: []engine.Attribute{
		{Key: "max_user_connections", Value: "7"}, {Key: "max_queries_per_hour", Value: "900"}, {Key: "require_ssl", Value: "false"}}}})
	altered, err := um.DescribePrincipal(ctx, e2e)
	if err != nil {
		t.Fatal(err)
	}
	for key, want := range map[string]string{"max_user_connections": "7", "max_queries_per_hour": "900", "account_locked": "false", "require_ssl": "false"} {
		if got, _ := attributeValue(altered.Principal.Attributes, key); got != want {
			t.Fatalf("attribute %s = %q, want %q", key, got, want)
		}
	}

	_, err = um.ApplyChange(ctx, engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: e2e, Kind: engine.PrincipalUser, Password: engine.NewSecret(rbacCanary)}})
	if err == nil || strings.Contains(err.Error(), rbacCanary) {
		t.Fatalf("duplicate create must fail without the password: %v", err)
	}
	var engineErr *engine.Error
	if errors.As(err, &engineErr) && engineErr.Err != nil {
		t.Fatalf("redacted error keeps its cause: %v", engineErr.Err)
	}

	assertTrickyPasswords(t, ctx, rt, um, admin)
	assertPaging(t, ctx, rt, um, admin)

	rbacApply(t, ctx, um, engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: e2e, Role: readers}})
	rbacApply(t, ctx, um, engine.PrincipalChange{Drop: &readers})
	rbacApply(t, ctx, um, engine.PrincipalChange{Drop: &e2e})
	if _, err := um.DescribePrincipal(ctx, e2e); engine.KindOf(err) != engine.KindNotFound {
		t.Fatalf("dropped user still described: %v", err)
	}
	if strings.Contains(logs.String(), rbacCanary) {
		t.Fatalf("password reached the logs: %s", logs.String())
	}
}

var trickyPasswords = []string{"p'w" + rbacCanary, `p\w` + rbacCanary, `p"w` + rbacCanary, "p%w_" + rbacCanary, "pé∂-" + rbacCanary, "p\nw" + rbacCanary, `\'` + rbacCanary}

func assertTrickyPasswords(t *testing.T, ctx context.Context, rt rbacTarget, um engine.UserManager, admin engine.Conn) {
	t.Helper()
	run := func(label string) {
		for i, pw := range trickyPasswords {
			ref := engine.PrincipalRef{Name: fmt.Sprintf("rbac_pw%d", i), Host: "%"}
			if label == "" {
				rbacApply(t, ctx, um, engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: ref, Kind: engine.PrincipalUser, Password: engine.NewSecret(pw)}})
			} else {
				rbacApply(t, ctx, um, engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: ref, Password: engine.NewSecret(pw)}})
			}
			c := rt.connect(t, ctx, ref.Name, pw)
			_ = c.Close()
		}
	}
	run("")
	if err := rbacExec(ctx, admin, "SET SESSION sql_mode = CONCAT(@@sql_mode, ',NO_BACKSLASH_ESCAPES')"); err != nil {
		t.Fatal(err)
	}
	run("no-backslash-escapes")
	if err := rbacExec(ctx, admin, "SET SESSION sql_mode = DEFAULT"); err != nil {
		t.Fatal(err)
	}
}

func assertPaging(t *testing.T, ctx context.Context, rt rbacTarget, um engine.UserManager, admin engine.Conn) {
	t.Helper()
	const total = 505
	drop := func() {
		for start := 0; start < total; start += 100 {
			var names []string
			for i := start; i < min(start+100, total); i++ {
				names = append(names, fmt.Sprintf("'rbac_p%04d'@'%%'", i))
			}
			_ = rbacExec(context.Background(), admin, "DROP USER IF EXISTS "+strings.Join(names, ", "))
		}
	}
	drop()
	t.Cleanup(drop)
	for start := 0; start < total; start += 100 {
		var names []string
		for i := start; i < min(start+100, total); i++ {
			names = append(names, fmt.Sprintf("'rbac_p%04d'@'%%'", i))
		}
		if err := rbacExec(ctx, admin, "CREATE USER "+strings.Join(names, ", ")); err != nil {
			t.Fatal(err)
		}
	}
	first, err := um.ListPrincipals(ctx, engine.ListPrincipalsQuery{Search: "RBAC_P0"})
	if err != nil || len(first.Principals) != engine.DefaultPageSize || first.NextToken == "" {
		t.Fatalf("first page: %d %q %v", len(first.Principals), first.NextToken, err)
	}
	second, err := um.ListPrincipals(ctx, engine.ListPrincipalsQuery{Search: "rbac_p0", Page: engine.PageQuery{Token: first.NextToken}})
	if err != nil || len(second.Principals) != total-engine.DefaultPageSize || second.NextToken != "" {
		t.Fatalf("second page: %d %q %v", len(second.Principals), second.NextToken, err)
	}
	if second.Principals[0].Ref.Name <= first.Principals[len(first.Principals)-1].Ref.Name {
		t.Fatal("pages overlap")
	}
}

func TestIntegrationRbacTiDBReadOnly(t *testing.T) {
	rt := rbacTarget{VariantTiDB, "TIDB", "4000", "", "root"}
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	c := rt.connect(t, ctx, "root", "")
	defer func() { _ = c.Close() }()
	um := c.(engine.UserManager)
	cleanup := func() { _ = rbacExec(context.Background(), c, "DROP ROLE IF EXISTS 'rbac_tr'") }
	cleanup()
	t.Cleanup(cleanup)
	if err := rbacExec(ctx, c, "CREATE ROLE 'rbac_tr'"); err != nil {
		t.Fatal(err)
	}
	if err := rbacExec(ctx, c, "GRANT SELECT ON test.* TO 'rbac_tr'"); err != nil {
		t.Fatal(err)
	}
	page, err := um.ListPrincipals(ctx, engine.ListPrincipalsQuery{})
	if err != nil || !slices.ContainsFunc(page.Principals, func(p engine.Principal) bool {
		return p.Ref.Name == "root" && p.IsSessionLogin && p.Kind == engine.PrincipalUser
	}) {
		t.Fatalf("list: %+v %v", page, err)
	}
	if !slices.ContainsFunc(page.Principals, func(p engine.Principal) bool { return p.Ref.Name == "rbac_tr" && p.Kind == engine.PrincipalRole }) {
		t.Fatalf("role not detected: %+v", page.Principals)
	}
	if _, err := um.DescribePrincipal(ctx, engine.PrincipalRef{Name: "root", Host: "%"}); err != nil {
		t.Fatalf("describe: %v", err)
	}
	grants := grantsOf(t, ctx, um, engine.PrincipalRef{Name: "root", Host: "%"})
	if g := findGrant(grants, engine.GrantObject{Kind: engine.GrantGlobal}); g == nil || !slices.Contains(g.Privileges, "SELECT") {
		t.Fatalf("root global grant: %+v", grants)
	}
	if g := findGrant(grantsOf(t, ctx, um, engine.PrincipalRef{Name: "rbac_tr", Host: "%"}), engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"test"}}); g == nil {
		t.Fatal("role database grant missing")
	}
	change := engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "x", Host: "%"}}
	if _, err := um.BuildChange(ctx, change); engine.KindOf(err) != engine.KindUnsupported {
		t.Fatalf("build: %v", err)
	}
	if _, err := um.ApplyChange(ctx, change); engine.KindOf(err) != engine.KindUnsupported {
		t.Fatalf("apply: %v", err)
	}
}
