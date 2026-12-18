//go:build integration

package mongo

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"os/exec"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/event"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const mongoRbacCanary = "canary-Mongo-Pw-9f3x"

// dev/docker-compose.yml runs mongo without --auth, so this test launches a
// temporary --auth container from the same image unless MONGO_AUTH_URI is set.
func startAuthMongo(t *testing.T) (uri string, db string) {
	t.Helper()
	if envURI := os.Getenv("MONGO_AUTH_URI"); envURI != "" {
		return envURI, env("MONGO_AUTH_DB", "queravue")
	}
	image := env("MONGO_IMAGE", "mongo:8.0.34")
	name := fmt.Sprintf("qv-rbac-mongo-%d", time.Now().UnixNano())
	run := exec.Command("docker", "run", "--rm", "-d", "--name", name,
		"-p", "127.0.0.1::27017",
		"-e", "MONGO_INITDB_ROOT_USERNAME=rootadmin",
		"-e", "MONGO_INITDB_ROOT_PASSWORD=root-dev-pass",
		image, "--auth", "--bind_ip_all",
	)
	out, err := run.CombinedOutput()
	if err != nil {
		t.Fatalf("start auth mongo container: %v: %s", err, string(out))
	}
	t.Cleanup(func() {
		_ = exec.Command("docker", "rm", "-f", name).Run()
	})
	portOut, err := exec.Command("docker", "port", name, "27017/tcp").Output()
	if err != nil {
		t.Fatalf("read mapped port: %v", err)
	}
	addr := strings.TrimSpace(strings.Split(string(portOut), "\n")[0])
	if addr == "" {
		t.Fatalf("empty mapped port for %s", name)
	}
	uri = fmt.Sprintf("mongodb://rootadmin:root-dev-pass@%s/admin?directConnection=true", addr)
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	for {
		c, err := New(VariantMongoDB).Connect(ctx, mustParseConfig(t, uri), engine.NewSecret("root-dev-pass"))
		if err == nil {
			_ = c.Close()
			return uri, "queravue"
		}
		if ctx.Err() != nil {
			t.Fatalf("auth mongo did not become ready: %v", err)
		}
		time.Sleep(500 * time.Millisecond)
	}
}

func mustParseConfig(t *testing.T, uri string) engine.Config {
	t.Helper()
	cfg, _, err := New(VariantMongoDB).ParseURI(uri)
	if err != nil {
		t.Fatalf("parse uri: %v", err)
	}
	return cfg
}

func connectURI(t *testing.T, uri string, v Variant) *Conn {
	t.Helper()
	e := New(v)
	cfg, sec, err := e.ParseURI(uri)
	if err != nil {
		t.Fatalf("parse uri: %v", err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	c, err := e.Connect(ctx, cfg, sec)
	if err != nil {
		t.Fatalf("connect: %v", err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c.(*Conn)
}

func rbacApplyMongo(ctx context.Context, t *testing.T, um engine.UserManager, change engine.PrincipalChange) engine.ChangePlan {
	t.Helper()
	plan, err := um.BuildChange(ctx, change)
	if err != nil {
		t.Fatalf("build: %v", err)
	}
	if strings.Contains(plan.Script, mongoRbacCanary) {
		t.Fatalf("preview leaks password: %s", plan.Script)
	}
	applied, err := um.ApplyChange(ctx, change)
	if err != nil {
		t.Fatalf("apply %s: %v", plan.Script, err)
	}
	return applied
}

func TestIntegrationRbacMongo(t *testing.T) {
	var logs bytes.Buffer
	prev := slog.Default()
	slog.SetDefault(slog.New(slog.NewTextHandler(&logs, &slog.HandlerOptions{Level: slog.LevelDebug})))
	t.Cleanup(func() { slog.SetDefault(prev) })

	uri, db := startAuthMongo(t)
	admin := connectURI(t, uri, VariantMongoDB)
	if !engine.Provides(admin, engine.CapUserManager) {
		t.Fatal("mongo conn must provide CapUserManager")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()

	// Seed a collection so db exists and find/insert checks exercise real data.
	if _, err := admin.Insert(ctx, db, "orders", []engine.Document{`{"_id":{"$numberInt":"1"},"item":"book"}`}, engine.WriteOptions{}); err != nil {
		t.Fatalf("seed insert: %v", err)
	}

	assertAllBuiltinActionsKnown(ctx, t, admin)

	userRef := engine.PrincipalRef{Database: db, Name: "rbac_e2e"}
	roleRef := engine.PrincipalRef{Database: db, Name: "rbac_orders_reader"}
	t.Cleanup(func() {
		bg, cxl := context.WithTimeout(context.Background(), 30*time.Second)
		defer cxl()
		_, _ = admin.ApplyChange(bg, engine.PrincipalChange{Drop: &userRef})
		_, _ = admin.ApplyChange(bg, engine.PrincipalChange{Drop: &roleRef})
	})

	// List includes seeded root user (marked session login) and built-in roles.
	page, err := admin.ListPrincipals(ctx, engine.ListPrincipalsQuery{})
	if err != nil {
		t.Fatalf("list principals: %v", err)
	}
	if !slices.ContainsFunc(page.Principals, func(p engine.Principal) bool {
		return p.Ref.Database == "admin" && p.Ref.Name == "rootadmin" && p.IsSessionLogin && !p.BuiltIn
	}) {
		t.Fatalf("session login missing from list: %+v", page.Principals)
	}
	if !slices.ContainsFunc(page.Principals, func(p engine.Principal) bool {
		return p.Kind == engine.PrincipalRole && p.BuiltIn && p.Ref.Name == "read" && p.Ref.Database == db
	}) {
		t.Fatalf("built-in read role missing from list")
	}

	// Built-in role edits are refused with ErrBuiltIn.
	builtInDrop := engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: db, Name: "read"}}
	plan, err := admin.BuildChange(ctx, builtInDrop)
	if err != nil || !slices.ContainsFunc(plan.Warnings, func(w engine.ChangeWarning) bool { return w.Kind == engine.WarnBuiltIn }) {
		t.Fatalf("built-in warning missing: %+v %v", plan, err)
	}
	if _, err := admin.ApplyChange(ctx, builtInDrop); !errors.Is(err, engine.ErrBuiltIn) {
		t.Fatalf("apply on built-in: %v", err)
	}

	// Attach a CommandMonitor on a separate Conn to prove driver redacts createUser/updateUser.
	monitored, getEvents := newMonitoredConn(t, uri)
	createPlan := rbacApplyMongo(ctx, t, monitored, engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: userRef, Kind: engine.PrincipalUser, Password: engine.NewSecret(mongoRbacCanary),
	}})
	if !strings.Contains(createPlan.Script, `"pwd":"********"`) {
		t.Fatalf("create preview missing mask: %s", createPlan.Script)
	}
	for _, ev := range getEvents() {
		if strings.Contains(ev, mongoRbacCanary) {
			t.Fatalf("command monitor exposed password: %s", ev)
		}
	}

	// Duplicate create error must drop its cause and redact the password.
	_, err = admin.ApplyChange(ctx, engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: userRef, Kind: engine.PrincipalUser, Password: engine.NewSecret(mongoRbacCanary),
	}})
	if err == nil || strings.Contains(err.Error(), mongoRbacCanary) {
		t.Fatalf("duplicate create err = %v", err)
	}
	var ee *engine.Error
	if errors.As(err, &ee) && ee.Err != nil {
		t.Fatalf("redacted error kept cause: %v", ee.Err)
	}

	// Grant built-in read role on the seeded database and verify real SCRAM login.
	rbacApplyMongo(ctx, t, admin, engine.PrincipalChange{SetMembership: &engine.SetMembership{
		Member: userRef, Role: engine.PrincipalRef{Database: db, Name: "read"}, Granted: true,
	}})
	host := strings.Split(strings.Split(uri, "@")[1], "/")[0]
	userURI := fmt.Sprintf("mongodb://%s:%s@%s/%s?authSource=%s&directConnection=true", userRef.Name, mongoRbacCanary, host, db, db)
	userConn := connectURI(t, userURI, VariantMongoDB)

	sink := &collect{keep: 10}
	if err := userConn.Find(ctx, engine.FindOptions{Database: db, Collection: "orders"}, sink); err != nil || sink.n != 1 {
		t.Fatalf("rbac_e2e find after grant = %d, %v", sink.n, err)
	}
	if _, err := userConn.Insert(ctx, db, "orders", []engine.Document{`{"_id":{"$numberInt":"2"}}`}, engine.WriteOptions{}); engine.KindOf(err) != engine.KindAuth {
		t.Fatalf("rbac_e2e insert should be unauthorized, got %v", err)
	}

	// Revoke read role: find must now fail with unauthorized.
	rbacApplyMongo(ctx, t, admin, engine.PrincipalChange{SetMembership: &engine.SetMembership{
		Member: userRef, Role: engine.PrincipalRef{Database: db, Name: "read"}, Granted: false,
	}})
	if err := userConn.Find(ctx, engine.FindOptions{Database: db, Collection: "orders"}, &collect{keep: 10}); engine.KindOf(err) != engine.KindAuth {
		t.Fatalf("rbac_e2e find after revoke should be unauthorized, got %v", err)
	}

	// Custom role path: createRole -> grantPrivilegesToRole -> grantRolesToUser -> verify InheritedFrom -> revokePrivilegesFromRole.
	orders := engine.GrantObject{Kind: engine.GrantCollection, Path: []string{db, "orders"}}
	rbacApplyMongo(ctx, t, admin, engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: roleRef, Kind: engine.PrincipalRole}})
	grantPlan := rbacApplyMongo(ctx, t, admin, engine.PrincipalChange{Grant: &engine.GrantPrivileges{
		Grantee: roleRef, Object: orders, Privileges: []string{"find"},
	}})
	rbacApplyMongo(ctx, t, admin, engine.PrincipalChange{SetMembership: &engine.SetMembership{
		Member: userRef, Role: roleRef, Granted: true,
	}})
	grants, err := admin.ListGrants(ctx, engine.GrantScope{Principal: &userRef}, engine.PageQuery{})
	if err != nil {
		t.Fatalf("list user grants: %v", err)
	}
	if !slices.ContainsFunc(grants.Grants, func(g engine.Grant) bool {
		return g.Object.Kind == engine.GrantCollection && slices.Equal(g.Object.Path, orders.Path) &&
			slices.Contains(g.Privileges, "find") && g.InheritedFrom != nil && *g.InheritedFrom == roleRef
	}) {
		t.Fatalf("expected inherited grant from %+v, got %+v", roleRef, grants.Grants)
	}
	onObj, err := admin.ListGrants(ctx, engine.GrantScope{Object: &orders}, engine.PageQuery{})
	if err != nil || !slices.ContainsFunc(onObj.Grants, func(g engine.Grant) bool {
		return g.Grantee == roleRef && g.InheritedFrom == nil
	}) {
		t.Fatalf("list object grants missing direct role grant: %+v %v", onObj.Grants, err)
	}
	// Fingerprint changes after role privileges change.
	revokePlan := rbacApplyMongo(ctx, t, admin, engine.PrincipalChange{Revoke: &engine.RevokePrivileges{
		Grantee: roleRef, Object: orders, Privileges: []string{"find"},
	}})
	if revokePlan.Fingerprint == grantPlan.Fingerprint {
		t.Fatalf("fingerprint did not change after privilege grant: before=%s withGrant=%s", grantPlan.Fingerprint, revokePlan.Fingerprint)
	}
	afterPlan, err := admin.BuildChange(ctx, engine.PrincipalChange{Grant: &engine.GrantPrivileges{
		Grantee: roleRef, Object: orders, Privileges: []string{"find"},
	}})
	if err != nil || afterPlan.Fingerprint != grantPlan.Fingerprint {
		t.Fatalf("fingerprint mismatch after restoring empty role: before=%s after=%s err=%v", grantPlan.Fingerprint, afterPlan.Fingerprint, err)
	}
	afterGrants, err := admin.ListGrants(ctx, engine.GrantScope{Principal: &userRef}, engine.PageQuery{})
	if err != nil || slices.ContainsFunc(afterGrants.Grants, func(g engine.Grant) bool {
		return g.InheritedFrom != nil && *g.InheritedFrom == roleRef
	}) {
		t.Fatalf("expected grant removed after revoke: %+v %v", afterGrants.Grants, err)
	}
	if defs, err := admin.DefaultPrivileges(ctx, userRef); err != nil || len(defs) != 0 {
		t.Fatalf("default privileges = %+v %v", defs, err)
	}

	// Self-lockout warning on dropping the session user and changing its password.
	for _, ch := range []engine.PrincipalChange{
		{Drop: &engine.PrincipalRef{Database: "admin", Name: "rootadmin"}},
		{SetPassword: &engine.SetPassword{Ref: engine.PrincipalRef{Database: "admin", Name: "rootadmin"}, Password: engine.NewSecret("unused-pw")}},
	} {
		p, err := admin.BuildChange(ctx, ch)
		if err != nil || !slices.ContainsFunc(p.Warnings, func(w engine.ChangeWarning) bool { return w.Kind == engine.WarnSelfLockout }) {
			t.Fatalf("expected self-lockout warning for %s: %+v %v", p.Script, p.Warnings, err)
		}
	}

	// Update password via monitored conn and verify redaction.
	pwPlan := rbacApplyMongo(ctx, t, monitored, engine.PrincipalChange{SetPassword: &engine.SetPassword{
		Ref: userRef, Password: engine.NewSecret(mongoRbacCanary + "-2"),
	}})
	if !strings.Contains(pwPlan.Script, `"pwd":"********"`) {
		t.Fatalf("setPassword preview missing mask: %s", pwPlan.Script)
	}
	for _, ev := range getEvents() {
		if strings.Contains(ev, mongoRbacCanary) {
			t.Fatalf("command monitor exposed updated password: %s", ev)
		}
	}

	// Drop user and role.
	rbacApplyMongo(ctx, t, admin, engine.PrincipalChange{Drop: &userRef})
	rbacApplyMongo(ctx, t, admin, engine.PrincipalChange{Drop: &roleRef})
	if strings.Contains(logs.String(), mongoRbacCanary) {
		t.Fatalf("password reached slog output: %s", logs.String())
	}
}

func TestIntegrationRbacMongoPaging(t *testing.T) {
	uri, db := startAuthMongo(t)
	admin := connectURI(t, uri, VariantMongoDB)
	cl, err := admin.live("paging seed")
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()
	const count = 505
	t.Cleanup(func() {
		bg, cxl := context.WithTimeout(context.Background(), 60*time.Second)
		defer cxl()
		for i := range count {
			_ = cl.Database(db).RunCommand(bg, bson.D{{Key: "dropUser", Value: fmt.Sprintf("rbac_page_%04d", i)}}).Err()
		}
	})
	for i := range count {
		if err := cl.Database(db).RunCommand(ctx, bson.D{
			{Key: "createUser", Value: fmt.Sprintf("rbac_page_%04d", i)},
			{Key: "pwd", Value: "page-test-pw"},
			{Key: "roles", Value: bson.A{}},
		}).Err(); err != nil {
			t.Fatalf("create page user %d: %v", i, err)
		}
	}
	p1, err := admin.ListPrincipals(ctx, engine.ListPrincipalsQuery{Search: "rbac_page_", Page: engine.PageQuery{Size: 500}})
	if err != nil || len(p1.Principals) != 500 || p1.NextToken == "" {
		t.Fatalf("page 1 = len %d next %q err %v", len(p1.Principals), p1.NextToken, err)
	}
	p2, err := admin.ListPrincipals(ctx, engine.ListPrincipalsQuery{Search: "rbac_page_", Page: engine.PageQuery{Size: 500, Token: p1.NextToken}})
	if err != nil || len(p2.Principals) != 5 || p2.NextToken != "" {
		t.Fatalf("page 2 = len %d next %q err %v", len(p2.Principals), p2.NextToken, err)
	}
	seen := map[string]bool{}
	for _, p := range append(p1.Principals, p2.Principals...) {
		if seen[p.Ref.Name] {
			t.Fatalf("duplicate user across pages: %s", p.Ref.Name)
		}
		seen[p.Ref.Name] = true
	}
}

func TestIntegrationRbacDocumentDBReadOnly(t *testing.T) {
	uri := os.Getenv("QV_DOCDB_URI")
	if uri == "" {
		t.Skip("QV_DOCDB_URI not set")
	}
	c := connectURI(t, uri, VariantDocumentDB)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	page, err := c.ListPrincipals(ctx, engine.ListPrincipalsQuery{})
	if err != nil {
		t.Fatalf("documentdb list principals: %v", err)
	}
	t.Logf("documentdb principals: %d", len(page.Principals))
	var sessionUser engine.PrincipalRef
	for _, p := range page.Principals {
		if p.IsSessionLogin {
			sessionUser = p.Ref
			break
		}
	}
	if sessionUser.Name == "" {
		t.Fatalf("documentdb session login missing from %+v", page.Principals)
	}
	details, err := c.DescribePrincipal(ctx, sessionUser)
	if err != nil || details.Principal.Ref != sessionUser {
		t.Fatalf("documentdb describe principal: %+v, %v", details, err)
	}
	grants, err := c.ListGrants(ctx, engine.GrantScope{Principal: &sessionUser}, engine.PageQuery{})
	if err != nil || len(grants.Grants) == 0 {
		t.Fatalf("documentdb list grants: %+v, %v", grants, err)
	}
	t.Logf("documentdb session user %s.%s grants: %d", sessionUser.Database, sessionUser.Name, len(grants.Grants))
	change := engine.PrincipalChange{Drop: &engine.PrincipalRef{Database: "admin", Name: "x"}}
	if _, err := c.BuildChange(ctx, change); engine.KindOf(err) != engine.KindUnsupported {
		t.Fatalf("documentdb BuildChange = %v, want unsupported", err)
	}
	if _, err := c.ApplyChange(ctx, change); engine.KindOf(err) != engine.KindUnsupported {
		t.Fatalf("documentdb ApplyChange = %v, want unsupported", err)
	}
}

func newMonitoredConn(t *testing.T, uri string) (*Conn, func() []string) {
	t.Helper()
	var mu sync.Mutex
	var events []string
	mon := &event.CommandMonitor{
		Started: func(_ context.Context, ev *event.CommandStartedEvent) {
			if ev.CommandName == "createUser" || ev.CommandName == "updateUser" {
				mu.Lock()
				events = append(events, ev.Command.String())
				mu.Unlock()
			}
		},
	}
	cl, err := mongo.Connect(options.Client().ApplyURI(uri).SetMonitor(mon))
	if err != nil {
		t.Fatalf("monitored connect: %v", err)
	}
	t.Cleanup(func() { _ = cl.Disconnect(context.Background()) })
	c := &Conn{variant: VariantMongoDB, id: ID, client: cl}
	return c, func() []string {
		mu.Lock()
		defer mu.Unlock()
		return slices.Clone(events)
	}
}

func assertAllBuiltinActionsKnown(ctx context.Context, t *testing.T, c *Conn) {
	t.Helper()
	cl, err := c.live("check actions")
	if err != nil {
		t.Fatal(err)
	}
	raw, err := cl.Database("admin").RunCommand(ctx, bson.D{
		{Key: "rolesInfo", Value: 1},
		{Key: "showBuiltinRoles", Value: true},
		{Key: "showPrivileges", Value: true},
	}).Raw()
	if err != nil {
		t.Fatal(err)
	}
	var missing []string
	seen := map[string]bool{}
	for _, r := range rawArrayDocs(raw, "roles") {
		for _, pe := range decodePrivileges(r, "privileges") {
			for _, a := range pe.actions {
				if !knownPrivilegeActions[a] && !seen[a] {
					seen[a] = true
					missing = append(missing, a)
				}
			}
		}
	}
	if len(missing) > 0 {
		slices.Sort(missing)
		t.Fatalf("built-in MongoDB role actions missing from knownPrivilegeActions: %v", missing)
	}
}
