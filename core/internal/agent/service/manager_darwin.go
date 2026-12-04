//go:build darwin

package service

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
)

// DefaultLabel is the launchd label and the plist's file name.
const DefaultLabel = "com.queravue.agent"

const launchctl = "/bin/launchctl"

type launchd struct {
	fx    Effects
	label string
	dir   string
	uid   int
}

// New returns the launchd Manager for label.
func New(label string, fx Effects) (Manager, error) {
	if err := ValidateLabel(label); err != nil {
		return nil, err
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return nil, fmt.Errorf("service: locate home dir: %w", err)
	}
	return &launchd{fx: fx, label: label, dir: filepath.Join(home, "Library", "LaunchAgents"), uid: os.Getuid()}, nil
}

func (l *launchd) plist() string  { return filepath.Join(l.dir, l.label+".plist") }
func (l *launchd) domain() string { return fmt.Sprintf("gui/%d", l.uid) }
func (l *launchd) target() string { return l.domain() + "/" + l.label }

func (l *launchd) Install(ctx context.Context, spec Spec) error {
	spec.Label = l.label
	data, err := RenderPlist(spec)
	if err != nil {
		return err
	}
	_, _ = l.fx.Run(ctx, launchctl, "bootout", l.target())
	if err := l.fx.WriteFile(l.plist(), data, 0o644); err != nil {
		return err
	}
	if out, err := l.fx.Run(ctx, launchctl, "bootstrap", l.domain(), l.plist()); err != nil {
		_ = l.fx.Remove(l.plist())
		return commandError("launchctl bootstrap", out, err)
	}
	return nil
}

func (l *launchd) Uninstall(ctx context.Context) error {
	_, _ = l.fx.Run(ctx, launchctl, "bootout", l.target())
	return l.fx.Remove(l.plist())
}

func (l *launchd) Start(ctx context.Context) error {
	if out, err := l.fx.Run(ctx, launchctl, "kickstart", l.target()); err != nil {
		return commandError("launchctl kickstart", out, err)
	}
	return nil
}

func (l *launchd) Stop(ctx context.Context) error {
	if out, err := l.fx.Run(ctx, launchctl, "kill", "SIGTERM", l.target()); err != nil {
		return commandError("launchctl kill", out, err)
	}
	return nil
}

func (l *launchd) State(context.Context) (State, error) {
	if _, err := os.Stat(l.plist()); err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return NotRegistered, nil
		}
		return NotRegistered, fmt.Errorf("service: stat %s: %w", l.plist(), err)
	}
	return Registered, nil
}
