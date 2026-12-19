package rbac

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

type fakeUserManager struct {
	buildPlan   engine.ChangePlan
	buildErr    error
	applyPlan   engine.ChangePlan
	applyErr    error
	applyCalls  int
	lastListQ   engine.ListPrincipalsQuery
	lastGrantsQ engine.PageQuery
	listPage    engine.PrincipalPage
	listErr     error
	details     engine.PrincipalDetails
	describeErr error
	grantsPage  engine.GrantPage
	grantsErr   error
}

func (f *fakeUserManager) ListPrincipals(_ context.Context, q engine.ListPrincipalsQuery) (engine.PrincipalPage, error) {
	f.lastListQ = q
	return f.listPage, f.listErr
}

func (f *fakeUserManager) DescribePrincipal(context.Context, engine.PrincipalRef) (engine.PrincipalDetails, error) {
	return f.details, f.describeErr
}

func (f *fakeUserManager) ListGrants(_ context.Context, _ engine.GrantScope, page engine.PageQuery) (engine.GrantPage, error) {
	f.lastGrantsQ = page
	return f.grantsPage, f.grantsErr
}

func (f *fakeUserManager) DefaultPrivileges(context.Context, engine.PrincipalRef) ([]engine.DefaultPrivilege, error) {
	return nil, nil
}

func (f *fakeUserManager) BuildChange(context.Context, engine.PrincipalChange) (engine.ChangePlan, error) {
	return f.buildPlan, f.buildErr
}

func (f *fakeUserManager) ApplyChange(context.Context, engine.PrincipalChange) (engine.ChangePlan, error) {
	f.applyCalls++
	return f.applyPlan, f.applyErr
}

func boolPtr(v bool) *bool { return &v }

func sampleChanges(pw string) []struct {
	name   string
	change engine.PrincipalChange
} {
	return []struct {
		name   string
		change engine.PrincipalChange
	}{
		{"create", engine.PrincipalChange{Create: &engine.CreatePrincipal{
			Ref: engine.PrincipalRef{Name: "alice", Host: "%", Database: "app"}, Kind: engine.PrincipalUser,
			Attributes: []engine.Attribute{{Key: "login", Value: "true"}}, Password: engine.NewSecret(pw),
		}}},
		{"alter", engine.PrincipalChange{Alter: &engine.AlterPrincipal{
			Ref: engine.PrincipalRef{Name: "alice"}, Attributes: []engine.Attribute{{Key: "connection_limit", Value: "5"}},
		}}},
		{"drop", engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "alice"}}},
		{"grant", engine.PrincipalChange{Grant: &engine.GrantPrivileges{
			Grantee: engine.PrincipalRef{Name: "alice"}, Object: engine.GrantObject{Kind: engine.GrantTable, Path: []string{"public", "orders"}},
			Privileges: []string{"SELECT"}, GrantOption: true,
		}}},
		{"revoke", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{
			Grantee: engine.PrincipalRef{Name: "alice"}, Object: engine.GrantObject{Kind: engine.GrantTable, Path: []string{"public", "orders"}},
			Privileges: []string{"SELECT"},
		}}},
		{"set_membership", engine.PrincipalChange{SetMembership: &engine.SetMembership{
			Member: engine.PrincipalRef{Name: "alice"}, Role: engine.PrincipalRef{Name: "readers"},
			Granted: true, Admin: true, Inherit: boolPtr(true), Set: boolPtr(false),
		}}},
		{"set_password", engine.PrincipalChange{SetPassword: &engine.SetPassword{
			Ref: engine.PrincipalRef{Name: "alice"}, Password: engine.NewSecret(pw),
		}}},
	}
}

func TestTokenRoundTripAndInvalidation(t *testing.T) {
	const pw = "canary-secret-token-pw"
	signer := NewTokenSignerWithKey([]byte("0123456789abcdef0123456789abcdef"))
	other := NewTokenSignerWithKey([]byte("fedcba9876543210fedcba9876543210"))
	kinds := []WarningKind{WarnProduction, WarnSelfLockout}

	for _, tc := range sampleChanges(pw) {
		t.Run(tc.name, func(t *testing.T) {
			tok := signer.Sign("sess-1", tc.change, "fp-1", kinds)
			if tok == "" {
				t.Fatal("empty token")
			}
			if strings.Contains(tok, pw) {
				t.Fatal("token contains password")
			}
			if !signer.Verify(tok, "sess-1", tc.change, "fp-1", []WarningKind{WarnSelfLockout, WarnProduction}) {
				t.Fatal("token failed round trip with reordered warning kinds")
			}
			if signer.Verify(tok, "sess-2", tc.change, "fp-1", kinds) {
				t.Error("token accepted different session")
			}
			if signer.Verify(tok, "sess-1", tc.change, "fp-2", kinds) {
				t.Error("token accepted different fingerprint")
			}
			if signer.Verify(tok, "sess-1", tc.change, "fp-1", []WarningKind{WarnProduction}) {
				t.Error("token accepted different warning kinds")
			}
			if other.Verify(tok, "sess-1", tc.change, "fp-1", kinds) {
				t.Error("token accepted different signing key")
			}
			if signer.Verify("", "sess-1", tc.change, "fp-1", kinds) || signer.Verify("not-base64!!!", "sess-1", tc.change, "fp-1", kinds) {
				t.Error("token accepted malformed value")
			}
		})
	}

	create := engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: engine.PrincipalRef{Name: "alice"}, Kind: engine.PrincipalUser, Password: engine.NewSecret(pw),
	}}
	tok := signer.Sign("sess-1", create, "fp-1", nil)
	diffPw := engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: engine.PrincipalRef{Name: "alice"}, Kind: engine.PrincipalUser, Password: engine.NewSecret(pw + "-2"),
	}}
	emptyPw := engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: engine.PrincipalRef{Name: "alice"}, Kind: engine.PrincipalUser,
	}}
	diffKind := engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: engine.PrincipalRef{Name: "alice"}, Kind: engine.PrincipalRole, Password: engine.NewSecret(pw),
	}}
	drop := engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "alice"}}
	for name, changed := range map[string]engine.PrincipalChange{
		"different password": diffPw,
		"empty password":     emptyPw,
		"different kind":     diffKind,
		"different op":       drop,
	} {
		if signer.Verify(tok, "sess-1", changed, "fp-1", nil) {
			t.Errorf("token accepted %s", name)
		}
	}

	m := engine.PrincipalChange{SetMembership: &engine.SetMembership{
		Member: engine.PrincipalRef{Name: "alice"}, Role: engine.PrincipalRef{Name: "r"}, Granted: true, Admin: false,
	}}
	mTok := signer.Sign("sess-1", m, "fp-1", nil)
	mDiff := engine.PrincipalChange{SetMembership: &engine.SetMembership{
		Member: engine.PrincipalRef{Name: "alice"}, Role: engine.PrincipalRef{Name: "r"}, Granted: true, Admin: true,
	}}
	if signer.Verify(mTok, "sess-1", mDiff, "fp-1", nil) {
		t.Error("token accepted different admin option")
	}
	mInherit := engine.PrincipalChange{SetMembership: &engine.SetMembership{
		Member: engine.PrincipalRef{Name: "alice"}, Role: engine.PrincipalRef{Name: "r"}, Granted: true, Inherit: boolPtr(true),
	}}
	if signer.Verify(mTok, "sess-1", mInherit, "fp-1", nil) {
		t.Error("token accepted different inherit option")
	}
}

func TestApplyCheckOrder(t *testing.T) {
	change := engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "pg_monitor"}}
	um := &fakeUserManager{
		buildPlan: engine.ChangePlan{
			Script:      "DROP ROLE pg_monitor",
			Fingerprint: "fp-1",
			Warnings: []engine.ChangeWarning{
				{Kind: engine.WarnSelfLockout, Message: "locks you out"},
				{Kind: engine.WarnBuiltIn, Message: "pg_monitor is built-in"},
			},
		},
	}
	svc := NewService(NewTokenSigner(), slog.New(slog.DiscardHandler))
	prev := svc.PreviewChange(context.Background(), um, PreviewInput{
		SessionID: "s1", ConnectionID: "c1", Production: true, Change: change,
	})
	if prev.Error != nil {
		t.Fatalf("preview: %v", prev.Error)
	}
	if len(prev.Warnings) != 3 || prev.Warnings[0].Kind != WarnProduction || prev.Warnings[1].Kind != WarnSelfLockout || prev.Warnings[2].Kind != WarnBuiltIn {
		t.Fatalf("warnings = %+v", prev.Warnings)
	}

	tests := []struct {
		name      string
		token     string
		confirmed bool
		selfLock  bool
		want      ErrorKind
	}{
		{"stale beats everything", "bad-token", false, false, ErrPreviewStale},
		{"production beats self-lockout and built-in", prev.PreviewToken, false, false, ErrConfirmationRequired},
		{"self-lockout beats built-in", prev.PreviewToken, true, false, ErrSelfLockoutConfirmationRequired},
		{"built-in refuses apply", prev.PreviewToken, true, true, ErrBuiltIn},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			res := svc.ApplyChange(context.Background(), um, ApplyInput{
				SessionID: "s1", ConnectionID: "c1", Production: true,
				PreviewToken: tc.token, Change: change,
				Confirmed: tc.confirmed, ConfirmedSelfLockout: tc.selfLock,
			})
			if res.Error == nil || res.Error.Kind != tc.want {
				t.Fatalf("got %+v, want %v", res.Error, tc.want)
			}
			if res.Script != "DROP ROLE pg_monitor" {
				t.Errorf("script = %q, want redacted plan script", res.Script)
			}
			if um.applyCalls != 0 {
				t.Fatalf("ApplyChange called %d times", um.applyCalls)
			}
		})
	}

	um.buildPlan.Warnings = nil
	normalPrev := svc.PreviewChange(context.Background(), um, PreviewInput{
		SessionID: "s1", ConnectionID: "c1", Production: true, Change: change,
	})
	applied := svc.ApplyChange(context.Background(), um, ApplyInput{
		SessionID: "s1", ConnectionID: "c1", Production: true,
		PreviewToken: normalPrev.PreviewToken, Change: change, Confirmed: true,
	})
	if applied.Error != nil || um.applyCalls != 1 || applied.Script != "DROP ROLE pg_monitor" {
		t.Fatalf("apply = %+v, calls = %d", applied, um.applyCalls)
	}
}

func TestMapErrorAndSecretScrub(t *testing.T) {
	const pw = "canary-pw-9988"
	secret := engine.NewSecret(pw)
	tests := []struct {
		name     string
		err      error
		wantKind ErrorKind
		wantHint string
		wantMsg  string
	}{
		{"unsupported", engine.Errorf(engine.KindUnsupported, "pg", "change", "read-only"), ErrUnsupported, "", "read-only"},
		{"mysql 1227 privilege hint", &engine.Error{Kind: engine.KindAuth, Msg: "Access denied; you need (at least one of) the CREATE USER privilege(s) for this operation"}, ErrPermissionDenied, "CREATE USER", ""},
		{"mysql 1142 command denied", &engine.Error{Kind: engine.KindAuth, Msg: "SELECT command denied to user 'u'@'h' for table 'user'"}, ErrPermissionDenied, "SELECT", ""},
		{"pg superuser", &engine.Error{Kind: engine.KindAuth, Msg: "must be superuser to create superusers"}, ErrPermissionDenied, "SUPERUSER", ""},
		{"pg createrole", &engine.Error{Kind: engine.KindAuth, Msg: "permission denied to create role"}, ErrPermissionDenied, "CREATEROLE", ""},
		{"pg createdb", &engine.Error{Kind: engine.KindAuth, Msg: "permission denied to create database"}, ErrPermissionDenied, "CREATEDB", ""},
		{"pg admin option", &engine.Error{Kind: engine.KindAuth, Msg: "must have admin option on role \"r\""}, ErrPermissionDenied, "ADMIN OPTION", ""},
		{"mongo unauthorized", &engine.Error{Kind: engine.KindAuth, Msg: "not authorized on admin to execute command"}, ErrPermissionDenied, "", ""},
		{"built-in", engine.ErrBuiltIn, ErrBuiltIn, "", "built-in principal cannot be changed"},
		{"engine invalid", &engine.Error{Kind: engine.KindInvalidConfig, Msg: "bad input " + pw, Err: errors.New("driver " + pw)}, ErrUnspecified, "", "bad input [REDACTED]"},
		{"engine cause ignored", &engine.Error{Kind: engine.KindSQL, Msg: "syntax error", Err: errors.New("raw secret " + pw)}, ErrUnspecified, "", "syntax error"},
		{"canceled", context.Canceled, ErrUnspecified, "", "operation canceled"},
		{"deadline", context.DeadlineExceeded, ErrUnspecified, "", "operation timed out"},
		{"unknown raw error hidden", errors.New("secret raw detail " + pw), ErrUnspecified, "", "RBAC operation failed"},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := MapError(tc.err, secret)
			if got == nil {
				t.Fatal("nil error")
			}
			if got.Kind != tc.wantKind {
				t.Errorf("kind = %v, want %v", got.Kind, tc.wantKind)
			}
			if got.Hint != tc.wantHint {
				t.Errorf("hint = %q, want %q", got.Hint, tc.wantHint)
			}
			if tc.wantMsg != "" && got.Message != tc.wantMsg {
				t.Errorf("message = %q, want %q", got.Message, tc.wantMsg)
			}
			if strings.Contains(got.Message, pw) || strings.Contains(got.Hint, pw) {
				t.Fatalf("password leaked: %+v", got)
			}
		})
	}
}

func TestValidation(t *testing.T) {
	tests := []struct {
		name   string
		change engine.PrincipalChange
		valid  bool
	}{
		{"empty change", engine.PrincipalChange{}, false},
		{"multiple ops", engine.PrincipalChange{Drop: &engine.PrincipalRef{Name: "a"}, Alter: &engine.AlterPrincipal{Ref: engine.PrincipalRef{Name: "a"}}}, false},
		{"create missing name", engine.PrincipalChange{Create: &engine.CreatePrincipal{Kind: engine.PrincipalUser}}, false},
		{"create missing kind", engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: engine.PrincipalRef{Name: "a"}}}, false},
		{"create valid role without password", engine.PrincipalChange{Create: &engine.CreatePrincipal{Ref: engine.PrincipalRef{Name: "r"}, Kind: engine.PrincipalRole}}, true},
		{"alter missing name", engine.PrincipalChange{Alter: &engine.AlterPrincipal{}}, false},
		{"drop missing name", engine.PrincipalChange{Drop: &engine.PrincipalRef{}}, false},
		{"grant missing grantee", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Object: engine.GrantObject{Kind: engine.GrantTable}, Privileges: []string{"SELECT"}}}, false},
		{"grant missing object kind", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: engine.PrincipalRef{Name: "a"}, Privileges: []string{"SELECT"}}}, false},
		{"grant empty privileges", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: engine.PrincipalRef{Name: "a"}, Object: engine.GrantObject{Kind: engine.GrantTable}}}, false},
		{"grant blank privilege", engine.PrincipalChange{Grant: &engine.GrantPrivileges{Grantee: engine.PrincipalRef{Name: "a"}, Object: engine.GrantObject{Kind: engine.GrantTable}, Privileges: []string{""}}}, false},
		{"revoke valid", engine.PrincipalChange{Revoke: &engine.RevokePrivileges{Grantee: engine.PrincipalRef{Name: "a"}, Object: engine.GrantObject{Kind: engine.GrantGlobal}, Privileges: []string{"USAGE"}}}, true},
		{"membership missing member", engine.PrincipalChange{SetMembership: &engine.SetMembership{Role: engine.PrincipalRef{Name: "r"}}}, false},
		{"membership missing role", engine.PrincipalChange{SetMembership: &engine.SetMembership{Member: engine.PrincipalRef{Name: "a"}}}, false},
		{"set password missing name", engine.PrincipalChange{SetPassword: &engine.SetPassword{Password: engine.NewSecret("x")}}, false},
		{"set password empty", engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: engine.PrincipalRef{Name: "a"}}}, false},
		{"set password valid", engine.PrincipalChange{SetPassword: &engine.SetPassword{Ref: engine.PrincipalRef{Name: "a"}, Password: engine.NewSecret("x")}}, true},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			err := ValidateChange(tc.change)
			if tc.valid && err != nil {
				t.Errorf("unexpected error: %v", err)
			}
			if !tc.valid && (err == nil || err.Kind != ErrUnspecified) {
				t.Errorf("got %v, want ErrUnspecified", err)
			}
		})
	}

	for name, scope := range map[string]engine.GrantScope{
		"empty":     {},
		"both":      {Principal: &engine.PrincipalRef{Name: "a"}, Object: &engine.GrantObject{Kind: engine.GrantTable}},
		"no name":   {Principal: &engine.PrincipalRef{}},
		"no object": {Object: &engine.GrantObject{}},
	} {
		if err := ValidateGrantScope(scope); err == nil {
			t.Errorf("scope %s: expected error", name)
		}
	}
	if err := ValidateRef(engine.PrincipalRef{}); err == nil {
		t.Error("empty ref: expected error")
	}
}

func TestNormalizePage(t *testing.T) {
	for in, want := range map[int]int{-1: 500, 0: 500, 25: 25, 500: 500, 9000: 500} {
		if got := NormalizePage(engine.PageQuery{Size: in}).Size; got != want {
			t.Errorf("size %d -> %d, want %d", in, got, want)
		}
	}
}

func TestScrubsPlanAndLogsOnlyMetadata(t *testing.T) {
	const pw = "canary-pw-log-44"
	const principal = "canary-principal-row-55"
	var logs bytes.Buffer
	svc := NewService(NewTokenSigner(), slog.New(slog.NewTextHandler(&logs, &slog.HandlerOptions{Level: slog.LevelDebug})))
	um := &fakeUserManager{
		buildPlan: engine.ChangePlan{
			Script:      "CREATE USER " + principal + " PASSWORD '" + pw + "'",
			Fingerprint: "fp-1",
			Warnings:    []engine.ChangeWarning{{Kind: engine.WarnSelfLockout, Message: "pw leak " + pw}},
		},
		applyPlan: engine.ChangePlan{Script: "CREATE USER " + principal + " PASSWORD '" + pw + "'"},
	}
	change := engine.PrincipalChange{Create: &engine.CreatePrincipal{
		Ref: engine.PrincipalRef{Name: principal}, Kind: engine.PrincipalUser, Password: engine.NewSecret(pw),
	}}
	prev := svc.PreviewChange(context.Background(), um, PreviewInput{SessionID: "s1", ConnectionID: "c1", Change: change})
	if strings.Contains(prev.Script, pw) || strings.Contains(prev.Warnings[0].Message, pw) {
		t.Fatalf("preview leaked password: %+v", prev)
	}
	res := svc.ApplyChange(context.Background(), um, ApplyInput{
		SessionID: "s1", ConnectionID: "c1", PreviewToken: prev.PreviewToken, Change: change, ConfirmedSelfLockout: true,
	})
	if res.Error != nil || strings.Contains(res.Script, pw) {
		t.Fatalf("apply leaked password or failed: %+v", res)
	}
	if strings.Contains(logs.String(), pw) || strings.Contains(logs.String(), principal) || strings.Contains(logs.String(), "CREATE USER") {
		t.Fatalf("logs leaked sensitive data: %s", logs.String())
	}
}
