package main

import (
	"bytes"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

const (
	dbUser     = "queravue"
	dbPassword = "queravue"
)

type testEnv struct {
	repo   string
	root   string
	canary string
}

func newCanary() string {
	b := make([]byte, 6)
	_, _ = rand.Read(b)
	return "CANARY-" + hex.EncodeToString(b)
}

func (e *testEnv) compose(args ...string) *exec.Cmd {
	full := append([]string{"compose", "-f", filepath.Join(e.repo, "dev", "docker-compose.yml")}, args...)
	return exec.Command("docker", full...)
}

func (e *testEnv) run(cmd *exec.Cmd, stdin string) (string, error) {
	var out, errOut bytes.Buffer
	cmd.Stdout, cmd.Stderr = &out, &errOut
	if stdin != "" {
		cmd.Stdin = strings.NewReader(stdin)
	}
	if err := cmd.Run(); err != nil {
		return "", fmt.Errorf("%s: %w: %s", cmd.Args[len(cmd.Args)-1], err, strings.TrimSpace(errOut.String()))
	}
	return strings.TrimSpace(out.String()), nil
}

// psql runs sql on a compose service; service is postgres or postgres-logical.
func (e *testEnv) psql(service, db, sql string) (string, error) {
	cmd := e.compose("exec", "-T", "-e", "PGPASSWORD="+dbPassword, service,
		"psql", "-h", "127.0.0.1", "-U", dbUser, "-d", db, "-X", "-q", "-At", "-v", "ON_ERROR_STOP=1", "-f", "-")
	return e.run(cmd, sql)
}

func (e *testEnv) mustPsql(service, db, sql string) string {
	out, err := e.psql(service, db, sql)
	if err != nil {
		fail(err)
	}
	return out
}

func (e *testEnv) mongosh(db, js string) (string, error) {
	cmd := e.compose("exec", "-T", "mongo", "mongosh", "--quiet",
		"mongodb://127.0.0.1:27017/"+db+"?directConnection=true", "--file", "/dev/stdin")
	return e.run(cmd, js)
}

func (e *testEnv) mustMongo(db, js string) string {
	out, err := e.mongosh(db, js)
	if err != nil {
		fail(err)
	}
	return out
}

func sh(dir string, env []string, name string, args ...string) error {
	cmd := exec.Command(name, args...)
	cmd.Dir, cmd.Env = dir, env
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	return cmd.Run()
}

// tee copies a child's output to the terminal and keeps it for the canary scan.
type tee struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (t *tee) Write(p []byte) (int, error) {
	t.mu.Lock()
	t.buf.Write(p)
	t.mu.Unlock()
	return os.Stdout.Write(p)
}

func (t *tee) String() string {
	t.mu.Lock()
	defer t.mu.Unlock()
	return t.buf.String()
}

// flutterRun is one `flutter test` process.
type flutterRun struct {
	cmd    *exec.Cmd
	out    *tee
	exited chan struct{}
	err    error
}

func startFlutter(appDir string, env []string, test string) *flutterRun {
	out := &tee{}
	cmd := exec.Command("flutter", "test", test, "-d", "macos")
	cmd.Dir, cmd.Env = appDir, env
	cmd.Stdout, cmd.Stderr = io.Writer(out), io.Writer(out)
	if err := cmd.Start(); err != nil {
		fail(fmt.Errorf("flutter: %w", err))
	}
	f := &flutterRun{cmd: cmd, out: out, exited: make(chan struct{})}
	go func() {
		f.err = cmd.Wait()
		close(f.exited)
	}()
	return f
}

func (f *flutterRun) kill() { _ = f.cmd.Process.Kill() }

// waitFile waits for path to exist, failing early if the flutter run exits first.
func waitFile(path string, f *flutterRun, within time.Duration) error {
	deadline := time.Now().Add(within)
	for time.Now().Before(deadline) {
		if _, err := os.Stat(path); err == nil {
			return nil
		}
		select {
		case <-f.exited:
			return fmt.Errorf("flutter test ended before %s appeared: %v", filepath.Base(path), f.err)
		default:
		}
		time.Sleep(250 * time.Millisecond)
	}
	return fmt.Errorf("timed out waiting for %s", filepath.Base(path))
}

func (f *flutterRun) wait(within time.Duration) error {
	select {
	case <-f.exited:
		if f.err != nil {
			return fmt.Errorf("flutter test failed: %w", f.err)
		}
		return nil
	case <-time.After(within):
		return errors.New("flutter test timed out")
	}
}

func touch(path string) error { return os.WriteFile(path, nil, 0o600) }

// scanForCanary reports where the canary leaked: process output, then every file under dirs.
func scanForCanary(canary, output string, dirs ...string) error {
	if strings.Contains(output, canary) {
		return errors.New("canary row value found in the test process output")
	}
	needle := []byte(canary)
	for _, dir := range dirs {
		err := filepath.WalkDir(dir, func(path string, d os.DirEntry, err error) error {
			if err != nil || d.IsDir() {
				return err
			}
			data, rerr := os.ReadFile(path)
			if rerr == nil && bytes.Contains(data, needle) {
				return fmt.Errorf("canary row value found in %s", path)
			}
			return nil
		})
		if err != nil {
			return err
		}
	}
	return nil
}
