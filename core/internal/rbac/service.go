// Package rbac owns validation, stateless preview tokens, confirmation order
// and error mapping for engine.UserManager operations.
package rbac

import (
	"cmp"
	"context"
	"log/slog"
	"slices"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Service orchestrates UserManager validation, preview tokens, confirmations and error mapping.
type Service struct {
	signer *TokenSigner
	log    *slog.Logger
}

// NewService constructs a Service, creating a random per-process token signer when signer is nil.
func NewService(signer *TokenSigner, log *slog.Logger) *Service {
	if signer == nil {
		signer = NewTokenSigner()
	}
	if log == nil {
		log = slog.Default()
	}
	return &Service{signer: signer, log: log}
}

// PreviewInput carries the context and structured change for PreviewChange.
type PreviewInput struct {
	SessionID    string
	ConnectionID string
	Production   bool
	Change       engine.PrincipalChange
}

// PreviewResult holds the signed token, redacted script, warnings or error from PreviewChange.
type PreviewResult struct {
	PreviewToken string
	Script       string
	Warnings     []Warning
	Error        *Error
}

// ApplyInput carries the preview token, confirmations and change for ApplyChange.
type ApplyInput struct {
	SessionID            string
	ConnectionID         string
	Production           bool
	PreviewToken         string
	Change               engine.PrincipalChange
	Confirmed            bool
	ConfirmedSelfLockout bool
}

// ApplyResult holds the redacted script and optional error from ApplyChange.
type ApplyResult struct {
	Script string
	Error  *Error
}

// ListPrincipals returns one normalized page of principals.
func (s *Service) ListPrincipals(ctx context.Context, um engine.UserManager, sessionID, connID string, q engine.ListPrincipalsQuery) (engine.PrincipalPage, *Error) {
	started := time.Now()
	q.Page = NormalizePage(q.Page)
	page, err := um.ListPrincipals(ctx, q)
	mapped := MapError(err, engine.Secret{})
	s.logCall("list_principals", sessionID, connID, started, mapped)
	return page, mapped
}

// DescribePrincipal validates ref and returns its details and memberships.
func (s *Service) DescribePrincipal(ctx context.Context, um engine.UserManager, sessionID, connID string, ref engine.PrincipalRef) (engine.PrincipalDetails, *Error) {
	started := time.Now()
	if err := ValidateRef(ref); err != nil {
		s.logCall("describe_principal", sessionID, connID, started, err)
		return engine.PrincipalDetails{}, err
	}
	details, err := um.DescribePrincipal(ctx, ref)
	mapped := MapError(err, engine.Secret{})
	s.logCall("describe_principal", sessionID, connID, started, mapped)
	return details, mapped
}

// ListGrants validates scope and returns one normalized page of grants.
func (s *Service) ListGrants(ctx context.Context, um engine.UserManager, sessionID, connID string, scope engine.GrantScope, page engine.PageQuery) (engine.GrantPage, *Error) {
	started := time.Now()
	if err := ValidateGrantScope(scope); err != nil {
		s.logCall("list_grants", sessionID, connID, started, err)
		return engine.GrantPage{}, err
	}
	res, err := um.ListGrants(ctx, scope, NormalizePage(page))
	mapped := MapError(err, engine.Secret{})
	s.logCall("list_grants", sessionID, connID, started, mapped)
	return res, mapped
}

// PreviewChange validates and plans a change without mutating the database.
func (s *Service) PreviewChange(ctx context.Context, um engine.UserManager, in PreviewInput) PreviewResult {
	started := time.Now()
	if err := ValidateChange(in.Change); err != nil {
		s.logCall("preview_change", in.SessionID, in.ConnectionID, started, err)
		return PreviewResult{Error: err}
	}
	secret := changeSecret(in.Change)
	plan, err := um.BuildChange(ctx, in.Change)
	if err != nil {
		mapped := MapError(err, secret)
		s.logCall("preview_change", in.SessionID, in.ConnectionID, started, mapped)
		return PreviewResult{Error: mapped}
	}
	warnings := buildWarnings(plan.Warnings, in.Production, secret)
	token := s.signer.Sign(in.SessionID, in.Change, plan.Fingerprint, warningKinds(warnings))
	s.logCall("preview_change", in.SessionID, in.ConnectionID, started, nil)
	return PreviewResult{
		PreviewToken: token,
		Script:       scrub(plan.Script, secret),
		Warnings:     warnings,
	}
}

// ApplyChange re-plans and enforces checks in contract order:
// stale token -> production confirmation -> self-lockout confirmation -> built-in.
func (s *Service) ApplyChange(ctx context.Context, um engine.UserManager, in ApplyInput) ApplyResult {
	started := time.Now()
	if err := ValidateChange(in.Change); err != nil {
		s.logCall("apply_change", in.SessionID, in.ConnectionID, started, err)
		return ApplyResult{Error: err}
	}
	secret := changeSecret(in.Change)
	plan, err := um.BuildChange(ctx, in.Change)
	if err != nil {
		mapped := MapError(err, secret)
		s.logCall("apply_change", in.SessionID, in.ConnectionID, started, mapped)
		return ApplyResult{Error: mapped}
	}
	script := scrub(plan.Script, secret)
	warnings := buildWarnings(plan.Warnings, in.Production, secret)
	if !s.signer.Verify(in.PreviewToken, in.SessionID, in.Change, plan.Fingerprint, warningKinds(warnings)) {
		err := &Error{Kind: ErrPreviewStale, Message: "preview is stale or does not match this change; preview again"}
		s.logCall("apply_change", in.SessionID, in.ConnectionID, started, err)
		return ApplyResult{Script: script, Error: err}
	}
	if in.Production && !in.Confirmed {
		err := &Error{Kind: ErrConfirmationRequired, Message: "this connection is flagged as production; confirm to apply this change"}
		s.logCall("apply_change", in.SessionID, in.ConnectionID, started, err)
		return ApplyResult{Script: script, Error: err}
	}
	if hasWarning(warnings, WarnSelfLockout) && !in.ConfirmedSelfLockout {
		err := &Error{Kind: ErrSelfLockoutConfirmationRequired, Message: "this change may lock out the session's own login; confirm self-lockout to apply"}
		s.logCall("apply_change", in.SessionID, in.ConnectionID, started, err)
		return ApplyResult{Script: script, Error: err}
	}
	if msg, found := builtInWarning(warnings); found {
		err := &Error{Kind: ErrBuiltIn, Message: msg}
		s.logCall("apply_change", in.SessionID, in.ConnectionID, started, err)
		return ApplyResult{Script: script, Error: err}
	}
	applied, err := um.ApplyChange(ctx, in.Change)
	if err != nil {
		mapped := MapError(err, secret)
		s.logCall("apply_change", in.SessionID, in.ConnectionID, started, mapped)
		return ApplyResult{Script: script, Error: mapped}
	}
	s.logCall("apply_change", in.SessionID, in.ConnectionID, started, nil)
	return ApplyResult{Script: scrub(cmp.Or(applied.Script, script), secret)}
}

func (s *Service) logCall(op, sessionID, connID string, started time.Time, err *Error) {
	attrs := []any{"op", op, "session_id", sessionID, "connection_id", connID, "duration_ms", time.Since(started).Milliseconds()}
	if err != nil {
		attrs = append(attrs, "error_kind", err.Kind.String())
	}
	s.log.Info("rbac: call", attrs...)
}

func buildWarnings(engineWarnings []engine.ChangeWarning, production bool, secret engine.Secret) []Warning {
	var out []Warning
	if production {
		out = append(out, Warning{
			Kind:    WarnProduction,
			Message: "This connection is flagged as production. Confirmation is required to apply this change.",
		})
	}
	for _, w := range engineWarnings {
		switch w.Kind {
		case engine.WarnSelfLockout:
			out = append(out, Warning{Kind: WarnSelfLockout, Message: scrub(w.Message, secret)})
		case engine.WarnBuiltIn:
			out = append(out, Warning{Kind: WarnBuiltIn, Message: scrub(w.Message, secret)})
		}
	}
	return out
}

func warningKinds(warnings []Warning) []WarningKind {
	kinds := make([]WarningKind, len(warnings))
	for i, w := range warnings {
		kinds[i] = w.Kind
	}
	return kinds
}

func hasWarning(warnings []Warning, kind WarningKind) bool {
	return slices.ContainsFunc(warnings, func(w Warning) bool { return w.Kind == kind })
}

func builtInWarning(warnings []Warning) (string, bool) {
	for _, w := range warnings {
		if w.Kind == WarnBuiltIn {
			return cmp.Or(w.Message, "built-in principal cannot be changed"), true
		}
	}
	return "", false
}
