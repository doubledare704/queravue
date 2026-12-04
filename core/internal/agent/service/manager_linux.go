//go:build linux

package service

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
)

// DefaultLabel is the systemd unit name without ".service".
const DefaultLabel = "queravue-agent"

type systemdUser struct {
	fx    Effects
	label string
	dir   string
}

// New returns the systemd --user Manager for label.
func New(label string, fx Effects) (Manager, error) {
	if err := ValidateLabel(label); err != nil {
		return nil, err
	}
	config, err := os.UserConfigDir()
	if err != nil {
		return nil, fmt.Errorf("service: locate config dir: %w", err)
	}
	return &systemdUser{fx: fx, label: label, dir: filepath.Join(config, "systemd", "user")}, nil
}

func (s *systemdUser) unitName() string { return s.label + ".service" }
func (s *systemdUser) unitPath() string { return filepath.Join(s.dir, s.unitName()) }

func (s *systemdUser) systemctl(ctx context.Context, op string, args ...string) error {
	out, err := s.fx.Run(ctx, "systemctl", append([]string{"--user"}, args...)...)
	if err != nil {
		return commandError("systemctl "+op, out, err)
	}
	return nil
}

func (s *systemdUser) Install(ctx context.Context, spec Spec) error {
	spec.Label = s.label
	data, err := RenderUnit(spec)
	if err != nil {
		return err
	}
	if err := s.fx.WriteFile(s.unitPath(), data, 0o644); err != nil {
		return err
	}
	err = s.systemctl(ctx, "daemon-reload", "daemon-reload")
	if err == nil {
		err = s.systemctl(ctx, "enable", "enable", "--now", s.unitName())
	}
	if err != nil {
		_ = s.fx.Remove(s.unitPath())
	}
	return err
}

func (s *systemdUser) Uninstall(ctx context.Context) error {
	_ = s.systemctl(ctx, "disable", "disable", "--now", s.unitName())
	if err := s.fx.Remove(s.unitPath()); err != nil {
		return err
	}
	return s.systemctl(ctx, "daemon-reload", "daemon-reload")
}

func (s *systemdUser) Start(ctx context.Context) error {
	return s.systemctl(ctx, "start", "start", s.unitName())
}

func (s *systemdUser) Stop(ctx context.Context) error {
	return s.systemctl(ctx, "stop", "stop", s.unitName())
}

func (s *systemdUser) State(context.Context) (State, error) {
	if _, err := os.Stat(s.unitPath()); err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return NotRegistered, nil
		}
		return NotRegistered, fmt.Errorf("service: stat %s: %w", s.unitPath(), err)
	}
	return Registered, nil
}
