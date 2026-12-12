package api

import (
	"context"
	"errors"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/dashboard/tilerun"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

// RunTile runs one tile query (ADR 0038). Tile runs are not written to query
// history, and the log line never carries SQL or values.
func (s *DashboardService) RunTile(ctx context.Context, req *queravuev1.RunTileRequest) (*queravuev1.RunTileResponse, error) {
	if s.sessions == nil || s.connections == nil {
		return nil, status.Error(codes.Unavailable, "sessions are not available")
	}
	sess, err := getSession(s.sessions, req.GetSessionId())
	if err != nil {
		return nil, err
	}
	// One profile read decides both the name match and the production policy;
	// a profile deleted under an open session fails closed.
	profile, err := s.connections.Get(ctx, sess.ConnectionID)
	if err != nil {
		return s.tileReply(req, nil, tilerun.Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND, "the session's connection profile no longer exists", "")), nil
	}
	text, failure := s.tileText(req, profile)
	if failure != nil {
		return s.tileReply(req, nil, failure), nil
	}
	production := profile.Production
	bounds := tilerun.BoundsFor(req.GetLimitRows(), req.GetTimeoutMs(), production)
	runCtx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return nil, err
	}
	defer finish()
	data, failure := runTileOn(runCtx, sess, text, bounds, production)
	return s.tileReply(req, data, failure), nil
}

func runTileOn(ctx context.Context, sess *session.Session, text string, b tilerun.Bounds, production bool) (*queravuev1.ChartData, *queravuev1.DashboardError) {
	if sess.Dialect != nil {
		return tilerun.RunSQL(ctx, tilerun.Target{Conn: sess.Conn, Lexer: sess.Dialect.Lexer(), DialectID: sess.Dialect.ID(), Production: production}, text, b)
	}
	backend, ok := engine.As[engine.ShellBackend](sess.Conn)
	if !ok {
		return nil, tilerun.Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE, "this engine cannot back a tile", "Tiles run SQL, or SQL Mode on MongoDB.")
	}
	database := ""
	if d, ok := engine.As[engine.DefaultDatabaser](sess.Conn); ok {
		database = d.DefaultDatabase()
	}
	if database == "" {
		return nil, tilerun.Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID, "the connection has no default database", "Set a default database on the connection.")
	}
	return tilerun.RunMongoSQL(ctx, backend, database, text, b)
}

func (s *DashboardService) tileText(req *queravuev1.RunTileRequest, profile connections.Connection) (string, *queravuev1.DashboardError) {
	src := req.GetSource()
	if src == nil {
		return "", tilerun.Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID, "the tile has no source", "")
	}
	if ref := src.GetConnection(); ref != "" && ref != profile.ID && ref != profile.Name {
		return "", tilerun.Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID, "the tile's connection is not the session's connection", "")
	}
	switch q := src.GetQuery().(type) {
	case *queravuev1.TileSource_Inline:
		return q.Inline.GetSql(), nil
	case *queravuev1.TileSource_SavedQuery:
		return s.savedQueryText(req.GetRootId(), q.SavedQuery.GetPath())
	}
	return "", tilerun.Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID, "the tile has no query", "")
}

func (s *DashboardService) savedQueryText(rootID, path string) (string, *queravuev1.DashboardError) {
	if workspace.KindOf(path) != workspace.KindSQL {
		return "", tilerun.Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE, "only .sql saved queries can back a tile", "Mongo tiles use a .sql file in SQL Mode.")
	}
	if s.workspace == nil {
		return "", tilerun.Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND, "the workspace is not available", "")
	}
	f, err := s.workspace.Read(rootID, path)
	if err == nil {
		return f.Content, nil
	}
	kind := queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND
	if we, ok := errors.AsType[*workspace.Error](err); ok {
		switch we.Kind {
		case workspace.KindPathEscapesRoot:
			kind = queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID
		case workspace.KindTooLarge:
			kind = queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TOO_LARGE
		}
	}
	return "", tilerun.Failure(kind, err.Error(), "")
}

func (s *DashboardService) tileReply(req *queravuev1.RunTileRequest, data *queravuev1.ChartData, failure *queravuev1.DashboardError) *queravuev1.RunTileResponse {
	s.log.Info("dashboard: tile run", "tile_id", req.GetTileId(), "rows", len(data.GetRows()), "truncated", data.GetTruncated(),
		"elapsed_ms", data.GetElapsedMs(), "error_kind", failure.GetKind().String())
	return &queravuev1.RunTileResponse{Data: data, Error: failure}
}
