// Package workspace stores saved queries and scripts as plain files in
// user-chosen folders. See docs/adr/0011-workspace-saved-queries.md.
package workspace

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/doubledare704/queravue/core/internal/atomicfile"
)

// Defaults.
const (
	DefaultMaxFileSize = 2 << 20
	DefaultRootID      = "default"
)

// Root is a workspace folder.
type Root struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	Path string `json:"path"`
}

// Entry is one file or folder of a directory listing.
type Entry struct {
	Name    string
	IsDir   bool
	Kind    Kind
	Size    int64
	ModTime time.Time
	Meta    Meta
}

// File is a file read from disk.
type File struct {
	Content string
	ModTime time.Time
	Hash    string
	Meta    Meta
	Kind    Kind
}

// Options configures a Service.
type Options struct {
	ConfigDir        string
	DefaultRoot      string
	MaxFileSize      int64
	DebounceInterval time.Duration
}

// Service manages workspace roots and the files inside them.
type Service struct {
	opt Options

	mu    sync.Mutex
	roots []Root
	ready bool

	writeMu sync.Mutex

	ownMu  sync.Mutex
	ownOps map[string]time.Time
	hashes map[string]writtenHash
	subs   map[int]chan renameEvent
	nextID int
}

// NewService returns a Service. Roots are loaded on first use.
func NewService(opt Options) *Service {
	if opt.MaxFileSize <= 0 {
		opt.MaxFileSize = DefaultMaxFileSize
	}
	if opt.DebounceInterval <= 0 {
		opt.DebounceInterval = 200 * time.Millisecond
	}
	return &Service{opt: opt, ownOps: map[string]time.Time{}, hashes: map[string]writtenHash{}, subs: map[int]chan renameEvent{}}
}

func hashOf(b []byte) string {
	sum := sha256.Sum256(b)
	return hex.EncodeToString(sum[:])
}

func ioError(what string, err error) error {
	switch {
	case errors.Is(err, os.ErrNotExist):
		return newError(KindNotFound, what+": not found", err)
	case errors.Is(err, os.ErrExist):
		return newError(KindAlreadyExists, what+": already exists", err)
	}
	return newError(KindIO, what+": "+err.Error(), err)
}

func (s *Service) readAbs(abs, what string) (*File, error) {
	info, err := os.Stat(abs)
	if err != nil {
		return nil, ioError(what, err)
	}
	if info.IsDir() {
		return nil, newError(KindIO, what+" is a folder", nil)
	}
	if info.Size() > s.opt.MaxFileSize {
		return nil, newError(KindTooLarge, fmt.Sprintf("%s is larger than %d bytes", what, s.opt.MaxFileSize), nil)
	}
	b, err := os.ReadFile(abs) //nolint:gosec // abs is resolved inside the workspace root
	if err != nil {
		return nil, ioError(what, err)
	}
	kind := KindOf(abs)
	text := string(b)
	return &File{Content: text, ModTime: info.ModTime(), Hash: hashOf(b), Kind: kind, Meta: ParseHeader(kind, text)}, nil
}

// Read returns a file.
func (s *Service) Read(rootID, rel string) (*File, error) {
	_, abs, err := s.locate(rootID, rel)
	if err != nil {
		return nil, err
	}
	return s.readAbs(abs, rel)
}

// WriteCheck is the optimistic-concurrency guard of Write. If ExpectedHash is
// set it alone decides; otherwise a set ExpectedMtime decides. Force skips it.
type WriteCheck struct {
	ExpectedMtime time.Time
	ExpectedHash  string
	// MustNotExist makes any existing file a conflict; ExpectedHash and
	// ExpectedMtime take precedence.
	MustNotExist bool
	Force        bool
}

func (c WriteCheck) active() bool {
	return !c.Force && (c.ExpectedHash != "" || !c.ExpectedMtime.IsZero() || c.MustNotExist)
}

func (c WriteCheck) conflicts(cur *File) bool {
	if c.ExpectedHash == "" && c.ExpectedMtime.IsZero() {
		return cur != nil
	}
	if cur == nil {
		return true
	}
	if c.ExpectedHash != "" {
		return cur.Hash != c.ExpectedHash
	}
	return !cur.ModTime.Equal(c.ExpectedMtime)
}

// Write replaces a file atomically. On a failed check it returns a
// KindConflict error carrying the current file (nil if deleted).
func (s *Service) Write(rootID, rel, content string, check WriteCheck) (*File, error) {
	if int64(len(content)) > s.opt.MaxFileSize {
		return nil, newError(KindTooLarge, fmt.Sprintf("content is larger than %d bytes", s.opt.MaxFileSize), nil)
	}
	return s.WriteWith(rootID, rel, check, func(*File) (string, error) { return content, nil })
}

// WriteWith is Write with the content built from the file it replaces, read
// under the same lock as the check. cur is nil if the file does not exist.
func (s *Service) WriteWith(rootID, rel string, check WriteCheck, build func(cur *File) (string, error)) (*File, error) {
	_, abs, err := s.locate(rootID, rel)
	if err != nil {
		return nil, err
	}
	s.writeMu.Lock()
	defer s.writeMu.Unlock()
	mode := os.FileMode(0o644)
	cur, readErr := s.readAbs(abs, rel)
	var typed *Error
	switch {
	case readErr == nil:
		if info, err := os.Stat(abs); err == nil {
			mode = info.Mode().Perm()
		}
	case errors.As(readErr, &typed) && typed.Kind == KindNotFound:
		cur = nil
	case errors.As(readErr, &typed) && typed.Kind == KindTooLarge:
		cur = &File{Hash: "too-large"}
	default:
		return nil, readErr
	}
	if check.active() && check.conflicts(cur) {
		e := newError(KindConflict, rel+" changed on disk", nil)
		e.Current = cur
		return nil, e
	}
	content, err := build(cur)
	if err != nil {
		return nil, err
	}
	if int64(len(content)) > s.opt.MaxFileSize {
		return nil, newError(KindTooLarge, fmt.Sprintf("content is larger than %d bytes", s.opt.MaxFileSize), nil)
	}
	if err := os.MkdirAll(filepath.Dir(abs), 0o750); err != nil {
		return nil, ioError("write "+rel, err)
	}
	s.beginOwnWrite(abs)
	if err := atomicfile.Write(abs, []byte(content), mode); err != nil {
		return nil, ioError("write "+rel, err)
	}
	s.noteWrite(abs, hashOf([]byte(content)))
	return s.readAbs(abs, rel)
}

// Create makes a new file with content, or a folder. It fails with
// KindAlreadyExists if the path exists.
func (s *Service) Create(rootID, rel string, isDir bool, content string) (*File, error) {
	if strings.Trim(rel, "/") == "" {
		return nil, newError(KindAlreadyExists, "the workspace folder already exists", nil)
	}
	if int64(len(content)) > s.opt.MaxFileSize {
		return nil, newError(KindTooLarge, fmt.Sprintf("content is larger than %d bytes", s.opt.MaxFileSize), nil)
	}
	_, abs, err := s.locate(rootID, rel)
	if err != nil {
		return nil, err
	}
	s.writeMu.Lock()
	defer s.writeMu.Unlock()
	if _, err := os.Lstat(abs); err == nil {
		return nil, newError(KindAlreadyExists, rel+" already exists", nil)
	}
	if err := os.MkdirAll(filepath.Dir(abs), 0o750); err != nil {
		return nil, ioError("create "+rel, err)
	}
	if isDir {
		if err := os.Mkdir(abs, 0o750); err != nil {
			return nil, ioError("create "+rel, err)
		}
		s.noteOp(abs)
		return nil, nil
	}
	s.beginOwnWrite(abs)
	f, err := os.OpenFile(abs, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o644) //nolint:gosec // abs is resolved inside the workspace root
	if err != nil {
		return nil, ioError("create "+rel, err)
	}
	_, werr := f.WriteString(content)
	if cerr := f.Close(); werr == nil {
		werr = cerr
	}
	if werr != nil {
		_ = os.Remove(abs)
		return nil, ioError("create "+rel, werr)
	}
	s.noteWrite(abs, hashOf([]byte(content)))
	return s.readAbs(abs, rel)
}

// Rename renames or moves a file or folder inside one root. Missing parent
// folders of the target are created.
func (s *Service) Rename(rootID, from, to string) error {
	r, src, err := s.locate(rootID, from)
	if err != nil {
		return err
	}
	_, dst, err := s.locate(rootID, to)
	if err != nil {
		return err
	}
	realRoot, _ := filepath.EvalSymlinks(r.Path)
	if src == realRoot || dst == realRoot {
		return newError(KindIO, "the workspace folder cannot be renamed", nil)
	}
	if within(src, dst) {
		return newError(KindIO, "cannot move a folder into itself", nil)
	}
	s.writeMu.Lock()
	defer s.writeMu.Unlock()
	if _, err := os.Lstat(src); err != nil {
		return ioError(from, err)
	}
	if _, err := os.Lstat(dst); err == nil {
		return newError(KindAlreadyExists, to+" already exists", nil)
	}
	if err := os.MkdirAll(filepath.Dir(dst), 0o750); err != nil {
		return ioError("rename "+from, err)
	}
	if err := os.Rename(src, dst); err != nil {
		return ioError("rename "+from, err)
	}
	s.noteOp(src)
	s.noteOp(dst)
	s.publishRename(rootID, relTo(realRoot, src), relTo(realRoot, dst), dst)
	return nil
}

// Delete removes a file, or a folder with its contents.
func (s *Service) Delete(rootID, rel string) error {
	r, abs, err := s.locate(rootID, rel)
	if err != nil {
		return err
	}
	realRoot, _ := filepath.EvalSymlinks(r.Path)
	if abs == realRoot {
		return newError(KindIO, "the workspace folder cannot be deleted", nil)
	}
	s.writeMu.Lock()
	defer s.writeMu.Unlock()
	if _, err := os.Lstat(abs); err != nil {
		return ioError(rel, err)
	}
	if err := os.RemoveAll(abs); err != nil {
		return ioError("delete "+rel, err)
	}
	s.noteOp(abs)
	s.ownMu.Lock()
	delete(s.hashes, abs)
	s.ownMu.Unlock()
	return nil
}
