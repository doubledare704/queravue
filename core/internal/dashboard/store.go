package dashboard

import (
	"errors"
	pathpkg "path"
	"strings"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

// Store reads and writes dashboard files through the workspace.
type Store struct{ ws *workspace.Service }

// NewStore returns a Store over ws.
func NewStore(ws *workspace.Service) *Store { return &Store{ws: ws} }

// Loaded is a dashboard read from disk.
type Loaded struct {
	Dashboard *queravuev1.Dashboard
	Hash      string
	ModTime   time.Time
	ReadOnly  bool
}

// Saved is the file a Save wrote.
type Saved struct {
	Hash    string
	ModTime time.Time
}

// Load reads and validates a dashboard file. It never writes.
func (s *Store) Load(rootID, path string) (*Loaded, *Error) {
	if err := validateDashboardPath(path); err != nil {
		return nil, err
	}
	f, err := s.ws.Read(rootID, path)
	if err != nil {
		return nil, workspaceFailure(err)
	}
	decoded, derr := Decode([]byte(f.Content))
	if derr != nil {
		return nil, derr
	}
	return &Loaded{Dashboard: decoded.Dashboard, Hash: f.Hash, ModTime: f.ModTime, ReadOnly: decoded.ReadOnly}, nil
}

// Save writes dash atomically. expectedHash is the hash from the last load or
// save, empty for a new file; a file that differs is a CONFLICT unless force.
func (s *Store) Save(rootID, path string, dash *queravuev1.Dashboard, expectedHash string, force bool) (*Saved, *Error) {
	if err := validateDashboardPath(path); err != nil {
		return nil, err
	}
	var refused *Error
	build := func(cur *workspace.File) (string, error) {
		var previous []byte
		if cur != nil {
			previous = []byte(cur.Content)
		}
		out, err := Encode(dash, previous)
		if err != nil {
			refused = err
			return "", err
		}
		return string(out), nil
	}
	check := workspace.WriteCheck{ExpectedHash: expectedHash, MustNotExist: expectedHash == "", Force: force}
	f, err := s.ws.WriteWith(rootID, path, check, build)
	if refused != nil {
		return nil, refused
	}
	if err != nil {
		return nil, workspaceFailure(err)
	}
	return &Saved{Hash: f.Hash, ModTime: f.ModTime}, nil
}

func validateDashboardPath(path string) *Error {
	if !strings.HasSuffix(path, FileSuffix) || pathpkg.Base(path) == FileSuffix {
		return invalid("path: a dashboard file name ends in %s", FileSuffix)
	}
	return nil
}

func workspaceFailure(err error) *Error {
	if typed, ok := errors.AsType[*Error](err); ok {
		return typed
	}
	we, ok := errors.AsType[*workspace.Error](err)
	if !ok {
		return newError(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSPECIFIED, "%v", err)
	}
	out := newError(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSPECIFIED, "%s", we.Msg)
	switch we.Kind {
	case workspace.KindPathEscapesRoot:
		out.Kind = queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID
	case workspace.KindNotFound:
		out.Kind = queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND
	case workspace.KindTooLarge:
		out.Kind = queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TOO_LARGE
	case workspace.KindConflict:
		out.Kind = queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_CONFLICT
		if we.Current != nil && we.Current.Hash != "too-large" {
			out.CurrentHash = we.Current.Hash
		}
	}
	return out
}
