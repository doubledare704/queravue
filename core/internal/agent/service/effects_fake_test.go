package service

import (
	"context"
	"os"
	"path/filepath"
	"strings"
)

type fakeEffects struct {
	commands []string
	written  map[string][]byte
	removed  []string
	failOn   string
}

func newFakeEffects() *fakeEffects { return &fakeEffects{written: map[string][]byte{}} }

func (f *fakeEffects) Run(_ context.Context, name string, args ...string) ([]byte, error) {
	line := name + " " + strings.Join(args, " ")
	f.commands = append(f.commands, line)
	if f.failOn != "" && strings.Contains(line, f.failOn) {
		return []byte("boom"), os.ErrInvalid
	}
	return nil, nil
}

func (f *fakeEffects) WriteFile(path string, data []byte, _ os.FileMode) error {
	f.written[path] = data
	return nil
}

func (f *fakeEffects) WriteTempFile(pattern string, data []byte) (string, error) {
	path := filepath.Join(os.TempDir(), pattern)
	f.written[path] = data
	return path, nil
}

func (f *fakeEffects) Remove(path string) error {
	f.removed = append(f.removed, path)
	return nil
}
