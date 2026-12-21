package api_test

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/status"
	"google.golang.org/grpc/test/bufconn"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/session"
)

type fakePlainConn struct{}

func (fakePlainConn) Ping(context.Context) error { return nil }
func (fakePlainConn) ServerInfo(context.Context) (engine.ServerInfo, error) {
	return engine.ServerInfo{}, nil
}
func (fakePlainConn) Close() error { return nil }

type fakeRbacConn struct {
	fakePlainConn
	listPage      engine.PrincipalPage
	listErr       error
	lastListQ     engine.ListPrincipalsQuery
	details       engine.PrincipalDetails
	describeErr   error
	grantsPage    engine.GrantPage
	grantsErr     error
	lastScope     engine.GrantScope
	lastGrantPage engine.PageQuery
	plan          engine.ChangePlan
	buildErr      error
	applyPlan     engine.ChangePlan
	applyErr      error
	lastChange    engine.PrincipalChange
	applyCalls    int
	panicMsg      string
}

func (f *fakeRbacConn) ListPrincipals(_ context.Context, q engine.ListPrincipalsQuery) (engine.PrincipalPage, error) {
	if f.panicMsg != "" {
		panic(f.panicMsg)
	}
	f.lastListQ = q
	return f.listPage, f.listErr
}

func (f *fakeRbacConn) DescribePrincipal(context.Context, engine.PrincipalRef) (engine.PrincipalDetails, error) {
	return f.details, f.describeErr
}

func (f *fakeRbacConn) ListGrants(_ context.Context, scope engine.GrantScope, page engine.PageQuery) (engine.GrantPage, error) {
	f.lastScope = scope
	f.lastGrantPage = page
	return f.grantsPage, f.grantsErr
}

func (f *fakeRbacConn) DefaultPrivileges(context.Context, engine.PrincipalRef) ([]engine.DefaultPrivilege, error) {
	return nil, nil
}

func (f *fakeRbacConn) BuildChange(_ context.Context, change engine.PrincipalChange) (engine.ChangePlan, error) {
	f.lastChange = change
	return f.plan, f.buildErr
}

func (f *fakeRbacConn) ApplyChange(_ context.Context, change engine.PrincipalChange) (engine.ChangePlan, error) {
	f.applyCalls++
	f.lastChange = change
	return f.applyPlan, f.applyErr
}

type rbacEnv struct {
	client  queravuev1.RbacServiceClient
	sessID  string
	conn    *fakeRbacConn
	history *history.Store
	logs    *bytes.Buffer
}

func newRbacEnv(t *testing.T, conn engine.Conn, production bool) *rbacEnv {
	t.Helper()
	var logs bytes.Buffer
	log := slog.New(slog.NewTextHandler(&logs, &slog.HandlerOptions{Level: slog.LevelDebug}))
	mgr := session.NewManager(fakeOpener{conn: conn})
	t.Cleanup(mgr.Shutdown)
	sess, err := mgr.Open(context.Background(), "conn-1")
	if err != nil {
		t.Fatal(err)
	}
	hist, err := history.NewStore(":memory:", 100, log)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = hist.Close() })
	store := connections.NewFileStore(t.TempDir())
	if err := store.Save([]connections.Connection{{ID: "conn-1", Name: "Test", EngineID: "postgres", Production: production}}); err != nil {
		t.Fatal(err)
	}
	reg, err := engine.NewRegistry()
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(reg, store, secrets.NewMemory())

	lis := bufconn.Listen(1 << 20)
	srv := grpc.NewServer(grpc.UnaryInterceptor(func(ctx context.Context, req any, _ *grpc.UnaryServerInfo, handler grpc.UnaryHandler) (res any, err error) {
		defer func() {
			if r := recover(); r != nil {
				crashreport.Record("rbac panic test", r)
				err = status.Error(codes.Internal, "internal error")
			}
		}()
		return handler(ctx, req)
	}))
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

	rc, _ := conn.(*fakeRbacConn)
	return &rbacEnv{
		client:  queravuev1.NewRbacServiceClient(cc),
		sessID:  sess.ID,
		conn:    rc,
		history: hist,
		logs:    &logs,
	}
}

func TestRbacServiceIsUnsupported(t *testing.T) {
	env := newRbacEnv(t, fakePlainConn{}, false)
	ctx := context.Background()
	list, err := env.client.ListPrincipals(ctx, &queravuev1.ListPrincipalsRequest{SessionId: env.sessID})
	if err != nil || list.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED {
		t.Errorf("list = %+v, err = %v", list, err)
	}
	desc, err := env.client.DescribePrincipal(ctx, &queravuev1.DescribePrincipalRequest{SessionId: env.sessID})
	if err != nil || desc.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED {
		t.Errorf("describe = %+v, err = %v", desc, err)
	}
	grants, err := env.client.ListGrants(ctx, &queravuev1.ListGrantsRequest{SessionId: env.sessID})
	if err != nil || grants.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED {
		t.Errorf("grants = %+v, err = %v", grants, err)
	}
	prev, err := env.client.PreviewChange(ctx, &queravuev1.PreviewChangeRequest{SessionId: env.sessID})
	if err != nil || prev.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED {
		t.Errorf("preview = %+v, err = %v", prev, err)
	}
	apply, err := env.client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{SessionId: env.sessID})
	if err != nil || apply.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED {
		t.Errorf("apply = %+v, err = %v", apply, err)
	}
	if _, err := env.client.ListPrincipals(ctx, &queravuev1.ListPrincipalsRequest{SessionId: "missing"}); status.Code(err) != codes.NotFound {
		t.Errorf("missing session code = %v, want NotFound", status.Code(err))
	}

	nilSvc := api.NewRbacService(nil, nil, nil, nil)
	resp, err := nilSvc.ListPrincipals(ctx, &queravuev1.ListPrincipalsRequest{})
	if err != nil || resp.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED {
		t.Errorf("nil sessions = %+v, err = %v", resp, err)
	}
}

func TestRbacServiceHappyPathsPagingAndMappings(t *testing.T) {
	inherit := true
	setOpt := false
	roleRef := engine.PrincipalRef{Name: "readers"}
	conn := &fakeRbacConn{
		listPage: engine.PrincipalPage{
			Principals: []engine.Principal{{
				Ref:            engine.PrincipalRef{Name: "alice", Host: "%", Database: "app"},
				Kind:           engine.PrincipalUser,
				IsSessionLogin: true,
				Attributes:     []engine.Attribute{{Key: "login", Value: "true"}},
			}},
			NextToken: "tok-2",
		},
		details: engine.PrincipalDetails{
			Principal:   engine.Principal{Ref: engine.PrincipalRef{Name: "alice"}, Kind: engine.PrincipalUser},
			Memberships: []engine.Membership{{Role: roleRef, Admin: true, Inherit: &inherit, Set: &setOpt}},
		},
		grantsPage: engine.GrantPage{
			Grants: []engine.Grant{{
				Grantee:       engine.PrincipalRef{Name: "alice"},
				Object:        engine.GrantObject{Kind: engine.GrantTable, Path: []string{"public", "orders"}},
				Privileges:    []string{"SELECT"},
				GrantOption:   true,
				InheritedFrom: &roleRef,
			}},
			NextToken: "g-2",
		},
		plan:      engine.ChangePlan{Script: "GRANT readers TO alice", Fingerprint: "fp-1"},
		applyPlan: engine.ChangePlan{Script: "GRANT readers TO alice"},
	}
	env := newRbacEnv(t, conn, false)
	ctx := context.Background()

	listDefault, err := env.client.ListPrincipals(ctx, &queravuev1.ListPrincipalsRequest{SessionId: env.sessID, Search: "al"})
	if err != nil || listDefault.GetError() != nil || conn.lastListQ.Page.Size != 500 || conn.lastListQ.Search != "al" {
		t.Fatalf("list default = %+v, q = %+v, err = %v", listDefault, conn.lastListQ, err)
	}
	if len(listDefault.GetPrincipals()) != 1 || !listDefault.GetPrincipals()[0].GetIsSessionLogin() || listDefault.GetNextPageToken() != "tok-2" {
		t.Fatalf("principals = %+v", listDefault)
	}
	if _, err := env.client.ListPrincipals(ctx, &queravuev1.ListPrincipalsRequest{SessionId: env.sessID, PageSize: 9999}); err != nil || conn.lastListQ.Page.Size != 500 {
		t.Fatalf("list cap = %d, err = %v", conn.lastListQ.Page.Size, err)
	}

	desc, err := env.client.DescribePrincipal(ctx, &queravuev1.DescribePrincipalRequest{
		SessionId: env.sessID, Ref: &queravuev1.PrincipalRef{Name: "alice"},
	})
	if err != nil || desc.GetError() != nil || len(desc.GetMemberships()) != 1 {
		t.Fatalf("describe = %+v, err = %v", desc, err)
	}
	if !desc.GetMemberships()[0].GetAdminOption() || !desc.GetMemberships()[0].GetInherit() {
		t.Errorf("membership = %+v", desc.GetMemberships()[0])
	}

	byPrincipal, err := env.client.ListGrants(ctx, &queravuev1.ListGrantsRequest{
		SessionId: env.sessID,
		Scope:     &queravuev1.ListGrantsRequest_Principal{Principal: &queravuev1.PrincipalRef{Name: "alice"}},
		PageSize:  0,
	})
	if err != nil || byPrincipal.GetError() != nil || conn.lastScope.Principal == nil || conn.lastGrantPage.Size != 500 {
		t.Fatalf("grants by principal = %+v, scope = %+v, err = %v", byPrincipal, conn.lastScope, err)
	}
	if byPrincipal.GetGrants()[0].GetInheritedFrom().GetName() != "readers" {
		t.Errorf("inherited_from = %+v", byPrincipal.GetGrants()[0].GetInheritedFrom())
	}

	byObj, err := env.client.ListGrants(ctx, &queravuev1.ListGrantsRequest{
		SessionId: env.sessID,
		Scope:     &queravuev1.ListGrantsRequest_Object{Object: &queravuev1.GrantObject{Kind: queravuev1.GrantObjectKind_GRANT_OBJECT_KIND_TABLE, Path: []string{"public", "orders"}}},
		PageSize:  9999,
	})
	if err != nil || byObj.GetError() != nil || conn.lastScope.Object == nil || conn.lastGrantPage.Size != 500 {
		t.Fatalf("grants by object = %+v, scope = %+v, err = %v", byObj, conn.lastScope, err)
	}

	change := &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_SetMembership{
		SetMembership: &queravuev1.SetMembership{
			Member:      &queravuev1.PrincipalRef{Name: "alice"},
			Role:        &queravuev1.PrincipalRef{Name: "readers"},
			Granted:     true,
			AdminOption: true,
		},
	}}
	prev, err := env.client.PreviewChange(ctx, &queravuev1.PreviewChangeRequest{SessionId: env.sessID, Change: change})
	if err != nil || prev.GetError() != nil || prev.GetPreviewToken() == "" || prev.GetScript() != "GRANT readers TO alice" {
		t.Fatalf("preview = %+v, err = %v", prev, err)
	}
	if conn.lastChange.SetMembership == nil || conn.lastChange.SetMembership.Set != nil || conn.lastChange.SetMembership.Inherit != nil {
		t.Fatalf("SetMembership options must stay nil: %+v", conn.lastChange.SetMembership)
	}
	if entries, _, _ := env.history.List(ctx, "", "", 10, 0); len(entries) != 0 {
		t.Fatalf("preview recorded %d history entries", len(entries))
	}

	applied, err := env.client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: env.sessID, PreviewToken: prev.GetPreviewToken(), Change: change,
	})
	if err != nil || applied.GetError() != nil || applied.GetScript() != "GRANT readers TO alice" {
		t.Fatalf("apply = %+v, err = %v", applied, err)
	}
	entries, _, err := env.history.List(ctx, "", "", 10, 0)
	if err != nil || len(entries) != 1 {
		t.Fatalf("history len = %d, err = %v", len(entries), err)
	}
	if entries[0].Source != "rbac" || entries[0].QueryText != "GRANT readers TO alice" || entries[0].ConnectionID != "conn-1" || entries[0].Error != "" {
		t.Errorf("history entry = %+v", entries[0])
	}
}

func TestRbacServiceProductionSelfLockoutAndFailureHistory(t *testing.T) {
	conn := &fakeRbacConn{
		plan: engine.ChangePlan{
			Script:      "DROP ROLE admin",
			Fingerprint: "fp-1",
			Warnings:    []engine.ChangeWarning{{Kind: engine.WarnSelfLockout, Message: "drops session login"}},
		},
		applyErr: &engine.Error{Kind: engine.KindAuth, Msg: "permission denied to drop role"},
	}
	env := newRbacEnv(t, conn, true)
	ctx := context.Background()
	change := &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_DropPrincipal{
		DropPrincipal: &queravuev1.DropPrincipal{Ref: &queravuev1.PrincipalRef{Name: "admin"}},
	}}

	prev, _ := env.client.PreviewChange(ctx, &queravuev1.PreviewChangeRequest{SessionId: env.sessID, Change: change})
	if len(prev.GetWarnings()) != 2 || prev.GetWarnings()[0].GetKind() != queravuev1.RbacWarningKind_RBAC_WARNING_KIND_PRODUCTION {
		t.Fatalf("warnings = %+v", prev.GetWarnings())
	}

	stale, _ := env.client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: env.sessID, PreviewToken: "wrong", Change: change,
	})
	if stale.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_PREVIEW_STALE {
		t.Fatalf("stale = %+v", stale)
	}
	unconfirmed, _ := env.client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: env.sessID, PreviewToken: prev.GetPreviewToken(), Change: change,
	})
	if unconfirmed.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Fatalf("unconfirmed = %+v", unconfirmed)
	}
	noSelf, _ := env.client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: env.sessID, PreviewToken: prev.GetPreviewToken(), Change: change, Confirmed: true,
	})
	if noSelf.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_SELF_LOCKOUT_CONFIRMATION_REQUIRED {
		t.Fatalf("noSelf = %+v", noSelf)
	}
	denied, _ := env.client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: env.sessID, PreviewToken: prev.GetPreviewToken(), Change: change, Confirmed: true, ConfirmedSelfLockout: true,
	})
	if denied.GetError().GetKind() != queravuev1.RbacErrorKind_RBAC_ERROR_KIND_PERMISSION_DENIED || denied.GetError().GetHint() != "CREATEROLE" {
		t.Fatalf("denied = %+v", denied)
	}

	entries, _, err := env.history.List(ctx, "", "", 10, 0)
	if err != nil || len(entries) != 4 {
		t.Fatalf("history len = %d, err = %v", len(entries), err)
	}
	for _, e := range entries {
		if e.Source != "rbac" || e.QueryText != "DROP ROLE admin" || e.Error == "" {
			t.Errorf("history entry = %+v", e)
		}
	}
}

func TestRbacServiceCanary(t *testing.T) {
	const password = "rbac-Canary-Pw-7x2m"
	const rowPrincipal = "rbac-Canary-Row-9k4p"

	crashDir := t.TempDir()
	crashreport.Install(crashDir)

	conn := &fakeRbacConn{
		listPage: engine.PrincipalPage{
			Principals: []engine.Principal{{Ref: engine.PrincipalRef{Name: rowPrincipal}, Kind: engine.PrincipalUser}},
		},
		plan: engine.ChangePlan{
			Script:      "CREATE USER " + rowPrincipal + " PASSWORD '********'",
			Fingerprint: "fp-1",
		},
		applyErr: &engine.Error{Kind: engine.KindSQL, Msg: "duplicate " + password, Err: errors.New("cause " + password)},
	}
	env := newRbacEnv(t, conn, false)
	ctx := context.Background()

	_, _ = env.client.ListPrincipals(ctx, &queravuev1.ListPrincipalsRequest{SessionId: env.sessID})
	change := &queravuev1.RbacChange{Operation: &queravuev1.RbacChange_CreatePrincipal{
		CreatePrincipal: &queravuev1.CreatePrincipal{
			Ref:      &queravuev1.PrincipalRef{Name: rowPrincipal},
			Kind:     queravuev1.PrincipalKind_PRINCIPAL_KIND_USER,
			Password: password,
		},
	}}
	prev, err := env.client.PreviewChange(ctx, &queravuev1.PreviewChangeRequest{SessionId: env.sessID, Change: change})
	if err != nil || strings.Contains(prev.String(), password) {
		t.Fatalf("preview leaked password: %v %s", err, prev.String())
	}
	applied, err := env.client.ApplyChange(ctx, &queravuev1.ApplyChangeRequest{
		SessionId: env.sessID, PreviewToken: prev.GetPreviewToken(), Change: change,
	})
	if err != nil || strings.Contains(applied.String(), password) {
		t.Fatalf("apply leaked password: %v %s", err, applied.String())
	}

	entries, _, err := env.history.List(ctx, "", "", 10, 0)
	if err != nil || len(entries) != 1 {
		t.Fatalf("history len = %d, err = %v", len(entries), err)
	}
	if strings.Contains(entries[0].QueryText, password) || strings.Contains(entries[0].Error, password) {
		t.Fatalf("history leaked password: %+v", entries[0])
	}
	if strings.Contains(env.logs.String(), password) || strings.Contains(env.logs.String(), rowPrincipal) {
		t.Fatalf("slog leaked canary: %s", env.logs.String())
	}

	conn.panicMsg = "boom " + password + " " + rowPrincipal
	if _, err := env.client.ListPrincipals(ctx, &queravuev1.ListPrincipalsRequest{SessionId: env.sessID}); status.Code(err) != codes.Internal {
		t.Fatalf("expected Internal from panic, got %v", err)
	}
	files, _ := filepath.Glob(filepath.Join(crashDir, crashreport.FilePrefix+"*"))
	if len(files) != 1 {
		t.Fatalf("expected 1 crash report, got %v", files)
	}
	reportPath := files[0]
	reportBytes, err := os.ReadFile(reportPath)
	if err != nil {
		t.Fatal(err)
	}
	report := string(reportBytes)
	if strings.Contains(report, password) || strings.Contains(report, rowPrincipal) {
		t.Fatalf("crash report leaked canary:\n%s", report)
	}
}
