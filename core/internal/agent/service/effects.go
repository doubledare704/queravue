package service

import (
	"context"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

// Effects is everything a Manager does to the machine, so that --dry-run and
// tests can swap it.
type Effects interface {
	Run(ctx context.Context, name string, args ...string) ([]byte, error)
	WriteFile(path string, data []byte, mode os.FileMode) error
	WriteTempFile(pattern string, data []byte) (string, error)
	Remove(path string) error
}

// OSEffects acts for real.
type OSEffects struct{}

// Run implements Effects.
func (OSEffects) Run(ctx context.Context, name string, args ...string) ([]byte, error) {
	//nolint:gosec // name and args are fixed by the Manager implementations, never user input
	out, err := exec.CommandContext(ctx, name, args...).CombinedOutput()
	if err != nil {
		return out, fmt.Errorf("%s: %w", filepath.Base(name), err)
	}
	return out, nil
}

// WriteFile implements Effects.
func (OSEffects) WriteFile(path string, data []byte, mode os.FileMode) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o750); err != nil {
		return fmt.Errorf("service: create %s: %w", filepath.Dir(path), err)
	}
	if err := os.WriteFile(path, data, mode); err != nil {
		return fmt.Errorf("service: write %s: %w", path, err)
	}
	return nil
}

// WriteTempFile implements Effects.
func (OSEffects) WriteTempFile(pattern string, data []byte) (string, error) {
	f, err := os.CreateTemp("", pattern)
	if err != nil {
		return "", fmt.Errorf("service: create temp %s: %w", pattern, err)
	}
	path := f.Name()
	if _, err := f.Write(data); err != nil {
		_ = f.Close()
		_ = os.Remove(path)
		return "", fmt.Errorf("service: write %s: %w", path, err)
	}
	if err := f.Close(); err != nil {
		_ = os.Remove(path)
		return "", fmt.Errorf("service: close %s: %w", path, err)
	}
	return path, nil
}

// Remove implements Effects.
func (OSEffects) Remove(path string) error {
	if err := os.Remove(path); err != nil && !os.IsNotExist(err) {
		return fmt.Errorf("service: remove %s: %w", path, err)
	}
	return nil
}

// DryRunEffects prints what would change and changes nothing.
type DryRunEffects struct{ W io.Writer }

// Run implements Effects.
func (d DryRunEffects) Run(_ context.Context, name string, args ...string) ([]byte, error) {
	return nil, d.print("run: %s %s\n", name, strings.Join(args, " "))
}

// WriteFile implements Effects.
func (d DryRunEffects) WriteFile(path string, data []byte, _ os.FileMode) error {
	return d.print("write: %s\n%s\n", path, data)
}

// WriteTempFile implements Effects.
func (d DryRunEffects) WriteTempFile(pattern string, data []byte) (string, error) {
	path := filepath.Join(os.TempDir(), pattern)
	return path, d.print("write: %s\n%s\n", path, data)
}

// Remove implements Effects.
func (d DryRunEffects) Remove(path string) error {
	return d.print("remove: %s\n", path)
}

func (d DryRunEffects) print(format string, a ...any) error {
	if _, err := fmt.Fprintf(d.W, format, a...); err != nil {
		return fmt.Errorf("service: dry run output: %w", err)
	}
	return nil
}
