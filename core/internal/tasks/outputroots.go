package tasks

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"

	"github.com/google/uuid"

	"github.com/doubledare704/queravue/core/internal/atomicfile"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

const outputRootsFile = "output_roots.json"

// DefaultOutputRootID is the id of the root that exists until the user sets others.
const DefaultOutputRootID = "default"

// OutputRoot is a directory jobs may read and write.
type OutputRoot struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	Path string `json:"path"`
}

type outputRootsFileBody struct {
	Version int          `json:"version"`
	Roots   []OutputRoot `json:"roots"`
}

// OutputRoots is the approved list of directories (ADR 0029 §7). Core never
// opens a job path that is not under one of them.
type OutputRoots struct {
	path        string
	defaultPath string

	mu    sync.Mutex
	roots []OutputRoot
	ready bool
}

// NewOutputRoots stores the list in configDir. defaultPath is the directory of
// the default root; empty means ~/Queravue/exports.
func NewOutputRoots(configDir, defaultPath string) *OutputRoots {
	return &OutputRoots{path: filepath.Join(configDir, outputRootsFile), defaultPath: defaultPath}
}

// DefaultOutputRootPath is ~/Queravue/exports.
func DefaultOutputRootPath() (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", fmt.Errorf("tasks: locate home directory: %w", err)
	}
	return filepath.Join(home, "Queravue", "exports"), nil
}

func (r *OutputRoots) load() error {
	if r.ready {
		return nil
	}
	data, err := os.ReadFile(r.path)
	switch {
	case err == nil:
		var body outputRootsFileBody
		if err := json.Unmarshal(data, &body); err != nil {
			return fmt.Errorf("tasks: parse %s: %w", r.path, err)
		}
		r.roots = body.Roots
	case errors.Is(err, os.ErrNotExist):
		dir := r.defaultPath
		if dir == "" {
			if dir, err = DefaultOutputRootPath(); err != nil {
				return err
			}
		}
		r.roots = []OutputRoot{{ID: DefaultOutputRootID, Name: "Exports", Path: dir}}
	default:
		return fmt.Errorf("tasks: read %s: %w", r.path, err)
	}
	r.ready = true
	return nil
}

// Roots returns the approved directories.
func (r *OutputRoots) Roots() ([]OutputRoot, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if err := r.load(); err != nil {
		return nil, err
	}
	return append([]OutputRoot(nil), r.roots...), nil
}

// SetRoots replaces the list. Paths must be absolute and unique; entries
// without an id get one. Directories are created.
func (r *OutputRoots) SetRoots(roots []OutputRoot) ([]OutputRoot, error) {
	out := make([]OutputRoot, 0, len(roots))
	seenPath, seenID := map[string]bool{}, map[string]bool{}
	for _, root := range roots {
		if !filepath.IsAbs(root.Path) {
			return nil, &RunError{Kind: ErrorPathEscapesRoot, Message: "an output folder must be an absolute path"}
		}
		root.Path = filepath.Clean(root.Path)
		if root.ID == "" {
			root.ID = uuid.NewString()
		}
		if root.Name == "" {
			root.Name = filepath.Base(root.Path)
		}
		if seenPath[root.Path] || seenID[root.ID] {
			return nil, &RunError{Kind: ErrorMapping, Message: "duplicate output folder: " + root.Path}
		}
		seenPath[root.Path], seenID[root.ID] = true, true
		out = append(out, root)
	}
	for _, root := range out {
		if err := os.MkdirAll(root.Path, 0o750); err != nil {
			return nil, fmt.Errorf("tasks: create output folder: %w", err)
		}
	}
	data, err := json.MarshalIndent(outputRootsFileBody{Version: 1, Roots: out}, "", "  ")
	if err != nil {
		return nil, fmt.Errorf("tasks: encode output roots: %w", err)
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	if err := atomicfile.Write(r.path, data, 0o600); err != nil {
		return nil, fmt.Errorf("tasks: write output roots: %w", err)
	}
	r.roots, r.ready = out, true
	return append([]OutputRoot(nil), out...), nil
}

func (r *OutputRoots) root(id string) (OutputRoot, error) {
	roots, err := r.Roots()
	if err != nil {
		return OutputRoot{}, err
	}
	for _, root := range roots {
		if root.ID == id {
			return root, nil
		}
	}
	return OutputRoot{}, &RunError{Kind: ErrorPathEscapesRoot, Message: "unknown output folder"}
}

// Resolve maps rel under the root to an absolute path that stays inside it,
// creating the root directory when missing.
func (r *OutputRoots) Resolve(rootID, rel string) (string, error) {
	root, err := r.root(rootID)
	if err != nil {
		return "", err
	}
	if err := os.MkdirAll(root.Path, 0o750); err != nil {
		return "", &RunError{Kind: ErrorFileMissing, Message: "the output folder cannot be created"}
	}
	abs, err := workspace.ResolveInRoot(root.Path, rel)
	if err != nil {
		return "", &RunError{Kind: ErrorPathEscapesRoot, Message: "the path leaves the output folder"}
	}
	return abs, nil
}

// Relative returns the slash path of abs under the root, or false when abs is not inside it.
func (r *OutputRoots) Relative(rootID, abs string) (string, bool) {
	root, err := r.root(rootID)
	if err != nil {
		return "", false
	}
	realRoot, err := filepath.EvalSymlinks(root.Path)
	if err != nil {
		return "", false
	}
	rel, err := filepath.Rel(realRoot, abs)
	if err != nil || rel == "." || rel == ".." || filepath.IsAbs(rel) || strings.HasPrefix(rel, ".."+string(filepath.Separator)) {
		return "", false
	}
	return filepath.ToSlash(rel), true
}
