package dashboard_test

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/dashboard"
	"github.com/doubledare704/queravue/core/internal/dashboard/tilerun"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

var starterDialects = map[string]sqlsplit.Dialect{"postgres-activity": sqlsplit.Postgres, "mysql-activity": sqlsplit.MySQL}

func newStore(t *testing.T) (*dashboard.Store, string) {
	t.Helper()
	dir := t.TempDir()
	root := filepath.Join(dir, "ws")
	ws := workspace.NewService(workspace.Options{ConfigDir: filepath.Join(dir, "cfg"), DefaultRoot: root, DebounceInterval: 20 * time.Millisecond})
	if _, err := ws.Roots(); err != nil {
		t.Fatal(err)
	}
	return dashboard.NewStore(ws), root
}

func TestStartersWriteGuardCleanQueriesAndALoadableDashboard(t *testing.T) {
	for _, starter := range dashboard.Starters() {
		t.Run(starter.GetId(), func(t *testing.T) {
			store, root := newStore(t)
			created, err := store.CreateFromStarter(workspace.DefaultRootID, "boards", starter.GetId(), "conn-1")
			if err != nil {
				t.Fatal(err)
			}
			loaded, err := store.Load(workspace.DefaultRootID, created.DashboardPath)
			if err != nil {
				t.Fatalf("the starter dashboard does not load: %v", err)
			}
			if len(created.QueryPaths) == 0 || len(loaded.Dashboard.GetTiles()) == 0 {
				t.Fatalf("created = %+v", created)
			}
			for _, tile := range loaded.Dashboard.GetTiles() {
				if tile.GetSource().GetConnection() != "conn-1" {
					t.Errorf("tile %s references %q", tile.GetId(), tile.GetSource().GetConnection())
				}
				body, readErr := os.ReadFile(filepath.Join(root, filepath.FromSlash(tile.GetSource().GetSavedQuery().GetPath())))
				if readErr != nil {
					t.Fatalf("tile %s: %v", tile.GetId(), readErr)
				}
				if _, refusal := tilerun.Guard(starterDialects[starter.GetId()], string(body)); refusal != "" {
					t.Errorf("tile %s: guard refuses %q: %s", tile.GetId(), body, refusal)
				}
			}
		})
	}
}

func TestStartersNeverOverwrite(t *testing.T) {
	store, root := newStore(t)
	first, err := store.CreateFromStarter(workspace.DefaultRootID, "", "postgres-activity", "c")
	if err != nil {
		t.Fatal(err)
	}
	mark := filepath.Join(root, filepath.FromSlash(first.QueryPaths[0]))
	if werr := os.WriteFile(mark, []byte("SELECT 'mine'"), 0o600); werr != nil {
		t.Fatal(werr)
	}
	second, err := store.CreateFromStarter(workspace.DefaultRootID, "", "postgres-activity", "c")
	if err != nil {
		t.Fatal(err)
	}
	third, err := store.CreateFromStarter(workspace.DefaultRootID, "", "postgres-activity", "c")
	if err != nil {
		t.Fatal(err)
	}
	if first.DashboardPath != "postgresql-activity.qvdash.json" || second.DashboardPath != "postgresql-activity-2.qvdash.json" || third.DashboardPath != "postgresql-activity-3.qvdash.json" {
		t.Errorf("paths = %s, %s, %s", first.DashboardPath, second.DashboardPath, third.DashboardPath)
	}
	if got, _ := os.ReadFile(mark); string(got) != "SELECT 'mine'" {
		t.Errorf("an existing query was overwritten: %q", got)
	}
	for _, p := range second.QueryPaths {
		if !strings.Contains(p, "postgresql-activity-2/") {
			t.Errorf("query %s is not under the suffixed folder", p)
		}
	}
}

func TestStartersSkipANameTakenByAFile(t *testing.T) {
	store, root := newStore(t)
	if err := os.WriteFile(filepath.Join(root, "mysql-activity.qvdash.json"), []byte("{}"), 0o600); err != nil {
		t.Fatal(err)
	}
	created, err := store.CreateFromStarter(workspace.DefaultRootID, "", "mysql-activity", "c")
	if err != nil || created.DashboardPath != "mysql-activity-2.qvdash.json" {
		t.Fatalf("created = %+v, %v", created, err)
	}
	if got, _ := os.ReadFile(filepath.Join(root, "mysql-activity.qvdash.json")); string(got) != "{}" {
		t.Errorf("the existing dashboard was overwritten: %q", got)
	}
}

func TestStarterInputsAreChecked(t *testing.T) {
	store, _ := newStore(t)
	for name, call := range map[string]func() *dashboard.Error{
		"unknown starter": func() *dashboard.Error { _, e := store.CreateFromStarter("default", "", "nope", "c"); return e },
		"escaping folder": func() *dashboard.Error {
			_, e := store.CreateFromStarter("default", "../x", "mysql-activity", "c")
			return e
		},
		"multi-line header": func() *dashboard.Error {
			_, e := store.CreateFromStarter("default", "", "mysql-activity", "a\nb")
			return e
		},
		"unknown root": func() *dashboard.Error { _, e := store.CreateFromStarter("none", "", "mysql-activity", "c"); return e },
	} {
		if e := call(); e == nil {
			t.Errorf("%s: accepted", name)
		}
	}
	_, e := store.CreateFromStarter("default", "", "nope", "c")
	if e.Kind != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND {
		t.Errorf("kind = %v", e.Kind)
	}
}

func TestStartersSkipANameHeldByAFolderOrAHugeFile(t *testing.T) {
	store, root := newStore(t)
	if err := os.Mkdir(filepath.Join(root, "mysql-activity.qvdash.json"), 0o750); err != nil {
		t.Fatal(err)
	}
	huge := make([]byte, workspace.DefaultMaxFileSize+1)
	if err := os.WriteFile(filepath.Join(root, "mysql-activity-2.qvdash.json"), huge, 0o600); err != nil {
		t.Fatal(err)
	}
	created, err := store.CreateFromStarter(workspace.DefaultRootID, "", "mysql-activity", "c")
	if err != nil || created.DashboardPath != "mysql-activity-3.qvdash.json" {
		t.Fatalf("created = %+v, %v", created, err)
	}
}
