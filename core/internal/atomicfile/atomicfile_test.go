package atomicfile

import (
	"bytes"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"
)

func TestWriteCreatesAndReplacesFile(t *testing.T) {
	dir := t.TempDir()
	target := filepath.Join(dir, "config.json")

	if err := Write(target, []byte(`{"v":1}`), 0o600); err != nil {
		t.Fatalf("first write: %v", err)
	}
	got, err := os.ReadFile(target)
	if err != nil {
		t.Fatalf("read after first write: %v", err)
	}
	if !bytes.Equal(got, []byte(`{"v":1}`)) {
		t.Fatalf("got %q, want %q", got, `{"v":1}`)
	}
	if runtime.GOOS != "windows" {
		info, err := os.Stat(target)
		if err != nil {
			t.Fatalf("stat: %v", err)
		}
		if info.Mode().Perm() != 0o600 {
			t.Fatalf("mode = %o, want 600", info.Mode().Perm())
		}
	}

	if err := Write(target, []byte(`{"v":2}`), 0o644); err != nil {
		t.Fatalf("second write: %v", err)
	}
	got, err = os.ReadFile(target)
	if err != nil {
		t.Fatalf("read after second write: %v", err)
	}
	if !bytes.Equal(got, []byte(`{"v":2}`)) {
		t.Fatalf("got %q, want %q", got, `{"v":2}`)
	}
	if runtime.GOOS != "windows" {
		info, err := os.Stat(target)
		if err != nil {
			t.Fatalf("stat after replace: %v", err)
		}
		if info.Mode().Perm() != 0o644 {
			t.Fatalf("mode = %o, want 644", info.Mode().Perm())
		}
	}

	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatalf("readdir: %v", err)
	}
	for _, e := range entries {
		if strings.HasPrefix(e.Name(), TempPrefix) {
			t.Fatalf("leftover temp file %q", e.Name())
		}
	}
}

func TestWriteCleansUpTempFileOnRenameError(t *testing.T) {
	dir := t.TempDir()
	// Replacing a non-empty directory with a file fails on all platforms.
	target := filepath.Join(dir, "occupied")
	if err := os.MkdirAll(filepath.Join(target, "child"), 0o700); err != nil {
		t.Fatal(err)
	}

	if err := Write(target, []byte("data"), 0o600); err == nil {
		t.Fatal("expected error replacing directory")
	}
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatalf("readdir: %v", err)
	}
	for _, e := range entries {
		if strings.HasPrefix(e.Name(), TempPrefix) {
			t.Fatalf("leftover temp file %q after failed write", e.Name())
		}
	}
}

func TestWriteMissingParentDir(t *testing.T) {
	target := filepath.Join(t.TempDir(), "missing", "file.txt")
	if err := Write(target, []byte("data"), 0o600); err == nil {
		t.Fatal("expected error for missing parent directory")
	}
}
