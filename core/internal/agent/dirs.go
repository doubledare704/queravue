package agent

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime"
)

// Dirs locates the agent's files. Every path derives from the state dir, so a
// service environment without HOME, TMPDIR or XDG_* behaves like a terminal.
type Dirs struct {
	State      string
	runtimeDir string
}

// NewDirs returns Dirs rooted at state. A non-empty runtimeDir moves run/
// to runtimeDir/queravue (Linux $XDG_RUNTIME_DIR).
func NewDirs(state, runtimeDir string) Dirs {
	return Dirs{State: state, runtimeDir: runtimeDir}
}

// DefaultDirs returns the per-OS default locations.
func DefaultDirs(getenv func(string) string) (Dirs, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return Dirs{}, fmt.Errorf("agent: locate home dir: %w", err)
	}
	switch runtime.GOOS {
	case "darwin":
		return NewDirs(filepath.Join(home, "Library", "Application Support", "Queravue"), ""), nil
	case "windows":
		base := getenv("LOCALAPPDATA")
		if base == "" {
			base = filepath.Join(home, "AppData", "Local")
		}
		return NewDirs(filepath.Join(base, "Queravue"), ""), nil
	}
	state := getenv("XDG_STATE_HOME")
	if state == "" {
		state = filepath.Join(home, ".local", "state")
	}
	return NewDirs(filepath.Join(state, "Queravue"), getenv("XDG_RUNTIME_DIR")), nil
}

// Run is the directory holding the lock, descriptor, token and socket.
func (d Dirs) Run() string {
	if d.runtimeDir != "" {
		return filepath.Join(d.runtimeDir, "queravue")
	}
	return filepath.Join(d.State, RunDirName)
}

// Lock is the path of agent.lock.
func (d Dirs) Lock() string { return filepath.Join(d.Run(), LockFileName) }

// Descriptor is the path of agent.json.
func (d Dirs) Descriptor() string { return filepath.Join(d.Run(), DescriptorFileName) }

// Token is the path of agent.token.
func (d Dirs) Token() string { return filepath.Join(d.Run(), TokenFileName) }

// Socket is the path of the agent's Unix socket.
func (d Dirs) Socket() string { return filepath.Join(d.Run(), SocketFileName) }

// Log is the path of the agent log file.
func (d Dirs) Log() string { return filepath.Join(d.State, LogDirName, LogFileName) }

// EnsureRun creates run/ with mode 0700 and tightens an existing one.
func (d Dirs) EnsureRun() error {
	if err := os.MkdirAll(d.Run(), RunDirMode); err != nil {
		return fmt.Errorf("agent: create run dir: %w", err)
	}
	if err := os.Chmod(d.Run(), RunDirMode); err != nil {
		return fmt.Errorf("agent: restrict run dir: %w", err)
	}
	return nil
}
