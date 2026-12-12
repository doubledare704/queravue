package api

import (
	"bytes"
	"context"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

type tileEnv struct {
	svc   *DashboardService
	sess  *session.Session
	root  string
	logs  *bytes.Buffer
	query func(sql string) int64
	conns *connections.Service
}

func setupTileEnv(t *testing.T, production bool) tileEnv {
	t.Helper()
	ctx := context.Background()
	dir := t.TempDir()
	mgr := session.NewManager(sqliteOpener{path: filepath.Join(dir, "tiles.db")})
	t.Cleanup(mgr.Shutdown)
	sess, err := mgr.Open(ctx, "conn-1")
	if err != nil {
		t.Fatal(err)
	}
	ex, _ := engine.As[engine.Executor](sess.Conn)
	run := func(sql string) int64 {
		var n int64
		sink := &countSink{n: &n}
		if _, err := ex.Execute(ctx, engine.Statement{SQL: sql}, sink); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
		return n
	}
	run("CREATE TABLE orders (id INTEGER PRIMARY KEY, status TEXT, total REAL)")
	run("INSERT INTO orders (status, total) VALUES ('paid', 10), ('paid', 5), ('open', 7)")

	reg, err := engine.NewRegistry(sqlite.New())
	if err != nil {
		t.Fatal(err)
	}
	store := connections.NewFileStore(t.TempDir())
	if err := store.Save([]connections.Connection{{ID: "conn-1", Name: "Shop", EngineID: sqlite.ID, Production: production}}); err != nil {
		t.Fatal(err)
	}
	root := t.TempDir()
	ws := workspace.NewService(workspace.Options{ConfigDir: t.TempDir(), DefaultRoot: root})
	logs := &bytes.Buffer{}
	conns := connections.NewService(reg, store, secrets.NewMemory())
	svc := NewDashboardService(mgr, conns, ws, slog.New(slog.NewTextHandler(logs, nil)))
	return tileEnv{svc: svc, sess: sess, root: root, logs: logs, query: run, conns: conns}
}

type countSink struct{ n *int64 }

func (countSink) Columns([]engine.Column) error { return nil }
func (s *countSink) Batch(rows [][]engine.Value) error {
	*s.n = rows[0][0].Int
	return nil
}

func inlineTile(e tileEnv, sql string) *queravuev1.RunTileRequest {
	return &queravuev1.RunTileRequest{SessionId: e.sess.ID, TileId: "tile-7", RootId: workspace.DefaultRootID,
		Source: &queravuev1.TileSource{Connection: "conn-1", Query: &queravuev1.TileSource_Inline{Inline: &queravuev1.InlineQuery{Sql: sql}}}}
}

func savedTile(e tileEnv, path string) *queravuev1.RunTileRequest {
	return &queravuev1.RunTileRequest{SessionId: e.sess.ID, RootId: workspace.DefaultRootID,
		Source: &queravuev1.TileSource{Connection: "Shop", Query: &queravuev1.TileSource_SavedQuery{SavedQuery: &queravuev1.SavedQueryRef{Path: path}}}}
}

func runTile(t *testing.T, e tileEnv, req *queravuev1.RunTileRequest) *queravuev1.RunTileResponse {
	t.Helper()
	resp, err := e.svc.RunTile(context.Background(), req)
	if err != nil {
		t.Fatal(err)
	}
	return resp
}

func TestRunTileReturnsBoundedRows(t *testing.T) {
	for _, production := range []bool{false, true} {
		e := setupTileEnv(t, production)
		resp := runTile(t, e, inlineTile(e, "SELECT status, sum(total) AS total FROM orders GROUP BY status ORDER BY status"))
		if resp.GetError() != nil {
			t.Fatalf("production=%v: %v", production, resp.GetError())
		}
		data := resp.GetData()
		if len(data.GetColumns()) != 2 || len(data.GetRows()) != 2 || data.GetTruncated() || data.GetRowCountSeen() != 2 {
			t.Errorf("production=%v: %v", production, data)
		}
		req := inlineTile(e, "SELECT id FROM orders")
		req.LimitRows = 2
		if data := runTile(t, e, req).GetData(); len(data.GetRows()) != 2 || !data.GetTruncated() {
			t.Errorf("production=%v limit: %v", production, data)
		}
	}
}

func TestRunTileNeverWrites(t *testing.T) {
	e := setupTileEnv(t, true)
	for _, sql := range []string{
		"DELETE FROM orders",
		"SELECT 1; DELETE FROM orders",
		"WITH x AS (DELETE FROM orders RETURNING id) SELECT count(*) FROM x",
		"PRAGMA query_only = OFF",
	} {
		resp := runTile(t, e, inlineTile(e, sql))
		if resp.GetError().GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_READ_ONLY {
			t.Errorf("%q: %v", sql, resp.GetError())
		}
	}
	if n := e.query("SELECT count(*) FROM orders"); n != 3 {
		t.Fatalf("orders = %d after refused tiles, want 3", n)
	}
	e.query("INSERT INTO orders (status, total) VALUES ('open', 1)")
}

func TestRunTileResolvesSavedQueries(t *testing.T) {
	e := setupTileEnv(t, false)
	write := func(name, content string) {
		if err := os.WriteFile(filepath.Join(e.root, name), []byte(content), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	write("paid.sql", "-- title: Paid\n-- connection: Shop\nSELECT count(*) AS n FROM orders WHERE status = 'paid';\n")
	write("purge.sql", "DELETE FROM orders;")
	write("orders.mongo.js", "db.orders.find()")

	if resp := runTile(t, e, savedTile(e, "paid.sql")); resp.GetError() != nil || resp.GetData().GetRows()[0].GetValues()[0].GetIntValue() != 2 {
		t.Errorf("saved query: %v", resp)
	}
	for _, tc := range []struct {
		path string
		want queravuev1.DashboardErrorKind
	}{
		{"purge.sql", queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_READ_ONLY},
		{"missing.sql", queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND},
		{"../outside.sql", queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID},
		{"orders.mongo.js", queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE},
	} {
		if got := runTile(t, e, savedTile(e, tc.path)).GetError().GetKind(); got != tc.want {
			t.Errorf("%s: kind %v, want %v", tc.path, got, tc.want)
		}
	}
}

func TestRunTileChecksTheConnectionAndSession(t *testing.T) {
	e := setupTileEnv(t, false)
	req := inlineTile(e, "SELECT 1")
	req.Source.Connection = "other"
	if got := runTile(t, e, req).GetError().GetKind(); got != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID {
		t.Errorf("other connection: %v", got)
	}
	req = inlineTile(e, "SELECT 1")
	req.Source.Query = nil
	if got := runTile(t, e, req).GetError().GetKind(); got != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID {
		t.Errorf("no query: %v", got)
	}
	if err := e.conns.Delete(context.Background(), "conn-1"); err != nil {
		t.Fatal(err)
	}
	if got := runTile(t, e, inlineTile(e, "SELECT 1")).GetError().GetKind(); got != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND {
		t.Errorf("deleted profile: %v", got)
	}
	req = inlineTile(e, "SELECT 1")
	req.SessionId = "nope"
	if _, err := e.svc.RunTile(context.Background(), req); err == nil {
		t.Error("unknown session: no error")
	}
}

func TestRunTileLogsNoSQLOrValues(t *testing.T) {
	e := setupTileEnv(t, false)
	e.query("INSERT INTO orders (status, total) VALUES ('canary-value-4711', 1)")
	runTile(t, e, inlineTile(e, "SELECT status AS canary_column FROM orders WHERE status LIKE 'canary%'"))
	runTile(t, e, inlineTile(e, "SELECT nope_canary FROM orders"))
	logs := e.logs.String()
	for _, secret := range []string{"canary-value-4711", "canary_column", "nope_canary", "SELECT"} {
		if strings.Contains(logs, secret) {
			t.Errorf("log holds %q:\n%s", secret, logs)
		}
	}
	if !strings.Contains(logs, "tile_id=tile-7") {
		t.Errorf("log lacks the tile id:\n%s", logs)
	}
}
