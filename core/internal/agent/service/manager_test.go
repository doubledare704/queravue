package service

import (
	"context"
	"strings"
	"testing"
)

func TestManagerCommandSequences(t *testing.T) {
	fx := newFakeEffects()
	m, err := New("queravue.test", fx)
	if err != nil {
		t.Skip(err)
	}
	ctx := context.Background()
	spec := Spec{Binary: "/bin/true", Args: []string{"agent", "run"}, User: `H\u`}
	for _, step := range []func() error{
		func() error { return m.Install(ctx, spec) },
		func() error { return m.Start(ctx) },
		func() error { return m.Stop(ctx) },
		func() error { return m.Uninstall(ctx) },
	} {
		if err := step(); err != nil {
			t.Fatal(err)
		}
	}
	all := strings.Join(fx.commands, "\n")
	if !strings.Contains(all, "queravue.test") {
		t.Fatalf("label missing from commands:\n%s", all)
	}
	if len(fx.written) == 0 || len(fx.removed) == 0 {
		t.Fatalf("expected a definition written and removed, got %d and %d", len(fx.written), len(fx.removed))
	}
}

func TestInstallReportsCommandFailure(t *testing.T) {
	for _, marker := range []string{"bootstrap", "enable", "/Create"} {
		fx := newFakeEffects()
		m, err := New("queravue.test", fx)
		if err != nil {
			t.Skip(err)
		}
		fx.failOn = marker
		err = m.Install(context.Background(), Spec{Binary: "/bin/true", User: `H\u`})
		if err == nil {
			continue
		}
		if !strings.Contains(err.Error(), "boom") {
			t.Fatalf("error lost command output: %v", err)
		}
		return
	}
	t.Fatal("no marker failed on this OS")
}

func TestNewRejectsBadLabel(t *testing.T) {
	if _, err := New("../evil", newFakeEffects()); err == nil {
		t.Fatal("want error")
	}
}
