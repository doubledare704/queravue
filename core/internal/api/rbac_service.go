package api

import (
	"context"
	"log/slog"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/rbac"
	"github.com/doubledare704/queravue/core/internal/session"
)

const rbacHistorySource = "rbac"

var _ queravuev1.RbacServiceServer = (*RbacService)(nil)

// RbacService implements queravuev1.RbacServiceServer.
type RbacService struct {
	queravuev1.UnimplementedRbacServiceServer

	sessions *session.Manager
	conns    *connections.Service
	history  *history.Store
	svc      *rbac.Service
}

// NewRbacService returns an RbacService backed by internal/rbac and history source "rbac".
func NewRbacService(sessions *session.Manager, conns *connections.Service, hist *history.Store, log *slog.Logger) *RbacService {
	return &RbacService{
		sessions: sessions,
		conns:    conns,
		history:  hist,
		svc:      rbac.NewService(nil, log),
	}
}

func rbacUnsupported() *queravuev1.RbacError {
	return &queravuev1.RbacError{
		Kind:    queravuev1.RbacErrorKind_RBAC_ERROR_KIND_UNSUPPORTED,
		Message: "this engine does not support user management",
	}
}

func (s *RbacService) lookup(sessionID string) (*session.Session, engine.UserManager, *queravuev1.RbacError, error) {
	if s.sessions == nil {
		return nil, nil, rbacUnsupported(), nil
	}
	sess, um, err := getCapability[engine.UserManager](s.sessions, sessionID, true, "this engine does not support user management")
	if err != nil {
		if status.Code(err) == codes.FailedPrecondition {
			return nil, nil, rbacUnsupported(), nil
		}
		return nil, nil, nil, err
	}
	return sess, um, nil, nil
}

// ListPrincipals returns one page of users and roles.
func (s *RbacService) ListPrincipals(ctx context.Context, req *queravuev1.ListPrincipalsRequest) (*queravuev1.ListPrincipalsResponse, error) {
	sess, um, unsupported, err := s.lookup(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	if unsupported != nil {
		return &queravuev1.ListPrincipalsResponse{Error: unsupported}, nil
	}
	runCtx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return nil, err
	}
	defer finish()
	page, rerr := s.svc.ListPrincipals(runCtx, um, sess.ID, sess.ConnectionID, engine.ListPrincipalsQuery{
		Search: req.GetSearch(),
		Page:   pageQueryFromProto(req.GetPageSize(), req.GetPageToken()),
	})
	if rerr != nil {
		return &queravuev1.ListPrincipalsResponse{Error: rbacErrorToProto(rerr)}, nil
	}
	out := make([]*queravuev1.Principal, len(page.Principals))
	for i, p := range page.Principals {
		out[i] = principalToProto(p)
	}
	return &queravuev1.ListPrincipalsResponse{Principals: out, NextPageToken: page.NextToken}, nil
}

// DescribePrincipal returns one principal's details and direct memberships.
func (s *RbacService) DescribePrincipal(ctx context.Context, req *queravuev1.DescribePrincipalRequest) (*queravuev1.DescribePrincipalResponse, error) {
	sess, um, unsupported, err := s.lookup(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	if unsupported != nil {
		return &queravuev1.DescribePrincipalResponse{Error: unsupported}, nil
	}
	runCtx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return nil, err
	}
	defer finish()
	details, rerr := s.svc.DescribePrincipal(runCtx, um, sess.ID, sess.ConnectionID, principalRefFromProto(req.GetRef()))
	if rerr != nil {
		return &queravuev1.DescribePrincipalResponse{Error: rbacErrorToProto(rerr)}, nil
	}
	memberships := make([]*queravuev1.Membership, len(details.Memberships))
	for i, m := range details.Memberships {
		memberships[i] = membershipToProto(m)
	}
	return &queravuev1.DescribePrincipalResponse{
		Principal:   principalToProto(details.Principal),
		Memberships: memberships,
	}, nil
}

// ListGrants returns one page of grants for a principal or object scope.
func (s *RbacService) ListGrants(ctx context.Context, req *queravuev1.ListGrantsRequest) (*queravuev1.ListGrantsResponse, error) {
	sess, um, unsupported, err := s.lookup(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	if unsupported != nil {
		return &queravuev1.ListGrantsResponse{Error: unsupported}, nil
	}
	runCtx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return nil, err
	}
	defer finish()
	page, rerr := s.svc.ListGrants(runCtx, um, sess.ID, sess.ConnectionID, grantScopeFromProto(req), pageQueryFromProto(req.GetPageSize(), req.GetPageToken()))
	if rerr != nil {
		return &queravuev1.ListGrantsResponse{Error: rbacErrorToProto(rerr)}, nil
	}
	grants := make([]*queravuev1.Grant, len(page.Grants))
	for i, g := range page.Grants {
		grants[i] = grantToProto(g)
	}
	return &queravuev1.ListGrantsResponse{Grants: grants, NextPageToken: page.NextToken}, nil
}

// PreviewChange validates a change and returns its redacted script, warnings and preview token.
func (s *RbacService) PreviewChange(ctx context.Context, req *queravuev1.PreviewChangeRequest) (*queravuev1.PreviewChangeResponse, error) {
	sess, um, unsupported, err := s.lookup(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	if unsupported != nil {
		return &queravuev1.PreviewChangeResponse{Error: unsupported}, nil
	}
	production := isProduction(ctx, s.conns, sess.ConnectionID)
	runCtx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return nil, err
	}
	defer finish()
	res := s.svc.PreviewChange(runCtx, um, rbac.PreviewInput{
		SessionID:    sess.ID,
		ConnectionID: sess.ConnectionID,
		Production:   production,
		Change:       rbacChangeFromProto(req.GetChange()),
	})
	if res.Error != nil {
		return &queravuev1.PreviewChangeResponse{Error: rbacErrorToProto(res.Error)}, nil
	}
	return &queravuev1.PreviewChangeResponse{
		PreviewToken: res.PreviewToken,
		Script:       res.Script,
		Warnings:     warningsToProto(res.Warnings),
	}, nil
}

// ApplyChange runs a previously previewed change and records the redacted script in history.
func (s *RbacService) ApplyChange(ctx context.Context, req *queravuev1.ApplyChangeRequest) (*queravuev1.ApplyChangeResponse, error) {
	sess, um, unsupported, err := s.lookup(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	if unsupported != nil {
		return &queravuev1.ApplyChangeResponse{Error: unsupported}, nil
	}
	production := isProduction(ctx, s.conns, sess.ConnectionID)
	runCtx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return nil, err
	}
	defer finish()
	started := time.Now()
	res := s.svc.ApplyChange(runCtx, um, rbac.ApplyInput{
		SessionID:            sess.ID,
		ConnectionID:         sess.ConnectionID,
		Production:           production,
		PreviewToken:         req.GetPreviewToken(),
		Change:               rbacChangeFromProto(req.GetChange()),
		Confirmed:            req.GetConfirmed(),
		ConfirmedSelfLockout: req.GetConfirmedSelfLockout(),
	})
	var errText string
	if res.Error != nil {
		errText = res.Error.Message
	}
	recordHistoryWithSource(s.history, sess.ConnectionID, rbacHistorySource, res.Script, started, 0, errText)
	if res.Error != nil {
		return &queravuev1.ApplyChangeResponse{Script: res.Script, Error: rbacErrorToProto(res.Error)}, nil
	}
	return &queravuev1.ApplyChangeResponse{Script: res.Script}, nil
}
