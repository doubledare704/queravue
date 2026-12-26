package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime"
	"time"

	"github.com/doubledare704/queravue/core/internal/agent"
	"github.com/doubledare704/queravue/core/internal/agent/service"
	"github.com/doubledare704/queravue/core/internal/secrets"
)

const (
	modeService = "service"
	modeProcess = "process"

	statusSecretProbe = 3 * time.Second
)

type serviceFlags struct {
	common coreFlags
	mode   *string
	label  *string
	dryRun *bool
	asJSON *bool
}

func registerServiceFlags(fs *flag.FlagSet, getenv func(string) string) serviceFlags {
	return serviceFlags{
		common: registerCoreFlags(fs, getenv),
		mode:   fs.String("mode", "", "service|process; process starts a detached child instead of registering (tests, CI)"),
		label:  fs.String("label", service.DefaultLabel, "registration label; tests use their own so the real one is never touched"),
		dryRun: fs.Bool("dry-run", false, "print what would change and change nothing"),
		asJSON: fs.Bool("json", false, "print machine-readable JSON"),
	}
}

type serviceSetup struct {
	dirs    agent.Dirs
	mode    string
	label   string
	spec    service.Spec
	manager service.Manager
	fx      service.Effects
	dryRun  bool
}

func (f serviceFlags) setup(getenv func(string) string, stdout, stderr io.Writer, install bool) (serviceSetup, error) {
	dirs, err := f.common.dirs(getenv)
	if err != nil {
		return serviceSetup{}, err
	}
	if dirs.State, err = filepath.Abs(dirs.State); err != nil {
		return serviceSetup{}, fmt.Errorf("resolve state dir: %w", err)
	}
	s := serviceSetup{dirs: dirs, label: *f.label, dryRun: *f.dryRun, fx: service.OSEffects{}}
	if s.dryRun {
		s.fx = service.DryRunEffects{W: stdout}
		if *f.asJSON {
			s.fx = service.DryRunEffects{W: stderr}
		}
	}
	rec, recErr := service.ReadRecord(dirs.State)
	s.mode = *f.mode
	if s.mode == "" {
		s.mode = modeService
		if recErr == nil && rec.Mode != "" {
			s.mode = rec.Mode
		}
	}
	if !install && recErr == nil && *f.label == service.DefaultLabel && rec.Label != "" {
		s.label = rec.Label
	}
	if s.spec, err = f.spec(getenv, dirs, s.label); err != nil {
		return serviceSetup{}, err
	}
	if !install && recErr == nil && len(rec.Args) > 0 {
		s.spec.Binary, s.spec.Args = rec.Binary, rec.Args
	}
	switch s.mode {
	case modeService:
		s.manager, err = service.New(s.label, s.fx)
	case modeProcess:
		if err = service.ValidateLabel(s.label); err == nil {
			s.manager = service.Process{StateDir: dirs.State, Spec: s.spec}
		}
	default:
		err = fmt.Errorf("invalid --mode %q: want service or process", s.mode)
	}
	return s, err
}

func (f serviceFlags) spec(getenv func(string) string, dirs agent.Dirs, label string) (service.Spec, error) {
	binary, err := os.Executable()
	if err != nil {
		return service.Spec{}, fmt.Errorf("locate own binary: %w", err)
	}
	if resolved, err := filepath.EvalSymlinks(binary); err == nil {
		binary = resolved
	}
	binary = service.StableBinary(binary, getenv("APPDIR"), getenv("APPIMAGE"))
	args := []string{"agent", "run"}
	if *f.common.stateDir != "" {
		args = append(args, "--state-dir", dirs.State)
	}
	if *f.common.configDir != "" {
		configDir, err := filepath.Abs(*f.common.configDir)
		if err != nil {
			return service.Spec{}, fmt.Errorf("resolve config dir: %w", err)
		}
		args = append(args, "--config-dir", configDir)
	}
	if *f.common.secretsBackend != "keychain" {
		args = append(args, "--secrets", *f.common.secretsBackend)
	}
	return service.Spec{
		Label:      label,
		Binary:     binary,
		Args:       args,
		StderrPath: filepath.Join(dirs.State, agent.LogDirName, "agent.stderr.log"),
	}, nil
}

func runAgentInstall(args []string, getenv func(string) string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("queravued agent install", flag.ContinueOnError)
	fs.SetOutput(stderr)
	flags := registerServiceFlags(fs, getenv)
	if err := fs.Parse(args); err != nil {
		return fmt.Errorf("parse flags: %w", err)
	}
	s, err := flags.setup(getenv, stdout, stderr, true)
	if err != nil {
		return err
	}
	if err := service.CheckBinaryPath(runtime.GOOS, s.spec.Binary); err != nil {
		return err
	}
	if !s.dryRun {
		if err := os.MkdirAll(filepath.Dir(s.spec.StderrPath), 0o750); err != nil {
			return fmt.Errorf("create log dir: %w", err)
		}
	}
	if !s.dryRun {
		if err := stopRunningAgent(s.dirs, true, agent.DrainTimeout); err != nil {
			return err
		}
	}
	ctx := context.Background()
	if err := s.manager.Install(ctx, s.spec); err != nil {
		return err
	}
	record, err := service.Record{Label: s.label, Mode: s.mode, Binary: s.spec.Binary, Args: s.spec.Args, InstalledAt: time.Now().UTC()}.Encode()
	if err != nil {
		return err
	}
	if err := s.fx.WriteFile(service.RecordPath(s.dirs.State), record, agent.FileMode); err != nil {
		return err
	}
	return printRegistration(stdout, s, true, *flags.asJSON)
}

func runAgentUninstall(args []string, getenv func(string) string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("queravued agent uninstall", flag.ContinueOnError)
	fs.SetOutput(stderr)
	flags := registerServiceFlags(fs, getenv)
	drain := fs.Bool("drain", true, "let running jobs finish first")
	wait := fs.Duration("wait", agent.DrainTimeout, "longest drain")
	if err := fs.Parse(args); err != nil {
		return fmt.Errorf("parse flags: %w", err)
	}
	s, err := flags.setup(getenv, stdout, stderr, false)
	if err != nil {
		return err
	}
	if !s.dryRun {
		if err := stopRunningAgent(s.dirs, *drain, *wait); err != nil {
			return err
		}
	}
	if err := s.manager.Uninstall(context.Background()); err != nil {
		return err
	}
	if err := s.fx.Remove(service.RecordPath(s.dirs.State)); err != nil {
		return err
	}
	return printRegistration(stdout, s, false, *flags.asJSON)
}

func stopRunningAgent(dirs agent.Dirs, drain bool, wait time.Duration) error {
	status, err := currentAgentStatus(dirs)
	if err != nil || !status.Running || status.Descriptor == nil || status.Descriptor.Mode != agent.ModeAgent {
		return err
	}
	return stopAgent(dirs, drain, wait)
}

func runAgentStart(args []string, getenv func(string) string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("queravued agent start", flag.ContinueOnError)
	fs.SetOutput(stderr)
	flags := registerServiceFlags(fs, getenv)
	if err := fs.Parse(args); err != nil {
		return fmt.Errorf("parse flags: %w", err)
	}
	s, err := flags.setup(getenv, stdout, stderr, false)
	if err != nil {
		return err
	}
	if s.dryRun {
		if _, err := fmt.Fprintf(stdout, "would start: %s %v\n", s.spec.Binary, s.spec.Args); err != nil {
			return fmt.Errorf("write dry run: %w", err)
		}
		return nil
	}
	status, err := currentAgentStatus(s.dirs)
	if err != nil {
		return err
	}
	if status.Running {
		if status.Descriptor != nil && status.Descriptor.Mode != agent.ModeAgent {
			return errors.New("a core owned by the app is running; close the app first")
		}
		return nil
	}
	if err := s.manager.Start(context.Background()); err != nil {
		return err
	}
	return waitUntilRunning(s.dirs, agent.ServiceStartWait)
}

func waitUntilRunning(dirs agent.Dirs, within time.Duration) error {
	deadline := time.Now().Add(within)
	for time.Now().Before(deadline) {
		running, err := agent.Probe(dirs)
		if err != nil {
			return err
		}
		if _, descErr := agent.ReadDescriptor(dirs); running && descErr == nil {
			return nil
		}
		time.Sleep(100 * time.Millisecond)
	}
	return errors.New("agent did not start in time")
}

type agentReport struct {
	agentStatus
	State         service.State       `json:"state"`
	Registered    bool                `json:"registered"`
	BinaryMissing bool                `json:"binary_missing"`
	Version       string              `json:"version"`
	ProtocolVer   uint32              `json:"protocol_version"`
	PID           int                 `json:"pid"`
	BinaryPath    string              `json:"binary_path"`
	Label         string              `json:"label"`
	Environment   service.Environment `json:"environment"`
}

func buildAgentReport(ctx context.Context, s serviceSetup, getenv func(string) string, store secrets.Store) (agentReport, error) {
	status, err := currentAgentStatus(s.dirs)
	if err != nil {
		return agentReport{}, err
	}
	state, err := s.manager.State(ctx)
	if err != nil {
		return agentReport{}, err
	}
	r := agentReport{agentStatus: status, State: state, Registered: state == service.Registered, Label: s.label}
	if rec, err := service.ReadRecord(s.dirs.State); err == nil && r.Registered {
		r.BinaryPath = rec.Binary
		r.BinaryMissing = rec.BinaryMissing()
	}
	if r.BinaryMissing {
		r.State = "binary_missing"
	}
	if d := status.Descriptor; d != nil {
		r.Version, r.ProtocolVer, r.PID = d.Version, d.ProtocolVersion, d.PID
		if r.BinaryPath == "" {
			r.BinaryPath = d.Binary
		}
	}
	r.Environment = service.CheckEnvironment(getenv, store)
	return r, nil
}

func statusSecretStore(backend string) secrets.Store {
	if backend == "memory" {
		return secrets.NewMemory()
	}
	return secrets.WithDeadline(secrets.Keyring{}, statusSecretProbe)
}

func runAgentStatus(args []string, getenv func(string) string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("queravued agent status", flag.ContinueOnError)
	fs.SetOutput(stderr)
	flags := registerServiceFlags(fs, getenv)
	if err := fs.Parse(args); err != nil {
		return fmt.Errorf("parse flags: %w", err)
	}
	s, err := flags.setup(getenv, stdout, stderr, false)
	if err != nil {
		return err
	}
	return printAgentStatus(context.Background(), s, getenv, stdout, *flags.asJSON, statusSecretStore(*flags.common.secretsBackend))
}

func printAgentStatus(ctx context.Context, s serviceSetup, getenv func(string) string, stdout io.Writer, asJSON bool, store secrets.Store) error {
	r, err := buildAgentReport(ctx, s, getenv, store)
	if err != nil {
		return err
	}
	if asJSON {
		if err := json.NewEncoder(stdout).Encode(r); err != nil {
			return fmt.Errorf("write status: %w", err)
		}
		return nil
	}
	return printReportText(stdout, r)
}

func printRegistration(w io.Writer, s serviceSetup, registered, asJSON bool) error {
	if asJSON {
		if err := json.NewEncoder(w).Encode(map[string]any{"registered": registered, "label": s.label, "mode": s.mode, "dry_run": s.dryRun}); err != nil {
			return fmt.Errorf("write registration: %w", err)
		}
		return nil
	}
	verb := "removed"
	if registered {
		verb = "registered"
	}
	if _, err := fmt.Fprintf(w, "%s %s (%s)\n", verb, s.label, s.mode); err != nil {
		return fmt.Errorf("write registration: %w", err)
	}
	return nil
}

func printReportText(w io.Writer, r agentReport) error {
	line := func(format string, a ...any) error {
		if _, err := fmt.Fprintf(w, format+"\n", a...); err != nil {
			return fmt.Errorf("write status: %w", err)
		}
		return nil
	}
	if err := line("registration: %s (%s)", r.State, r.Label); err != nil {
		return err
	}
	if r.Descriptor != nil {
		d := r.Descriptor
		if err := line("running: pid %d, mode %s, version %s, protocol %d, since %s\nsocket: %s",
			d.PID, d.Mode, d.Version, d.ProtocolVersion, d.StartedAt.Local().Format(time.RFC3339), d.Socket); err != nil {
			return err
		}
	} else if err := line("not running"); err != nil {
		return err
	}
	e := r.Environment
	if err := line("ssh agent: SSH_AUTH_SOCK set %t, reachable %t", e.SSHAuthSock, e.SSHAgentReachable); err != nil {
		return err
	}
	if err := line("secret store: reachable %t %s", e.SecretStoreReachable, e.SecretStoreDetail); err != nil {
		return err
	}
	if !r.Running {
		return &exitError{code: notRunningExitCode, err: errors.New("agent is not running")}
	}
	return nil
}
