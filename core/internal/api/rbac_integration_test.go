//go:build integration

package api_test

import (
	"bytes"
	"context"
	"log/slog"
	"net"
	"slices"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/test/bufconn"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/session"
)

const itRbacCanary = "it-Rbac-Canary-8k2v"

func newPostgresRbacEnv(t *testing.T, production bool) (queravuev1.RbacServiceClient, string, engine.Conn, *history.Store, *bytes.Buffer) {
	t.Helper()
	var logs bytes.Buffer
	log := slog.New(slog.NewTextHandler(&logs, &slog.HandlerOptions{Level: slog.LevelDebug}))
	eng := postgres.New(postgres.VariantPostgres)
	params := map[string]string{
		postgres.ParamHost:     envOrDefault("PG_HOST", "127.0.0.1"),
		postgres.ParamPort:     envOrDefault("PG_PORT", "5432"),
		postgres.ParamUser:     envOrDefault("PG_USER", "queravue"),
		postgres.ParamDatabase: envOrDefault("PG_DB", "queravue"),
		postgres.ParamSSLMode:  "disable",
	}
	admin, err := eng.Connect(context.Background(), engine.Config{EngineID: postgres.IDPostgres, Params: params}, engine.NewSecret(envOrDefault("PG_PASSWORD", "queravue")))
	if err != nil {
		t.Fatalf("connect postgres: %v (is `docker compose -f dev/docker-compose.yml up -d postgres` running?)", err)
	}
	mgr := session.NewManager(funcOpener(func(context.Context) (engine.Conn, engine.Descriptor, error) {
		return admin, eng.Descriptor(), nil
	}))
	t.Cleanup(mgr.Shutdown)
	sess, err := mgr.Open(context.Background(), "pg-rbac")
	if err != nil {
		t.Fatal(err)
	}
	hist, err := history.NewStore(":memory:", 200, log)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = hist.Close() })
	store := connections.NewFileStore(t.TempDir())
	if err := store.Save([]connections.Connection{{ID: "pg-rbac", Name: "PG RBAC", EngineID: postgres.IDPostgres, Production: production}}); err != nil {
		t.Fatal(err)
	}
	reg, err := engine.NewRegistry()
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(reg, store, secrets.NewMemory())

	lis := bufconn.Listen(1 << 20)
	srv := grpc.NewServer()
	queravuev1.RegisterRbacServiceServer(srv, api.NewRbacService(mgr, conns, hist, log))
	go func() { _ = srv.Serve(lis) }()
	t.Cleanup(srv.Stop)

	cc, err := grpc.NewClient("passthrough:///bufnet",
		grpc.WithContextDialer(func(context.Context, string) (net.Conn, error) { return lis.Dial() }),
		grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = cc.Close() })
	return queravuev1.NewRbacServiceClient(cc), sess.ID, admin, hist, &logs
}

func pgExec(t *testing.T, ctx context.Context, c engine.Conn, sql string) error {
	t.Helper()
	_, err := c.(engine.Executor).Execute(ctx, engine.Statement{SQL: sql}, nilSink{})
	return err
}

func previewAndApply(t *testing.T, ctx context.Context, client queravuev1.RbacServiceClient, sessID string, change *queravuev1.RbacChange, confirmed bool) string {
	t.Helper()
	prev, err := client.PreviewChange(ctx, &queravuev1.PreviewChangeRequest{SessionId: sessID, Change: change})
	if err != nil || prev.GetError() != nil {
		t.Fatalf("preview: %+v err=%v", prev, err)
	}
	if strings.Contains(prev.GetScript(), itRbacCanary) {
		t.Fatalf("preview leaked password: %s", prev.GetScript())
	}
	applied, err := client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: sessID, PreviewToken: prev.GetPreviewToken(), Change: change, Confirmed: confirmed,
	})
	if err != nil || applied.GetError() != nil {
		t.Fatalf("apply %q: %+v err=%v", prev.GetScript(), applied, err)
	}
	return applied.GetScript()
}

func TestIntegrationRbacServicePostgres(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()

	client, sessID, admin, hist, logs := newPostgresRbacEnv(t, false)
	dbName := envOrDefault("PG_DB", "queravue")
	adminUser := envOrDefault("PG_USER", "queravue")
	const schemaName = "rbac_svc_it"
	const testUser = "rbac_svc_e2e"
	cleanup := func() {
		bg := context.Background()
		_ = pgExec(t, bg, admin, "DROP SCHEMA IF EXISTS "+schemaName+" CASCADE")
		_ = pgExec(t, bg, admin, "DROP ROLE IF EXISTS "+testUser)
		_ = pgExec(t, bg, admin, "DROP ROLE IF EXISTS rbac_svc_stale")
	}
	cleanup()
	t.Cleanup(cleanup)

	for _, stmt := range []string{
		"CREATE SCHEMA " + schemaName,
		"CREATE TABLE " + schemaName + ".orders (id int)",
		"INSERT INTO " + schemaName + ".orders VALUES (1)",
	} {
		if err := pgExec(t, ctx, admin, stmt); err != nil {
			t.Fatal(err)
		}
	}

	createChange := &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_CreatePrincipal{
		CreatePrincipal: &queravuev1.CreatePrincipal{
			Ref:      &queravuev1.PrincipalRef{Name: testUser},
			Kind:     queravuev1.PrincipalKind_PRINCIPAL_KIND_USER,
			Password: itRbacCanary,
		},
	}}
	prev, err := client.PreviewChange(ctx, &queravuev1.PreviewChangeRequest{SessionId: sessID, Change: createChange})
	if err != nil || prev.GetError() != nil {
		t.Fatalf("preview create: %+v err=%v", prev, err)
	}
	if !strings.Contains(prev.GetScript(), "********") || strings.Contains(prev.GetScript(), itRbacCanary) {
		t.Fatalf("preview create script = %q", prev.GetScript())
	}
	applied, err := client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: sessID, PreviewToken: prev.GetPreviewToken(), Change: createChange,
	})
	if err != nil || applied.GetError() != nil {
		t.Fatalf("apply create: %+v err=%v", applied, err)
	}

	schemaObj := &queravuev1.GrantObject{Kind: queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_SCHEMA, Path: []string{schemaName}}
	ordersObj := &queravuev1.GrantObject{Kind: queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_TABLE, Path: []string{schemaName, "orders"}}
	previewAndApply(t, ctx, client, sessID, &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_Grant{
		Grant: &queravuev1.GrantPrivileges{Grantee: &queravuev1.PrincipalRef{Name: testUser}, Object: schemaObj, Privileges: []string{"USAGE"}},
	}}, false)
	previewAndApply(t, ctx, client, sessID, &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_Grant{
		Grant: &queravuev1.GrantPrivileges{Grantee: &queravuev1.PrincipalRef{Name: testUser}, Object: ordersObj, Privileges: []string{"SELECT"}},
	}}, false)

	userConn, err := postgres.New(postgres.VariantPostgres).Connect(ctx, engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
		postgres.ParamHost:     envOrDefault("PG_HOST", "127.0.0.1"),
		postgres.ParamPort:     envOrDefault("PG_PORT", "5432"),
		postgres.ParamUser:     testUser,
		postgres.ParamDatabase: dbName,
		postgres.ParamSSLMode:  "disable",
	}}, engine.NewSecret(itRbacCanary))
	if err != nil {
		t.Fatalf("login as %s: %v", testUser, err)
	}
	defer func() { _ = userConn.Close() }()

	if err := pgExec(t, ctx, userConn, "SELECT id FROM "+schemaName+".orders"); err != nil {
		t.Fatalf("read after SELECT grant failed: %v", err)
	}
	if err := pgExec(t, ctx, userConn, "INSERT INTO "+schemaName+".orders VALUES (2)"); err == nil {
		t.Fatal("write must be refused with only SELECT grant")
	}

	previewAndApply(t, ctx, client, sessID, &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_Revoke{
		Revoke: &queravuev1.RevokePrivileges{Grantee: &queravuev1.PrincipalRef{Name: testUser}, Object: ordersObj, Privileges: []string{"SELECT"}},
	}}, false)
	if err := pgExec(t, ctx, userConn, "SELECT id FROM "+schemaName+".orders"); err == nil {
		t.Fatal("read must fail after SELECT revoke")
	}

	selfLockChange := &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_Revoke{
		Revoke: &queravuev1.RevokePrivileges{
			Grantee:    &queravuev1.PrincipalRef{Name: adminUser},
			Object:     &queravuev1.GrantObject{Kind: queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_DATABASE, Path: []string{dbName}},
			Privileges: []string{"CONNECT"},
		},
	}}
	lockPrev, err := client.PreviewChange(ctx, &queravuev1.PreviewChangeRequest{SessionId: sessID, Change: selfLockChange})
	if err != nil || lockPrev.GetError() != nil {
		t.Fatalf("self-lockout preview: %+v err=%v", lockPrev, err)
	}
	if !slices.ContainsFunc(lockPrev.GetWarnings(), func(w *queravuev1.RbacWarning) bool {
		return w.GetKind() == queravuev1.RbacWarningKind_RBAC_WARNING_KIND_SELF_LOCKOUT
	}) {
		t.Fatalf("expected self-lockout warning, got %+v", lockPrev.GetWarnings())
	}
	lockApply, err := client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: sessID, PreviewToken: lockPrev.GetPreviewToken(), Change: selfLockChange,
	})
	if err != nil || lockApply.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_SELF_LOCKOUT_CONFIRMATION_REQUIRED {
		t.Fatalf("self-lockout apply = %+v err=%v", lockApply, err)
	}

	if err := pgExec(t, ctx, admin, "CREATE ROLE rbac_svc_stale"); err != nil {
		t.Fatal(err)
	}
	alterStale := &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_AlterPrincipal{
		AlterPrincipal: &queravuev1.AlterPrincipal{
			Ref:        &queravuev1.PrincipalRef{Name: "rbac_svc_stale"},
			Attributes: []*queravuev1.PrincipalAttribute{{Key: "connection_limit", Value: "10"}},
		},
	}}
	stalePrev, err := client.PreviewChange(ctx, &queravuev1.PreviewChangeRequest{SessionId: sessID, Change: alterStale})
	if err != nil || stalePrev.GetError() != nil {
		t.Fatalf("stale preview: %+v err=%v", stalePrev, err)
	}
	if err := pgExec(t, ctx, admin, "ALTER ROLE rbac_svc_stale CONNECTION LIMIT 3"); err != nil {
		t.Fatal(err)
	}
	staleApply, err := client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: sessID, PreviewToken: stalePrev.GetPreviewToken(), Change: alterStale,
	})
	if err != nil || staleApply.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_PREVIEW_STALE {
		t.Fatalf("stale apply = %+v err=%v", staleApply, err)
	}

	previewAndApply(t, ctx, client, sessID, &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_Revoke{
		Revoke: &queravuev1.RevokePrivileges{Grantee: &queravuev1.PrincipalRef{Name: testUser}, Object: schemaObj, Privileges: []string{"USAGE"}},
	}}, false)
	previewAndApply(t, ctx, client, sessID, &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_DropPrincipal{
		DropPrincipal: &queravuev1.DropPrincipal{Ref: &queravuev1.PrincipalRef{Name: testUser}},
	}}, false)

	entries, _, err := hist.List(ctx, "", "", 50, 0)
	if err != nil || len(entries) == 0 {
		t.Fatalf("history: %v len=%d", err, len(entries))
	}
	for _, e := range entries {
		if e.Source != "rbac" {
			t.Errorf("history source = %q, want rbac", e.Source)
		}
		if strings.Contains(e.QueryText, itRbacCanary) || strings.Contains(e.Error, itRbacCanary) {
			t.Fatalf("history leaked password: %+v", e)
		}
	}
	if strings.Contains(logs.String(), itRbacCanary) {
		t.Fatalf("logs leaked password: %s", logs.String())
	}
}

func TestIntegrationRbacServicePostgresProduction(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	client, sessID, admin, _, _ := newPostgresRbacEnv(t, true)
	const roleName = "rbac_svc_prod_role"
	t.Cleanup(func() { _ = pgExec(t, context.Background(), admin, "DROP ROLE IF EXISTS "+roleName) })
	_ = pgExec(t, ctx, admin, "DROP ROLE IF EXISTS "+roleName)

	createChange := &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_CreatePrincipal{
		CreatePrincipal: &queravuev1.CreatePrincipal{
			Ref:  &queravuev1.PrincipalRef{Name: roleName},
			Kind: queravuev1.PrincipalKind_PRINCIPAL_KIND_ROLE,
		},
	}}
	prev, err := client.PreviewChange(ctx, &queravuev1.PreviewChangeRequest{SessionId: sessID, Change: createChange})
	if err != nil || prev.GetError() != nil {
		t.Fatalf("preview: %+v err=%v", prev, err)
	}
	if !slices.ContainsFunc(prev.GetWarnings(), func(w *queravuev1.RbacWarning) bool {
		return w.GetKind() == queravuev1.RbacWarningKind_RBAC_WARNING_KIND_PRODUCTION
	}) {
		t.Fatalf("expected production warning, got %+v", prev.GetWarnings())
	}
	unconfirmed, err := client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: sessID, PreviewToken: prev.GetPreviewToken(), Change: createChange,
	})
	if err != nil || unconfirmed.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Fatalf("expected CONFIRMATION_REQUIRED, got %+v err=%v", unconfirmed, err)
	}
	confirmed, err := client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: sessID, PreviewToken: prev.GetPreviewToken(), Change: createChange, Confirmed: true,
	})
	if err != nil || confirmed.GetError() != nil {
		t.Fatalf("confirmed apply: %+v err=%v", confirmed, err)
	}
	previewAndApply(t, ctx, client, sessID, &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_DropPrincipal{
		DropPrincipal: &queravuev1.DropPrincipal{Ref: &queravuev1.PrincipalRef{Name: roleName}},
	}}, true)
}
