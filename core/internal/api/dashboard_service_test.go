package api

import (
	"context"
	"os"
	"path/filepath"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

func TestDashboardFileRPCsAnswerUnavailableWithoutAWorkspace(t *testing.T) {
	svc := NewDashboardService(nil, nil, nil, nil)
	ctx := context.Background()
	calls := map[string]func() error{
		"LoadDashboard": func() error {
			_, err := svc.LoadDashboard(ctx, &queravuev1.LoadDashboardRequest{})
			return err
		},
		"SaveDashboard": func() error {
			_, err := svc.SaveDashboard(ctx, &queravuev1.SaveDashboardRequest{})
			return err
		},
		"CreateFromStarter": func() error {
			_, err := svc.CreateFromStarter(ctx, &queravuev1.CreateFromStarterRequest{})
			return err
		},
	}
	for name, call := range calls {
		if code := status.Code(call()); code != codes.Unavailable {
			t.Errorf("%s: code = %v, want Unavailable", name, code)
		}
	}
}

func dashboardFixture() *queravuev1.Dashboard {
	return &queravuev1.Dashboard{
		FormatVersion: 1, Title: "Ops", Refresh: &queravuev1.RefreshPolicy{IntervalSeconds: 30},
		Tiles: []*queravuev1.Tile{{
			Id: "t1", Title: "Orders",
			Source: &queravuev1.TileSource{Connection: "conn-1", Query: &queravuev1.TileSource_Inline{Inline: &queravuev1.InlineQuery{Sql: "SELECT 1 AS n"}}},
			Chart:  &queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Kpi{Kpi: &queravuev1.KpiChart{ValueColumn: "n"}}},
			Layout: &queravuev1.Layout{W: 4, H: 2},
		}},
	}
}

func TestDashboardSaveLoadConflictAndForce(t *testing.T) {
	env := setupTileEnv(t, false)
	ctx := context.Background()
	const root, path = workspace.DefaultRootID, "ops.qvdash.json"

	save, err := env.svc.SaveDashboard(ctx, &queravuev1.SaveDashboardRequest{RootId: root, Path: path, Dashboard: dashboardFixture()})
	if err != nil || save.GetError() != nil || save.GetHash() == "" {
		t.Fatalf("save = %v, %v", save, err)
	}
	load, err := env.svc.LoadDashboard(ctx, &queravuev1.LoadDashboardRequest{RootId: root, Path: path})
	if err != nil || load.GetError() != nil || load.GetHash() != save.GetHash() || load.GetDashboard().GetTitle() != "Ops" || load.GetMtime() == nil {
		t.Fatalf("load = %v, %v", load, err)
	}

	if werr := os.WriteFile(filepath.Join(env.root, path), []byte(`{"format_version": 1, "title": "other", "tiles": []}`), 0o600); werr != nil {
		t.Fatal(werr)
	}
	stale, _ := env.svc.SaveDashboard(ctx, &queravuev1.SaveDashboardRequest{RootId: root, Path: path, Dashboard: dashboardFixture(), ExpectedHash: save.GetHash()})
	if stale.GetError().GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_CONFLICT || stale.GetError().GetCurrentHash() == "" {
		t.Fatalf("stale save = %v", stale)
	}
	forced, _ := env.svc.SaveDashboard(ctx, &queravuev1.SaveDashboardRequest{RootId: root, Path: path, Dashboard: dashboardFixture(), ExpectedHash: save.GetHash(), Force: true})
	if forced.GetError() != nil {
		t.Fatalf("forced save = %v", forced)
	}
}

func TestDashboardLoadErrorsAreInBand(t *testing.T) {
	env := setupTileEnv(t, false)
	ctx := context.Background()
	for path, want := range map[string]queravuev1.DashboardErrorKind{
		"missing.qvdash.json": queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND,
		"../x.qvdash.json":    queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID,
		"queries/orders.sql":  queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID,
	} {
		resp, err := env.svc.LoadDashboard(ctx, &queravuev1.LoadDashboardRequest{RootId: workspace.DefaultRootID, Path: path})
		if err != nil || resp.GetError().GetKind() != want {
			t.Errorf("%s: resp = %v, %v; want kind %v", path, resp, err, want)
		}
	}
	if werr := os.WriteFile(filepath.Join(env.root, "future.qvdash.json"), []byte(`{"format_version": 9, "title": "F"}`), 0o600); werr != nil {
		t.Fatal(werr)
	}
	future, _ := env.svc.LoadDashboard(ctx, &queravuev1.LoadDashboardRequest{RootId: workspace.DefaultRootID, Path: "future.qvdash.json"})
	if !future.GetReadOnly() || future.GetError() != nil {
		t.Errorf("future = %v", future)
	}
	refused, _ := env.svc.SaveDashboard(ctx, &queravuev1.SaveDashboardRequest{RootId: workspace.DefaultRootID, Path: "future.qvdash.json", Dashboard: dashboardFixture(), Force: true})
	if refused.GetError().GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION {
		t.Errorf("save over a future file = %v", refused)
	}
}

func TestDashboardStarters(t *testing.T) {
	env := setupTileEnv(t, false)
	ctx := context.Background()
	list, err := env.svc.ListStarters(ctx, &queravuev1.ListStartersRequest{})
	if err != nil || len(list.GetStarters()) != 2 {
		t.Fatalf("starters = %v, %v", list, err)
	}

	wrongEngine, _ := env.svc.CreateFromStarter(ctx, &queravuev1.CreateFromStarterRequest{StarterId: "postgres-activity", ConnectionId: "conn-1", RootId: workspace.DefaultRootID})
	if wrongEngine.GetError().GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE {
		t.Errorf("sqlite connection: %v", wrongEngine)
	}
	missing, _ := env.svc.CreateFromStarter(ctx, &queravuev1.CreateFromStarterRequest{StarterId: "postgres-activity", ConnectionId: "nope", RootId: workspace.DefaultRootID})
	if missing.GetError().GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND {
		t.Errorf("unknown connection: %v", missing)
	}

	reg, err := engine.NewRegistry(sqlite.New())
	if err != nil {
		t.Fatal(err)
	}
	store := connections.NewFileStore(t.TempDir())
	if err = store.Save([]connections.Connection{{ID: "pg-1", Name: "Prod PG", EngineID: "postgres"}}); err != nil {
		t.Fatal(err)
	}
	env.svc.connections = connections.NewService(reg, store, secrets.NewMemory())
	req := &queravuev1.CreateFromStarterRequest{StarterId: "postgres-activity", ConnectionId: "pg-1", RootId: workspace.DefaultRootID, Folder: "boards"}
	created, err := env.svc.CreateFromStarter(ctx, req)
	if err != nil || created.GetError() != nil || created.GetDashboardPath() != "boards/postgresql-activity.qvdash.json" || len(created.GetQueryPaths()) == 0 {
		t.Fatalf("created = %v, %v", created, err)
	}
	again, _ := env.svc.CreateFromStarter(ctx, req)
	if again.GetDashboardPath() != "boards/postgresql-activity-2.qvdash.json" {
		t.Errorf("second create = %v", again)
	}
	load, _ := env.svc.LoadDashboard(ctx, &queravuev1.LoadDashboardRequest{RootId: workspace.DefaultRootID, Path: created.GetDashboardPath()})
	if load.GetError() != nil || load.GetDashboard().GetTiles()[0].GetSource().GetConnection() != "pg-1" {
		t.Errorf("created dashboard does not load: %v", load)
	}
}
