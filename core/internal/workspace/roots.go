package workspace

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"github.com/google/uuid"

	"github.com/doubledare704/queravue/core/internal/atomicfile"
)

const (
	settingsFile   = "workspace.json"
	headerReadSize = 8 << 10
)

// DefaultRootPath returns ~/Queravue/workspace.
func DefaultRootPath() (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", fmt.Errorf("workspace: locate home directory: %w", err)
	}
	return filepath.Join(home, "Queravue", "workspace"), nil
}

type settings struct {
	Version int    `json:"version"`
	Roots   []Root `json:"roots"`
}

func (s *Service) settingsPath() string { return filepath.Join(s.opt.ConfigDir, settingsFile) }

func (s *Service) load() error {
	if s.ready {
		return nil
	}
	b, err := os.ReadFile(s.settingsPath())
	switch {
	case err == nil:
		var f settings
		if err := json.Unmarshal(b, &f); err != nil {
			return fmt.Errorf("workspace: parse %s: %w", s.settingsPath(), err)
		}
		s.roots = f.Roots
	case errors.Is(err, os.ErrNotExist):
		path := s.opt.DefaultRoot
		if path == "" {
			if path, err = DefaultRootPath(); err != nil {
				return err
			}
		}
		s.roots = []Root{{ID: DefaultRootID, Name: "Workspace", Path: path}}
	default:
		return fmt.Errorf("workspace: read %s: %w", s.settingsPath(), err)
	}
	for _, r := range s.roots {
		if err := os.MkdirAll(r.Path, 0o750); err != nil {
			return fmt.Errorf("workspace: create %s: %w", r.Path, err)
		}
	}
	s.ready = true
	return nil
}

// Roots returns the configured roots.
func (s *Service) Roots() ([]Root, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.load(); err != nil {
		return nil, err
	}
	return append([]Root(nil), s.roots...), nil
}

// SetRoots replaces the roots. Entries without an id get one; folders are
// created. At least one root is required and paths must be absolute and
// unique.
func (s *Service) SetRoots(roots []Root) ([]Root, error) {
	if len(roots) == 0 {
		return nil, newError(KindIO, "at least one workspace folder is required", nil)
	}
	out := make([]Root, 0, len(roots))
	seenPath, seenID := map[string]bool{}, map[string]bool{}
	for _, r := range roots {
		if !filepath.IsAbs(r.Path) {
			return nil, newError(KindIO, "workspace folder must be an absolute path: "+r.Path, nil)
		}
		r.Path = filepath.Clean(r.Path)
		if r.ID == "" {
			r.ID = uuid.NewString()
		}
		if r.Name == "" {
			r.Name = filepath.Base(r.Path)
		}
		if seenPath[r.Path] || seenID[r.ID] {
			return nil, newError(KindAlreadyExists, "duplicate workspace folder: "+r.Path, nil)
		}
		seenPath[r.Path], seenID[r.ID] = true, true
		if err := os.MkdirAll(r.Path, 0o750); err != nil {
			return nil, newError(KindIO, "cannot create "+r.Path, err)
		}
		out = append(out, r)
	}
	b, err := json.MarshalIndent(settings{Version: 1, Roots: out}, "", "  ")
	if err != nil {
		return nil, fmt.Errorf("workspace: encode settings: %w", err)
	}
	if err := os.MkdirAll(s.opt.ConfigDir, 0o750); err != nil {
		return nil, fmt.Errorf("workspace: create config dir: %w", err)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := atomicfile.Write(s.settingsPath(), b, 0o644); err != nil {
		return nil, fmt.Errorf("workspace: write settings: %w", err)
	}
	s.roots, s.ready = out, true
	return append([]Root(nil), out...), nil
}

func (s *Service) root(id string) (Root, error) {
	roots, err := s.Roots()
	if err != nil {
		return Root{}, err
	}
	for _, r := range roots {
		if r.ID == id {
			return r, nil
		}
	}
	return Root{}, newError(KindNotFound, "unknown workspace folder", nil)
}

func (s *Service) locate(rootID, rel string) (Root, string, error) {
	r, err := s.root(rootID)
	if err != nil {
		return r, "", err
	}
	abs, err := resolve(r.Path, rel)
	return r, abs, err
}

// ListTree lists one directory, folders first, then by name.
func (s *Service) ListTree(rootID, rel string) ([]Entry, error) {
	r, abs, err := s.locate(rootID, rel)
	if err != nil {
		return nil, err
	}
	realRoot, err := filepath.EvalSymlinks(r.Path)
	if err != nil {
		return nil, newError(KindNotFound, "workspace folder not found", err)
	}
	dirEntries, err := os.ReadDir(abs)
	if err != nil {
		return nil, ioError("list "+rel, err)
	}
	out := make([]Entry, 0, len(dirEntries))
	for _, de := range dirEntries {
		if ignoredName(de.Name()) {
			continue
		}
		entryPath := filepath.Join(abs, de.Name())
		if de.Type()&fs.ModeSymlink != 0 {
			target, err := filepath.EvalSymlinks(entryPath)
			if err != nil || !within(realRoot, target) {
				continue
			}
		}
		info, err := os.Stat(entryPath)
		if err != nil {
			continue
		}
		e := Entry{Name: de.Name(), IsDir: info.IsDir(), Size: info.Size(), ModTime: info.ModTime()}
		if !e.IsDir {
			e.Kind = KindOf(e.Name)
			if e.Kind == KindSQL || e.Kind == KindMongo {
				e.Meta = readMeta(entryPath, e.Kind)
			}
		}
		out = append(out, e)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].IsDir != out[j].IsDir {
			return out[i].IsDir
		}
		return strings.ToLower(out[i].Name) < strings.ToLower(out[j].Name)
	})
	return out, nil
}

func readMeta(path string, k Kind) Meta {
	f, err := os.Open(path) //nolint:gosec // path is resolved inside the workspace root
	if err != nil {
		return Meta{}
	}
	defer func() { _ = f.Close() }()
	buf := make([]byte, headerReadSize)
	n, _ := io.ReadFull(f, buf)
	return ParseHeader(k, string(buf[:n]))
}
