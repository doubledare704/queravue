//go:build darwin && agentlaunchd

package service

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"strings"
	"testing"
	"time"
)

func TestLaunchdLifecycle(t *testing.T) {
	label := fmt.Sprintf("com.queravue.agenttest.%d", os.Getpid())
	m, err := New(label, OSEffects{})
	if err != nil {
		t.Fatal(err)
	}
	l := m.(*launchd)
	t.Cleanup(func() {
		_ = exec.Command(launchctl, "bootout", l.target()).Run()
		_ = os.Remove(l.plist())
	})
	ctx := context.Background()

	if err := m.Install(ctx, Spec{Binary: "/bin/sleep", Args: []string{"300"}}); err != nil {
		t.Fatal(err)
	}
	if st, _ := m.State(ctx); st != Registered {
		t.Fatalf("state after install = %s", st)
	}
	waitForState(t, l, "state = running")

	if err := m.Uninstall(ctx); err != nil {
		t.Fatal(err)
	}
	if st, _ := m.State(ctx); st != NotRegistered {
		t.Fatalf("state after uninstall = %s", st)
	}
	if err := exec.Command(launchctl, "print", l.target()).Run(); err == nil {
		t.Fatal("job still loaded after uninstall")
	}
}

func waitForState(t *testing.T, l *launchd, want string) {
	t.Helper()
	for deadline := time.Now().Add(10 * time.Second); time.Now().Before(deadline); time.Sleep(100 * time.Millisecond) {
		out, _ := exec.Command(launchctl, "print", l.target()).CombinedOutput()
		if strings.Contains(string(out), want) {
			return
		}
	}
	t.Fatalf("job never reached %q", want)
}
