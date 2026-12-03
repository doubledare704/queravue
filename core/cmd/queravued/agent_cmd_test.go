package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/metadata"

	"github.com/doubledare704/queravue/core/internal/agent"
	"github.com/doubledare704/queravue/core/internal/agent/service"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type agentHarness struct {
	t     *testing.T
	bin   string
	state string
	dirs  agent.Dirs
}

func newAgentHarness(t *testing.T) *agentHarness {
	t.Helper()
	if testing.Short() {
		t.Skip("builds the binary")
	}
	dir, err := os.MkdirTemp("", "qv")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	bin := filepath.Join(dir, "queravued")
	if out, err := exec.Command("go", "build", "-o", bin, ".").CombinedOutput(); err != nil {
		t.Fatalf("build: %v\n%s", err, out)
	}
	state := filepath.Join(dir, "s")
	return &agentHarness{t: t, bin: bin, state: state, dirs: agent.NewDirs(state, "")}
}

func (h *agentHarness) command(args ...string) *exec.Cmd {
	full := append([]string{"agent"}, args...)
	full = append(full, "--state-dir", h.state, "--config-dir", filepath.Join(h.state, "cfg"), "--secrets", "memory")
	return exec.Command(h.bin, full...)
}

func (h *agentHarness) start() *exec.Cmd {
	cmd := h.command("run")
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	if err := cmd.Start(); err != nil {
		h.t.Fatal(err)
	}
	h.t.Cleanup(func() { _ = cmd.Process.Kill(); _ = cmd.Wait() })
	deadline := time.Now().Add(15 * time.Second)
	for time.Now().Before(deadline) {
		if d, err := agent.ReadDescriptor(h.dirs); err == nil && d.PID == cmd.Process.Pid {
			return cmd
		}
		time.Sleep(20 * time.Millisecond)
	}
	h.t.Fatalf("agent never published its descriptor; stderr:\n%s", stderr.String())
	return nil
}

func exitCode(err error) int {
	var ee *exec.ExitError
	if errors.As(err, &ee) {
		return ee.ExitCode()
	}
	return 0
}

func TestSecondAgentRunExitsAlreadyRunning(t *testing.T) {
	h := newAgentHarness(t)
	h.start()
	cmd := h.command("run")
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	err := cmd.Run()
	if exitCode(err) != agent.AlreadyRunningCode || !strings.Contains(stderr.String(), "already running") {
		t.Fatalf("second agent run: err=%v stderr=%q, want exit %d and 'already running'", err, stderr.String(), agent.AlreadyRunningCode)
	}
}

func TestChildCoreExitsWhenAgentHoldsLock(t *testing.T) {
	h := newAgentHarness(t)
	h.start()
	cmd := exec.Command(h.bin, "--socket", filepath.Join(h.state, "child.sock"), "--state-dir", h.state, "--config-dir", filepath.Join(h.state, "cfg"), "--secrets", "memory")
	cmd.Env = append(os.Environ(), "QUERAVUE_TOKEN=t")
	if code := exitCode(cmd.Run()); code != agent.AlreadyRunningCode {
		t.Fatalf("child exit code = %d, want %d", code, agent.AlreadyRunningCode)
	}
}

func TestKillNineLeavesStaleDescriptorThatNextStartRemoves(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("kill -9 semantics")
	}
	h := newAgentHarness(t)
	first := h.start()
	staleToken, err := agent.ReadToken(h.dirs)
	if err != nil {
		t.Fatal(err)
	}
	if err := first.Process.Kill(); err != nil {
		t.Fatal(err)
	}
	_ = first.Wait()
	stale, err := agent.ReadDescriptor(h.dirs)
	if err != nil || stale.PID != first.Process.Pid {
		t.Fatalf("expected the killed agent's descriptor to remain: %+v, %v", stale, err)
	}

	second := h.start()
	fresh, err := agent.ReadDescriptor(h.dirs)
	if err != nil || fresh.PID != second.Process.Pid {
		t.Fatalf("descriptor after restart = %+v, %v", fresh, err)
	}
	if token, _ := agent.ReadToken(h.dirs); token == staleToken || token == "" {
		t.Errorf("token was not rotated on restart")
	}
}

func TestAgentStatusAndStop(t *testing.T) {
	h := newAgentHarness(t)
	out, err := h.command("status", "--json").Output()
	if err != nil || !strings.Contains(string(out), `"running":false`) {
		t.Fatalf("status before start = %q, %v", out, err)
	}
	cmd := h.start()
	out, err = h.command("status", "--json").Output()
	var status agentStatus
	if err != nil || json.Unmarshal(out, &status) != nil || !status.Running || status.Descriptor.Mode != agent.ModeAgent || status.Descriptor.PID != cmd.Process.Pid {
		t.Fatalf("status = %q, %v", out, err)
	}

	token, _ := agent.ReadToken(h.dirs)
	conn, err := grpc.NewClient("unix://"+status.Descriptor.Socket, grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()
	ctx, cancel := context.WithTimeout(metadata.AppendToOutgoingContext(context.Background(), "authorization", "Bearer "+token), 5*time.Second)
	defer cancel()
	hello, err := queravuev1.NewCoreServiceClient(conn).Hello(ctx, &queravuev1.HelloRequest{})
	if err != nil || hello.GetRunMode() != queravuev1.RunMode_RUN_MODE_AGENT || !contains(hello.GetCapabilities(), "agent") {
		t.Fatalf("Hello = %v, %v", hello, err)
	}
	got, err := queravuev1.NewAgentServiceClient(conn).GetAgentStatus(ctx, &queravuev1.GetAgentStatusRequest{})
	if err != nil || got.GetActiveRuns() != 0 || got.GetNextFireAt() != nil || got.GetInstanceId() != hello.GetInstanceId() {
		t.Fatalf("GetAgentStatus = %v, %v", got, err)
	}
	_ = conn.Close()

	if out, err := h.command("stop").CombinedOutput(); err != nil {
		t.Fatalf("agent stop: %v\n%s", err, out)
	}
	if err := cmd.Wait(); err != nil {
		t.Fatalf("agent exit: %v", err)
	}
	for _, p := range []string{h.dirs.Descriptor(), h.dirs.Token(), h.dirs.Socket()} {
		if _, err := os.Stat(p); !errors.Is(err, os.ErrNotExist) {
			t.Errorf("%s left behind", filepath.Base(p))
		}
	}
	if _, err := os.Stat(h.dirs.Log()); err != nil {
		t.Errorf("agent log missing: %v", err)
	}
}

func contains(list []string, want string) bool {
	for _, s := range list {
		if s == want {
			return true
		}
	}
	return false
}

func (h *agentHarness) statusReport() agentReport {
	h.t.Helper()
	out, err := h.command("status", "--json", "--mode", "process", "--label", "queravue.test").Output()
	var r agentReport
	if err != nil || json.Unmarshal(out, &r) != nil {
		h.t.Fatalf("status = %q, %v", out, err)
	}
	return r
}

func TestAgentProcessModeLifecycle(t *testing.T) {
	h := newAgentHarness(t)
	process := []string{"--mode", "process", "--label", "queravue.test"}

	if out, err := h.command(append([]string{"install", "--dry-run"}, process...)...).CombinedOutput(); err != nil || !strings.Contains(string(out), "write:") {
		t.Fatalf("dry-run install = %q, %v", out, err)
	}
	if _, err := os.Stat(service.RecordPath(h.state)); !errors.Is(err, os.ErrNotExist) {
		t.Fatal("dry-run wrote the install record")
	}
	if r := h.statusReport(); r.Registered || r.State != service.NotRegistered {
		t.Fatalf("status before install = %+v", r)
	}

	if out, err := h.command(append([]string{"install"}, process...)...).CombinedOutput(); err != nil {
		t.Fatalf("install: %v\n%s", err, out)
	}
	if r := h.statusReport(); !r.Registered || r.Running || r.BinaryMissing || r.BinaryPath != h.bin && !strings.HasSuffix(r.BinaryPath, "queravued") {
		t.Fatalf("status after install = %+v", r)
	}
	if !h.statusReport().Environment.SecretStoreReachable {
		t.Error("memory secret store reported unreachable")
	}

	if out, err := h.command(append([]string{"start"}, process...)...).CombinedOutput(); err != nil {
		t.Fatalf("start: %v\n%s", err, out)
	}
	t.Cleanup(func() { _ = h.command("stop", "--drain=false").Run() })
	if r := h.statusReport(); !r.Running || r.PID == 0 || r.Version == "" || r.ProtocolVer == 0 {
		t.Fatalf("status after start = %+v", r)
	}

	rec, err := service.ReadRecord(h.state)
	if err != nil {
		t.Fatal(err)
	}
	rec.Binary = filepath.Join(h.state, "gone")
	data, _ := rec.Encode()
	if err := os.WriteFile(service.RecordPath(h.state), data, 0o600); err != nil {
		t.Fatal(err)
	}
	if r := h.statusReport(); !r.BinaryMissing || r.State != "binary_missing" || !r.Registered {
		t.Fatalf("status with missing binary = %+v", r)
	}

	if out, err := h.command(append([]string{"uninstall"}, process...)...).CombinedOutput(); err != nil {
		t.Fatalf("uninstall: %v\n%s", err, out)
	}
	if r := h.statusReport(); r.Registered || r.Running {
		t.Fatalf("status after uninstall = %+v", r)
	}
}

func TestAgentDryRunChangesNothing(t *testing.T) {
	h := newAgentHarness(t)
	process := []string{"--mode", "process", "--label", "queravue.test", "--dry-run"}

	out, err := h.command(append([]string{"start"}, process...)...).Output()
	if err != nil || !strings.Contains(string(out), "would start") {
		t.Fatalf("dry-run start = %q, %v", out, err)
	}
	if running, _ := agent.Probe(h.dirs); running {
		t.Fatal("dry-run start launched an agent")
	}

	out, err = h.command(append([]string{"install", "--json"}, process...)...).Output()
	var registration map[string]any
	if err != nil || json.Unmarshal(out, &registration) != nil {
		t.Fatalf("dry-run install --json stdout is not JSON: %q, %v", out, err)
	}
}

func TestAgentInstallMakesPathsAbsolute(t *testing.T) {
	h := newAgentHarness(t)
	cmd := exec.Command(h.bin, "agent", "install", "--mode", "process", "--label", "queravue.test",
		"--state-dir", "rel-state", "--config-dir", "rel-cfg", "--secrets", "memory")
	cmd.Dir = filepath.Dir(h.state)
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("install: %v\n%s", err, out)
	}
	rec, err := service.ReadRecord(filepath.Join(cmd.Dir, "rel-state"))
	if err != nil {
		t.Fatal(err)
	}
	for i, a := range rec.Args {
		if (a == "--state-dir" || a == "--config-dir") && !filepath.IsAbs(rec.Args[i+1]) {
			t.Errorf("%s %s is not absolute", a, rec.Args[i+1])
		}
	}
}
