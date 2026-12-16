package main

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"syscall"
	"testing"
	"time"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/agent"
)

func TestMcpBridgeStartsAgentAndReattachesAfterKillNine(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("kill -9 semantics")
	}
	h := newAgentHarness(t)
	t.Cleanup(func() {
		if d, err := agent.ReadDescriptor(h.dirs); err == nil {
			_ = syscall.Kill(d.PID, syscall.SIGKILL)
		}
	})
	cmd := exec.Command(h.bin, "mcp", "--state-dir", h.state, "--config-dir", filepath.Join(h.state, "cfg"), "--secrets", "memory")
	client := mcpsdk.NewClient(&mcpsdk.Implementation{Name: "bridge-e2e", Version: "1"}, nil)
	connectCtx, cancelConnect := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancelConnect()
	session, err := client.Connect(connectCtx, &mcpsdk.CommandTransport{Command: cmd}, nil)
	if err != nil {
		t.Fatalf("connect through bridge: %v", err)
	}
	defer func() { _ = session.Close() }()

	call := func() error {
		ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
		defer cancel()
		_, err := session.CallTool(ctx, &mcpsdk.CallToolParams{Name: "list_connections"})
		return err
	}
	tools, err := session.ListTools(connectCtx, nil)
	if err != nil || len(tools.Tools) != 4 {
		t.Fatalf("ListTools = %v, %v", tools, err)
	}
	if err := call(); err != nil {
		t.Fatalf("call: %v", err)
	}
	first, err := agent.ReadDescriptor(h.dirs)
	if err != nil || first.Mode != agent.ModeAgent {
		t.Fatalf("bridge did not start a background agent: %+v, %v", first, err)
	}
	audit, err := os.ReadFile(filepath.Join(h.state, "cfg", "mcp-audit.ndjson"))
	if err != nil || !strings.Contains(string(audit), `"client":"bridge-e2e"`) {
		t.Fatalf("audit = %q, %v", audit, err)
	}

	if err := syscall.Kill(first.PID, syscall.SIGKILL); err != nil {
		t.Fatal(err)
	}
	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		if running, _ := agent.Probe(h.dirs); !running {
			break
		}
		time.Sleep(20 * time.Millisecond)
	}

	_ = call() // may fail: the link died under it
	if err := call(); err != nil {
		t.Fatalf("call after the agent restarted: %v", err)
	}
	second, err := agent.ReadDescriptor(h.dirs)
	if err != nil || second.PID == first.PID {
		t.Fatalf("agent was not restarted: %+v, %v", second, err)
	}
}
