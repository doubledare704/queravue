package dashboard

import (
	"os"
	"path/filepath"
	"testing"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

func newTestStore(t *testing.T) (*Store, string) {
	t.Helper()
	dir := t.TempDir()
	root := filepath.Join(dir, "ws")
	ws := workspace.NewService(workspace.Options{ConfigDir: filepath.Join(dir, "cfg"), DefaultRoot: root, DebounceInterval: 20 * time.Millisecond})
	if _, err := ws.Roots(); err != nil {
		t.Fatal(err)
	}
	return NewStore(ws), root
}

func TestSaveThenLoad(t *testing.T) {
	store, root := newTestStore(t)
	saved, err := store.Save(workspace.DefaultRootID, "boards/ops.qvdash.json", fullDashboard(), "", false)
	if err != nil {
		t.Fatal(err)
	}
	loaded, err := store.Load(workspace.DefaultRootID, "boards/ops.qvdash.json")
	if err != nil || loaded.Hash != saved.Hash || loaded.ReadOnly {
		t.Fatalf("loaded = %+v, %v", loaded, err)
	}
	onDisk, _ := os.ReadFile(filepath.Join(root, "boards", "ops.qvdash.json"))
	goldenCheck(t, "full.qvdash.json", onDisk)
}

func TestLoadNeverWrites(t *testing.T) {
	store, root := newTestStore(t)
	data := []byte(`{"format_version": 1, "title": "messy",   "tiles": []}`)
	path := filepath.Join(root, "a.qvdash.json")
	if err := os.WriteFile(path, data, 0o600); err != nil {
		t.Fatal(err)
	}
	before, _ := os.Stat(path)
	if _, err := store.Load(workspace.DefaultRootID, "a.qvdash.json"); err != nil {
		t.Fatal(err)
	}
	after, _ := os.Stat(path)
	got, _ := os.ReadFile(path)
	if string(got) != string(data) || !after.ModTime().Equal(before.ModTime()) {
		t.Errorf("load touched the file: %q", got)
	}
}

func TestSaveConflictAndForce(t *testing.T) {
	store, root := newTestStore(t)
	const path = "a.qvdash.json"
	first, err := store.Save(workspace.DefaultRootID, path, fullDashboard(), "", false)
	if err != nil {
		t.Fatal(err)
	}

	_, err = store.Save(workspace.DefaultRootID, path, fullDashboard(), "", false)
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_CONFLICT)
	if err.CurrentHash != first.Hash {
		t.Errorf("a new-file save over an existing file: current hash %q, want %q", err.CurrentHash, first.Hash)
	}

	external := []byte(`{"format_version": 1, "title": "edited elsewhere", "tiles": []}`)
	if werr := os.WriteFile(filepath.Join(root, path), external, 0o600); werr != nil {
		t.Fatal(werr)
	}
	_, err = store.Save(workspace.DefaultRootID, path, fullDashboard(), first.Hash, false)
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_CONFLICT)
	if err.CurrentHash != hashHex(external) {
		t.Errorf("current hash = %q", err.CurrentHash)
	}
	if got, _ := os.ReadFile(filepath.Join(root, path)); string(got) != string(external) {
		t.Error("a refused save changed the file")
	}

	if _, err = store.Save(workspace.DefaultRootID, path, fullDashboard(), first.Hash, true); err != nil {
		t.Fatalf("force: %v", err)
	}

	if rmErr := os.Remove(filepath.Join(root, path)); rmErr != nil {
		t.Fatal(rmErr)
	}
	_, err = store.Save(workspace.DefaultRootID, path, fullDashboard(), first.Hash, false)
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_CONFLICT)
	if err.CurrentHash != "" {
		t.Errorf("deleted file: current hash %q, want empty", err.CurrentHash)
	}
}

func TestSaveKeepsUnknownKeysOfTheReplacedFile(t *testing.T) {
	store, root := newTestStore(t)
	data, _ := os.ReadFile(filepath.Join("testdata", "unknown_keys.qvdash.json"))
	if err := os.WriteFile(filepath.Join(root, "a.qvdash.json"), data, 0o600); err != nil {
		t.Fatal(err)
	}
	loaded, err := store.Load(workspace.DefaultRootID, "a.qvdash.json")
	if err != nil {
		t.Fatal(err)
	}
	loaded.Dashboard.Title = "Renamed"
	if _, err = store.Save(workspace.DefaultRootID, "a.qvdash.json", loaded.Dashboard, loaded.Hash, false); err != nil {
		t.Fatal(err)
	}
	got, _ := os.ReadFile(filepath.Join(root, "a.qvdash.json"))
	if !containsAll(string(got), `"x_top": 1`, `"x_tile": "kept"`, `"x_threshold": 7`, "Renamed") {
		t.Errorf("saved:\n%s", got)
	}
}

func TestFutureVersionFileOpensReadOnlyAndRefusesSave(t *testing.T) {
	store, root := newTestStore(t)
	future := []byte(`{"format_version": 2, "title": "Future", "tiles": []}`)
	if err := os.WriteFile(filepath.Join(root, "f.qvdash.json"), future, 0o600); err != nil {
		t.Fatal(err)
	}
	loaded, err := store.Load(workspace.DefaultRootID, "f.qvdash.json")
	if err != nil || !loaded.ReadOnly {
		t.Fatalf("loaded = %+v, %v", loaded, err)
	}
	_, err = store.Save(workspace.DefaultRootID, "f.qvdash.json", fullDashboard(), loaded.Hash, true)
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION)
	if got, _ := os.ReadFile(filepath.Join(root, "f.qvdash.json")); string(got) != string(future) {
		t.Error("a refused save changed the file")
	}
}

func TestPathsOutsideTheRootAreRefused(t *testing.T) {
	store, root := newTestStore(t)
	outside := filepath.Join(filepath.Dir(root), "outside")
	if err := os.MkdirAll(outside, 0o750); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(outside, filepath.Join(root, "link")); err != nil {
		t.Fatal(err)
	}
	for _, p := range []string{"../x.qvdash.json", "/tmp/x.qvdash.json", "link/x.qvdash.json", "a/../../x.qvdash.json"} {
		_, err := store.Save(workspace.DefaultRootID, p, fullDashboard(), "", false)
		wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID)
		_, err = store.Load(workspace.DefaultRootID, p)
		if err == nil {
			t.Errorf("load %s succeeded", p)
		}
	}
	if entries, _ := os.ReadDir(outside); len(entries) != 0 {
		t.Errorf("wrote outside the root: %v", entries)
	}
	_, err := store.Save(workspace.DefaultRootID, "notes.json", fullDashboard(), "", false)
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID)
	_, err = store.Load(workspace.DefaultRootID, "missing.qvdash.json")
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND)
	_, err = store.Load("no-such-root", "a.qvdash.json")
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND)
}

func TestOversizedFileOnDiskIsTooLarge(t *testing.T) {
	store, root := newTestStore(t)
	big := append([]byte(`{"format_version": 1, "title": "`), make([]byte, MaxFileBytes)...)
	for i := len(`{"format_version": 1, "title": "`); i < len(big); i++ {
		big[i] = 'a'
	}
	big = append(big, `"}`...)
	if err := os.WriteFile(filepath.Join(root, "big.qvdash.json"), big, 0o600); err != nil {
		t.Fatal(err)
	}
	_, err := store.Load(workspace.DefaultRootID, "big.qvdash.json")
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TOO_LARGE)
}

func TestDashboardFileNeedsAName(t *testing.T) {
	store, _ := newTestStore(t)
	for _, p := range []string{".qvdash.json", "boards/.qvdash.json"} {
		_, err := store.Save(workspace.DefaultRootID, p, fullDashboard(), "", false)
		wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID)
	}
}
