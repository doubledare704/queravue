package service

import (
	"context"
	"fmt"
	"os"
	"os/exec"
)

// Process is the --mode=process Manager: no OS registration, a detached child
// that tests and CI start and stop themselves.
type Process struct {
	StateDir string
	Spec     Spec
}

// Install implements Manager; the install record is the whole registration.
func (Process) Install(context.Context, Spec) error { return nil }

// Uninstall implements Manager.
func (Process) Uninstall(context.Context) error { return nil }

// Stop implements Manager; `agent stop` ends the child over gRPC.
func (Process) Stop(context.Context) error { return nil }

// Start implements Manager.
func (p Process) Start(context.Context) error {
	//nolint:gosec // runs the binary that ran `agent install`
	cmd := exec.Command(p.Spec.Binary, p.Spec.Args...)
	detach(cmd)
	if err := cmd.Start(); err != nil {
		return fmt.Errorf("service: start detached agent: %w", err)
	}
	if err := cmd.Process.Release(); err != nil {
		return fmt.Errorf("service: release detached agent: %w", err)
	}
	return nil
}

// State implements Manager.
func (p Process) State(context.Context) (State, error) {
	if _, err := os.Stat(RecordPath(p.StateDir)); err != nil {
		return NotRegistered, nil
	}
	return Registered, nil
}
