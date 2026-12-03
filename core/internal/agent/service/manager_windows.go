//go:build windows

package service

import (
	"context"
	"fmt"
	"os"
	"os/user"
	"path/filepath"
	"unicode/utf16"
)

// DefaultLabel is the Task Scheduler task name.
const DefaultLabel = "QueravueAgent"

type taskScheduler struct {
	fx    Effects
	label string
}

// New returns the Task Scheduler Manager for label.
func New(label string, fx Effects) (Manager, error) {
	if err := ValidateLabel(label); err != nil {
		return nil, err
	}
	return &taskScheduler{fx: fx, label: label}, nil
}

func (t *taskScheduler) schtasks(ctx context.Context, op string, args ...string) error {
	if out, err := t.fx.Run(ctx, "schtasks", args...); err != nil {
		return commandError("schtasks "+op, out, err)
	}
	return nil
}

func (t *taskScheduler) Install(ctx context.Context, spec Spec) error {
	spec.Label = t.label
	if spec.User == "" {
		u, err := user.Current()
		if err != nil {
			return fmt.Errorf("service: current user: %w", err)
		}
		spec.User = u.Username
	}
	data, err := RenderTaskXML(spec)
	if err != nil {
		return err
	}
	file := filepath.Join(os.TempDir(), t.label+".task.xml")
	if err := t.fx.WriteFile(file, encodeUTF16(data), 0o600); err != nil {
		return err
	}
	defer func() { _ = t.fx.Remove(file) }()
	return t.schtasks(ctx, "create", "/Create", "/TN", t.label, "/XML", file, "/F")
}

func (t *taskScheduler) Uninstall(ctx context.Context) error {
	if state, _ := t.State(ctx); state == NotRegistered {
		return nil
	}
	_ = t.schtasks(ctx, "end", "/End", "/TN", t.label)
	return t.schtasks(ctx, "delete", "/Delete", "/TN", t.label, "/F")
}

func (t *taskScheduler) Start(ctx context.Context) error {
	return t.schtasks(ctx, "run", "/Run", "/TN", t.label)
}

func (t *taskScheduler) Stop(ctx context.Context) error {
	return t.schtasks(ctx, "end", "/End", "/TN", t.label)
}

func (t *taskScheduler) State(ctx context.Context) (State, error) {
	if _, err := t.fx.Run(ctx, "schtasks", "/Query", "/TN", t.label); err != nil {
		return NotRegistered, nil
	}
	return Registered, nil
}

func encodeUTF16(utf8 []byte) []byte {
	units := utf16.Encode([]rune(string(utf8)))
	out := make([]byte, 0, 2+2*len(units))
	out = append(out, 0xFF, 0xFE)
	for _, u := range units {
		out = append(out, byte(u), byte(u>>8))
	}
	return out
}
