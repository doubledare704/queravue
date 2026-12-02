// Package service registers the background agent with the OS service manager
// by shelling out to launchctl, systemctl and schtasks (ADR 0028 §4).
package service

import (
	"context"
	"errors"
	"fmt"
	"regexp"
)

// State is what the service manager knows about the agent.
type State string

// Registration states.
const (
	NotRegistered State = "not_registered"
	Registered    State = "registered"
)

// ErrUnsupported means the OS has no service manager implementation.
var ErrUnsupported = errors.New("service: no service manager on this OS")

// Spec says what to register.
type Spec struct {
	Label      string
	Binary     string
	Args       []string
	User       string
	StderrPath string
}

// Manager registers and drives the agent with one service manager.
type Manager interface {
	Install(ctx context.Context, spec Spec) error
	Uninstall(ctx context.Context) error
	Start(ctx context.Context) error
	Stop(ctx context.Context) error
	State(ctx context.Context) (State, error)
}

var validLabel = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9._-]*$`)

// ValidateLabel rejects labels that could escape the unit directory or break
// a command line.
func ValidateLabel(label string) error {
	if !validLabel.MatchString(label) {
		return fmt.Errorf("service: invalid label %q", label)
	}
	return nil
}

func commandError(op string, out []byte, err error) error {
	if len(out) > 0 {
		return fmt.Errorf("service: %s: %w: %s", op, err, trimOutput(out))
	}
	return fmt.Errorf("service: %s: %w", op, err)
}

func trimOutput(out []byte) string {
	const limit = 400
	if len(out) > limit {
		out = out[:limit]
	}
	return string(out)
}
