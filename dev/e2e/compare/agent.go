package main

import (
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"syscall"
	"time"
)

type agentProc struct {
	bin  string
	args []string
	env  []string
}

func (a *agentProc) run(extra ...string) error {
	return sh("", a.env, a.bin, append(extra, a.args...)...)
}

func (a *agentProc) start() (int, error) {
	if err := a.run("agent", "start"); err != nil {
		return 0, err
	}
	return a.waitRunning(30 * time.Second)
}

func (a *agentProc) stop() { _ = a.run("agent", "stop", "--drain=false") }

func (a *agentProc) waitRunning(within time.Duration) (int, error) {
	deadline := time.Now().Add(within)
	for time.Now().Before(deadline) {
		cmd := exec.Command(a.bin, append([]string{"agent", "status", "--json"}, a.args...)...)
		cmd.Env = a.env
		out, err := cmd.Output()
		var status struct {
			Running bool `json:"running"`
			Pid     int  `json:"pid"`
		}
		if err == nil && json.Unmarshal(out, &status) == nil && status.Running && status.Pid > 0 {
			return status.Pid, nil
		}
		time.Sleep(200 * time.Millisecond)
	}
	return 0, errors.New("agent is not running")
}

func (a *agentProc) kill9(pid int) error { return syscall.Kill(pid, syscall.SIGKILL) }

// cleanEnv is the process environment without the QUERAVUE_* switches that would
// point a test at the memory keychain or turn the agent off.
func cleanEnv(extra ...string) []string {
	var env []string
	for _, kv := range os.Environ() {
		if !strings.HasPrefix(kv, "QUERAVUE_") {
			env = append(env, kv)
		}
	}
	return append(env, extra...)
}

type webhookReceiver struct {
	URL    string
	server *http.Server
	mu     sync.Mutex
	bodies []string
}

func newWebhookReceiver() (*webhookReceiver, error) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return nil, err
	}
	r := &webhookReceiver{URL: "http://" + listener.Addr().String() + "/hook"}
	r.server = &http.Server{ReadHeaderTimeout: 5 * time.Second, Handler: http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		body, _ := io.ReadAll(io.LimitReader(req.Body, 1<<20))
		r.mu.Lock()
		r.bodies = append(r.bodies, string(body))
		r.mu.Unlock()
		w.WriteHeader(http.StatusNoContent)
	})}
	go func() { _ = r.server.Serve(listener) }()
	return r, nil
}

func (r *webhookReceiver) all() string {
	r.mu.Lock()
	defer r.mu.Unlock()
	return strings.Join(r.bodies, "\n")
}

func (r *webhookReceiver) Close() { _ = r.server.Close() }

var (
	secretRefPattern = regexp.MustCompile(`"secretRef":\s*"([^"]+)"`)
	channelIDPattern = regexp.MustCompile(`"id":\s*"([^"]+)"`)
)

// removeKeychainSecrets deletes the scratch connections' and webhook channel's keychain items that a failed
// run left behind; a clean run deletes the connections in the app, so this finds none.
func removeKeychainSecrets(cfg string) {
	remove := func(account string) {
		_ = exec.Command("/usr/bin/security", "delete-generic-password", "-s", "Queravue", "-a", account).Run()
	}
	if data, err := os.ReadFile(filepath.Join(cfg, "connections.json")); err == nil {
		for _, m := range secretRefPattern.FindAllStringSubmatch(string(data), -1) {
			remove(m[1])
		}
	}
	if data, err := os.ReadFile(filepath.Join(cfg, "channels.json")); err == nil {
		for _, m := range channelIDPattern.FindAllStringSubmatch(string(data), -1) {
			remove("task-channel:" + m[1] + ":url")
			remove("task-channel:" + m[1] + ":signing")
		}
	}
}
