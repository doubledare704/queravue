// Command agentexit drives the Iteration 15 exit test (make test-e2e-agent).
//
// It starts a background agent with a throwaway config dir, lets a Flutter
// integration test schedule a CSV export and a signed webhook, kills that UI
// with SIGKILL, checks the agent still ran the job, then attaches a fresh UI.
package main

import (
	"bufio"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/csv"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"
)

const (
	signingSecret = "e2e-signing-secret"
	outputRootID  = "e2e"
)

type readyFile struct {
	UIPid int    `json:"uiPid"`
	JobID string `json:"jobId"`
	Rows  int    `json:"rows"`
}

type delivery struct {
	body      []byte
	timestamp string
	signature string
}

func main() {
	repo := flag.String("repo", ".", "repository root")
	keep := flag.Bool("keep", false, "keep the temp dir")
	flag.Parse()
	if err := run(*repo, *keep); err != nil {
		fmt.Fprintln(os.Stderr, "FAIL:", err)
		os.Exit(1)
	}
	fmt.Println("PASS: UI killed, agent ran the job, new UI attached and shows the run")
}

func run(repo string, keep bool) error {
	root, err := os.MkdirTemp("", "qv-agent-e2e-")
	if err != nil {
		return err
	}
	if !keep {
		defer func() { _ = os.RemoveAll(root) }()
	}
	cfg, out := filepath.Join(root, "cfg"), filepath.Join(root, "exports")
	for _, dir := range []string{cfg, out} {
		if err := os.MkdirAll(dir, 0o700); err != nil {
			return err
		}
	}
	if err := writeOutputRoots(cfg, out); err != nil {
		return err
	}

	bin := filepath.Join(root, "queravued")
	if err := sh(filepath.Join(repo, "core"), nil, "go", "build", "-o", bin, "./cmd/queravued"); err != nil {
		return fmt.Errorf("build core: %w", err)
	}
	agentArgs := []string{"--config-dir", cfg, "--secrets", "memory"}
	defer stopAgent(bin, agentArgs)

	if err := sh("", nil, bin, append([]string{"agent", "install", "--mode=process"}, agentArgs...)...); err != nil {
		return fmt.Errorf("agent install: %w", err)
	}
	if err := sh("", nil, bin, append([]string{"agent", "start"}, agentArgs...)...); err != nil {
		return fmt.Errorf("agent start: %w", err)
	}
	agentPid, err := waitForAgentPid(bin, agentArgs, 20*time.Second)
	if err != nil {
		return err
	}
	fmt.Println("agent pid", agentPid)

	hook := newWebhookReceiver()
	defer hook.Close()

	env := append(os.Environ(),
		"QUERAVUE_CONFIG_DIR="+cfg,
		"QUERAVUE_SECRETS=memory",
		"QUERAVUE_CORE_BIN="+bin,
		"QUERAVUE_E2E_DB="+filepath.Join(root, "items.db"),
		"QUERAVUE_E2E_WEBHOOK="+hook.URL,
		"QUERAVUE_E2E_READY="+filepath.Join(root, "ready.json"),
	)
	appDir := filepath.Join(repo, "app")
	setup := startFlutter(appDir, env, "integration_test/agent_setup_test.dart")
	defer func() { _ = setup.Process.Kill() }()

	var ready readyFile
	if err := waitForJSON(filepath.Join(root, "ready.json"), &ready, 4*time.Minute); err != nil {
		return fmt.Errorf("setup test never finished scheduling: %w", err)
	}
	fmt.Println("killing UI pid", ready.UIPid)
	if err := syscall.Kill(ready.UIPid, syscall.SIGKILL); err != nil {
		return fmt.Errorf("kill UI: %w", err)
	}
	_ = setup.Process.Kill()
	_ = setup.Wait()

	csvPath, err := waitForFile(out, ".csv", 90*time.Second)
	if err != nil {
		return fmt.Errorf("agent did not write the export after the UI died: %w", err)
	}
	if err := checkCSV(csvPath, ready.Rows); err != nil {
		return err
	}
	d, err := hook.Wait(60 * time.Second)
	if err != nil {
		return err
	}
	if err := checkDelivery(d); err != nil {
		return err
	}
	pidAfter, err := waitForAgentPid(bin, agentArgs, 5*time.Second)
	if err != nil || pidAfter != agentPid {
		return fmt.Errorf("agent pid changed: before %d after %d (%v)", agentPid, pidAfter, err)
	}

	history := startFlutter(appDir, env, "integration_test/agent_history_test.dart")
	if err := history.Wait(); err != nil {
		return fmt.Errorf("history test: %w", err)
	}
	return nil
}

func writeOutputRoots(cfg, out string) error {
	body, err := json.Marshal(map[string]any{
		"version": 1,
		"roots":   []map[string]string{{"id": outputRootID, "name": "e2e", "path": out}},
	})
	if err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(cfg, "output_roots.json"), body, 0o600)
}

func sh(dir string, env []string, name string, args ...string) error {
	cmd := exec.Command(name, args...)
	cmd.Dir, cmd.Env = dir, env
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	return cmd.Run()
}

func startFlutter(appDir string, env []string, test string) *exec.Cmd {
	cmd := exec.Command("flutter", "test", test, "-d", "macos")
	cmd.Dir, cmd.Env = appDir, env
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	if err := cmd.Start(); err != nil {
		fmt.Fprintln(os.Stderr, "flutter:", err)
		os.Exit(1)
	}
	return cmd
}

func stopAgent(bin string, args []string) {
	_ = sh("", nil, bin, append([]string{"agent", "stop", "--drain=false"}, args...)...)
}

func waitForAgentPid(bin string, args []string, within time.Duration) (int, error) {
	deadline := time.Now().Add(within)
	for time.Now().Before(deadline) {
		out, err := exec.Command(bin, append([]string{"agent", "status", "--json"}, args...)...).Output()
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

func waitForJSON(path string, into any, within time.Duration) error {
	deadline := time.Now().Add(within)
	for time.Now().Before(deadline) {
		if data, err := os.ReadFile(path); err == nil && json.Unmarshal(data, into) == nil {
			return nil
		}
		time.Sleep(250 * time.Millisecond)
	}
	return errors.New("timed out")
}

func waitForFile(dir, suffix string, within time.Duration) (string, error) {
	deadline := time.Now().Add(within)
	for time.Now().Before(deadline) {
		matches, _ := filepath.Glob(filepath.Join(dir, "*"+suffix))
		if len(matches) > 0 {
			return matches[0], nil
		}
		time.Sleep(250 * time.Millisecond)
	}
	return "", errors.New("timed out")
}

func checkCSV(path string, wantRows int) error {
	file, err := os.Open(path)
	if err != nil {
		return err
	}
	defer func() { _ = file.Close() }()
	reader := csv.NewReader(bufio.NewReader(file))
	header, err := reader.Read()
	if err != nil || len(header) != 2 || header[0] != "id" || header[1] != "name" {
		return fmt.Errorf("csv header = %v (%v)", header, err)
	}
	rows, sum := 0, 0
	for {
		rec, err := reader.Read()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return err
		}
		id, err := strconv.Atoi(rec[0])
		if err != nil || rec[1] != "row-"+rec[0] {
			return fmt.Errorf("bad row %v", rec)
		}
		rows++
		sum += id
	}
	if rows != wantRows || sum != wantRows*(wantRows+1)/2 {
		return fmt.Errorf("csv rows=%d idsum=%d, want %d rows", rows, sum, wantRows)
	}
	return nil
}

func checkDelivery(d delivery) error {
	mac := hmac.New(sha256.New, []byte(signingSecret))
	mac.Write([]byte(d.timestamp + "." + string(d.body)))
	if want := "sha256=" + hex.EncodeToString(mac.Sum(nil)); d.signature != want {
		return fmt.Errorf("webhook signature %q does not match", d.signature)
	}
	var payload map[string]any
	if err := json.Unmarshal(d.body, &payload); err != nil {
		return fmt.Errorf("webhook body: %w", err)
	}
	for _, leak := range []string{"row-1", "row-9999", "SELECT"} {
		if strings.Contains(string(d.body), leak) {
			return fmt.Errorf("webhook body contains data %q", leak)
		}
	}
	return nil
}

type webhookReceiver struct {
	URL    string
	server *http.Server
	got    chan delivery
}

func newWebhookReceiver() *webhookReceiver {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		fmt.Fprintln(os.Stderr, "webhook listen:", err)
		os.Exit(1)
	}
	r := &webhookReceiver{URL: "http://" + listener.Addr().String() + "/hook", got: make(chan delivery, 8)}
	r.server = &http.Server{ReadHeaderTimeout: 5 * time.Second, Handler: http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		body, _ := io.ReadAll(io.LimitReader(req.Body, 1<<20))
		r.got <- delivery{body: body, timestamp: req.Header.Get("X-Queravue-Timestamp"), signature: req.Header.Get("X-Queravue-Signature")}
		w.WriteHeader(http.StatusNoContent)
	})}
	go func() { _ = r.server.Serve(listener) }()
	return r
}

func (r *webhookReceiver) Wait(within time.Duration) (delivery, error) {
	select {
	case d := <-r.got:
		return d, nil
	case <-time.After(within):
		return delivery{}, errors.New("no webhook delivery arrived")
	}
}

func (r *webhookReceiver) Close() { _ = r.server.Close() }
