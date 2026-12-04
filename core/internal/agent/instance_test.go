package agent

import (
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func newDirs(t *testing.T) Dirs { return NewDirs(t.TempDir(), "") }

func TestAcquireIsExclusive(t *testing.T) {
	dirs := newDirs(t)
	first, err := Acquire(dirs)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := Acquire(dirs); !errors.Is(err, ErrAlreadyRunning) {
		t.Fatalf("second Acquire err = %v, want ErrAlreadyRunning", err)
	}
	first.Release()
	again, err := Acquire(dirs)
	if err != nil {
		t.Fatalf("Acquire after Release: %v", err)
	}
	again.Release()
}

func TestRunDirIsPrivate(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("POSIX modes")
	}
	dirs := newDirs(t)
	in, err := Acquire(dirs)
	if err != nil {
		t.Fatal(err)
	}
	defer in.Release()
	fi, err := os.Stat(dirs.Run())
	if err != nil {
		t.Fatal(err)
	}
	if got := fi.Mode().Perm(); got != RunDirMode {
		t.Errorf("run dir mode = %o, want %o", got, RunDirMode)
	}
}

func TestTokenFileModeAndRotation(t *testing.T) {
	dirs := newDirs(t)
	in, err := Acquire(dirs)
	if err != nil {
		t.Fatal(err)
	}
	defer in.Release()
	first, err := in.RotateToken()
	if err != nil {
		t.Fatal(err)
	}
	second, err := in.RotateToken()
	if err != nil {
		t.Fatal(err)
	}
	if first == second || len(second) < 32 {
		t.Fatalf("tokens %q and %q: want distinct and at least 128 bits", first, second)
	}
	if runtime.GOOS != "windows" {
		fi, err := os.Stat(dirs.Token())
		if err != nil {
			t.Fatal(err)
		}
		if got := fi.Mode().Perm(); got != FileMode {
			t.Errorf("token mode = %o, want %o", got, FileMode)
		}
	}
	if got, err := ReadToken(dirs); err != nil || got != second {
		t.Errorf("ReadToken = %q, %v; want %q", got, err, second)
	}
	leftovers, _ := filepath.Glob(filepath.Join(dirs.Run(), "*.tmp*"))
	if len(leftovers) != 0 {
		t.Errorf("temp files left behind: %v", leftovers)
	}
}

func TestStaleFilesRemovedByNextAcquire(t *testing.T) {
	dirs := newDirs(t)
	if err := dirs.EnsureRun(); err != nil {
		t.Fatal(err)
	}
	for _, p := range []string{dirs.Descriptor(), dirs.Token(), dirs.Socket()} {
		if err := os.WriteFile(p, []byte("stale"), FileMode); err != nil {
			t.Fatal(err)
		}
	}
	in, err := Acquire(dirs)
	if err != nil {
		t.Fatal(err)
	}
	defer in.Release()
	for _, p := range []string{dirs.Descriptor(), dirs.Token(), dirs.Socket()} {
		if _, err := os.Stat(p); !errors.Is(err, os.ErrNotExist) {
			t.Errorf("%s survived Acquire: %v", filepath.Base(p), err)
		}
	}
}

func TestProbe(t *testing.T) {
	dirs := newDirs(t)
	if running, err := Probe(dirs); err != nil || running {
		t.Fatalf("Probe on empty dir = %v, %v", running, err)
	}
	in, err := Acquire(dirs)
	if err != nil {
		t.Fatal(err)
	}
	if err := in.PublishDescriptor(Descriptor{PID: 1, Mode: ModeAgent}); err != nil {
		t.Fatal(err)
	}
	if running, err := Probe(dirs); err != nil || !running {
		t.Fatalf("Probe while held = %v, %v", running, err)
	}
	if d, err := ReadDescriptor(dirs); err != nil || d.PID != 1 {
		t.Fatalf("descriptor = %+v, %v", d, err)
	}
	in.Release()
}

func TestDefaultDirsUseOnlyStateDirOnWindowsAndDarwin(t *testing.T) {
	env := map[string]string{"XDG_RUNTIME_DIR": "/run/user/1", "TMPDIR": "/tmp/x", "SSH_AUTH_SOCK": "/s"}
	dirs, err := DefaultDirs(func(k string) string { return env[k] })
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(dirs.Run(), "/tmp/x") || strings.Contains(dirs.Socket(), "/s/") {
		t.Errorf("run dir %q derived from unrelated env", dirs.Run())
	}
	if runtime.GOOS != "linux" && !strings.HasPrefix(dirs.Run(), dirs.State) {
		t.Errorf("run dir %q not under state dir %q", dirs.Run(), dirs.State)
	}
	if runtime.GOOS == "linux" && dirs.Run() != "/run/user/1/queravue" {
		t.Errorf("linux run dir = %q", dirs.Run())
	}
}

func TestRotatingFile(t *testing.T) {
	path := filepath.Join(t.TempDir(), "logs", "agent.log")
	r, err := OpenRotatingFile(path, 10, 3)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = r.Close() }()
	for _, line := range []string{"aaaaaaaa\n", "bbbbbbbb\n", "cccccccc\n", "dddddddd\n"} {
		if _, err := r.Write([]byte(line)); err != nil {
			t.Fatal(err)
		}
	}
	want := map[string]string{path: "dddddddd\n", path + ".1": "cccccccc\n", path + ".2": "bbbbbbbb\n"}
	for p, content := range want {
		got, err := os.ReadFile(p)
		if err != nil || string(got) != content {
			t.Errorf("%s = %q, %v; want %q", filepath.Base(p), got, err, content)
		}
	}
	if _, err := os.Stat(path + ".3"); err == nil {
		t.Error("kept more than 3 files")
	}
}

func TestRotatingFileRecoversAfterRotateReopenFailure(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("POSIX unlinking of open log dir required")
	}
	dir := filepath.Join(t.TempDir(), "logs")
	path := filepath.Join(dir, "agent.log")
	r, err := OpenRotatingFile(path, 10, 2)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = r.Close() }()
	if _, err := r.Write([]byte("aaaaaaaa\n")); err != nil {
		t.Fatal(err)
	}
	if err := os.RemoveAll(dir); err != nil {
		t.Fatal(err)
	}
	if _, err := r.Write([]byte("bbbbbbbb\n")); err == nil {
		t.Fatal("expected rotate reopen to fail when log dir is missing")
	}
	if _, err := r.Write([]byte("cccccccc\n")); err == nil || errors.Is(err, os.ErrClosed) {
		t.Fatalf("write while closed err = %v, want open error (not ErrClosed)", err)
	}
	if err := os.MkdirAll(dir, RunDirMode); err != nil {
		t.Fatal(err)
	}
	if _, err := r.Write([]byte("dddddddd\n")); err != nil {
		t.Fatalf("write after recovery: %v", err)
	}
	got, err := os.ReadFile(path)
	if err != nil || string(got) != "dddddddd\n" {
		t.Fatalf("log = %q, %v; want %q", got, err, "dddddddd\n")
	}
	if err := r.Close(); err != nil {
		t.Fatalf("first Close: %v", err)
	}
	if err := r.Close(); err != nil {
		t.Fatalf("second Close: %v", err)
	}
}

func TestLeasesGrace(t *testing.T) {
	var idle atomic.Int32
	idled := make(chan struct{}, 4)
	l := NewLeases(30*time.Millisecond, func() { idle.Add(1); idled <- struct{}{} })

	releaseA := l.Acquire()
	releaseB := l.Acquire()
	releaseA()
	select {
	case <-idled:
		t.Fatal("idle fired while a lease was still held")
	case <-time.After(80 * time.Millisecond):
	}
	releaseB()
	releaseB()
	select {
	case <-idled:
	case <-time.After(2 * time.Second):
		t.Fatal("idle did not fire after the last lease ended")
	}

	releaseC := l.Acquire()
	releaseC()
	releaseD := l.Acquire()
	select {
	case <-idled:
		t.Fatal("idle fired although a lease returned within the grace")
	case <-time.After(80 * time.Millisecond):
	}
	releaseD()
	if n := idle.Load(); n != 1 {
		t.Errorf("idle ran %d times before the final release, want 1", n)
	}
}
