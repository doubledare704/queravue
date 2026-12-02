package agent

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"time"
)

// ErrAlreadyRunning means another core holds the agent lock.
var ErrAlreadyRunning = errors.New("agent: already running")

// Mode says how a lock holder was started.
type Mode string

// Lock holder modes.
const (
	ModeAgent Mode = "agent"
	ModeChild Mode = "child"
)

// Descriptor is the content of run/agent.json.
type Descriptor struct {
	PID             int       `json:"pid"`
	StartedAt       time.Time `json:"startedAt"`
	Socket          string    `json:"socket"`
	Version         string    `json:"version"`
	ProtocolVersion uint32    `json:"protocolVersion"`
	Binary          string    `json:"binary"`
	Mode            Mode      `json:"mode"`
}

// Instance is the lock holder: it owns run/agent.lock until Release.
type Instance struct {
	dirs Dirs
	lock *os.File
}

// Acquire takes the exclusive agent lock and removes files a dead holder left.
func Acquire(dirs Dirs) (*Instance, error) {
	if err := dirs.EnsureRun(); err != nil {
		return nil, err
	}
	f, err := os.OpenFile(dirs.Lock(), os.O_CREATE|os.O_RDWR, FileMode)
	if err != nil {
		return nil, fmt.Errorf("agent: open lock file: %w", err)
	}
	locked, err := tryLockFile(f)
	if err != nil {
		_ = f.Close()
		return nil, fmt.Errorf("agent: lock: %w", err)
	}
	if !locked {
		_ = f.Close()
		return nil, ErrAlreadyRunning
	}
	removeRunFiles(dirs)
	return &Instance{dirs: dirs, lock: f}, nil
}

// PublishDescriptor writes agent.json atomically.
func (i *Instance) PublishDescriptor(d Descriptor) error {
	data, err := json.MarshalIndent(d, "", "  ")
	if err != nil {
		return fmt.Errorf("agent: encode descriptor: %w", err)
	}
	return writeFileAtomic(i.dirs.Descriptor(), data)
}

// RotateToken writes a new random token to run/agent.token and returns it.
func (i *Instance) RotateToken() (string, error) {
	b := make([]byte, 32)
	if _, err := rand.Read(b); err != nil {
		return "", fmt.Errorf("agent: generate token: %w", err)
	}
	token := hex.EncodeToString(b)
	if err := writeFileAtomic(i.dirs.Token(), []byte(token)); err != nil {
		return "", err
	}
	return token, nil
}

// Release removes the run files and drops the lock.
func (i *Instance) Release() {
	removeRunFiles(i.dirs)
	_ = unlockFile(i.lock)
	_ = i.lock.Close()
}

// Probe reports whether a live core holds the lock. When none does, it removes
// stale run files left by a killed core.
func Probe(dirs Dirs) (bool, error) {
	if _, err := os.Stat(dirs.Lock()); errors.Is(err, os.ErrNotExist) {
		removeRunFiles(dirs)
		return false, nil
	}
	in, err := Acquire(dirs)
	if errors.Is(err, ErrAlreadyRunning) {
		return true, nil
	}
	if err != nil {
		return false, err
	}
	in.Release()
	return false, nil
}

// ReadDescriptor reads run/agent.json.
func ReadDescriptor(dirs Dirs) (Descriptor, error) {
	var d Descriptor
	data, err := os.ReadFile(dirs.Descriptor())
	if err != nil {
		return d, fmt.Errorf("agent: read descriptor: %w", err)
	}
	if err := json.Unmarshal(data, &d); err != nil {
		return d, fmt.Errorf("agent: decode descriptor: %w", err)
	}
	return d, nil
}

// ReadToken reads run/agent.token.
func ReadToken(dirs Dirs) (string, error) {
	data, err := os.ReadFile(dirs.Token())
	if err != nil {
		return "", fmt.Errorf("agent: read token: %w", err)
	}
	return string(data), nil
}

func removeRunFiles(dirs Dirs) {
	for _, p := range []string{dirs.Descriptor(), dirs.Token(), dirs.Socket()} {
		_ = os.Remove(p)
	}
}

func writeFileAtomic(path string, data []byte) error {
	tmp, err := os.CreateTemp(filepath.Dir(path), filepath.Base(path)+".tmp*")
	if err != nil {
		return fmt.Errorf("agent: create temp file: %w", err)
	}
	defer func() { _ = os.Remove(tmp.Name()) }()
	if err := tmp.Chmod(FileMode); err != nil {
		_ = tmp.Close()
		return fmt.Errorf("agent: chmod temp file: %w", err)
	}
	if _, err := tmp.Write(data); err != nil {
		_ = tmp.Close()
		return fmt.Errorf("agent: write temp file: %w", err)
	}
	if err := tmp.Close(); err != nil {
		return fmt.Errorf("agent: close temp file: %w", err)
	}
	if err := os.Rename(tmp.Name(), path); err != nil {
		return fmt.Errorf("agent: replace %s: %w", filepath.Base(path), err)
	}
	return nil
}
