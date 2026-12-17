// Command queravued is the Queravue core sidecar. The UI launches it with a
// socket path and an auth token, then talks to it over gRPC.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"os"
	"os/signal"
	"path/filepath"
	"runtime/debug"
	"strconv"
	"sync"
	"sync/atomic"
	"syscall"
	"time"

	"github.com/doubledare704/queravue/core/internal/agent"
	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/assistant"
	"github.com/doubledare704/queravue/core/internal/completion"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine/engines"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/mcp"
	"github.com/doubledare704/queravue/core/internal/netpath"
	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/results"
	"github.com/doubledare704/queravue/core/internal/schema"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/server"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/syncpg"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/transfer"
	"github.com/doubledare704/queravue/core/internal/version"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

func main() {
	if err := run(os.Args[1:], os.Getenv, os.Stdin, os.Stderr); err != nil {
		fmt.Fprintln(os.Stderr, "queravued:", err)
		var exit *exitError
		if errors.As(err, &exit) {
			os.Exit(exit.code)
		}
		os.Exit(1)
	}
}

type exitError struct {
	code int
	err  error
}

func (e *exitError) Error() string { return e.err.Error() }
func (e *exitError) Unwrap() error { return e.err }

func run(args []string, getenv func(string) string, stdin io.Reader, stderr io.Writer) error {
	return runCLI(args, getenv, stdin, os.Stdout, stderr)
}

func runCLI(args []string, getenv func(string) string, stdin io.Reader, stdout, stderr io.Writer) error {
	if len(args) > 0 && args[0] == "agent" {
		return runAgentCommand(args[1:], getenv, stdout, stderr)
	}
	if len(args) > 0 && args[0] == "mcp" {
		return runMcpBridge(args[1:], getenv, stdin, stdout, stderr)
	}
	return runChild(args, getenv, stdin, stderr)
}

type coreFlags struct {
	logLevel       *string
	configDir      *string
	stateDir       *string
	secretsBackend *string
	spoolCap       *int64
	sessionIdle    *time.Duration
	leaseGrace     *time.Duration
}

func registerCoreFlags(fs *flag.FlagSet, getenv func(string) string) coreFlags {
	return coreFlags{
		logLevel:       fs.String("log-level", envOr(getenv, "QUERAVUE_LOG_LEVEL", "info"), "debug|info|warn|error (env QUERAVUE_LOG_LEVEL)"),
		configDir:      fs.String("config-dir", getenv("QUERAVUE_CONFIG_DIR"), "directory for connections.json (env QUERAVUE_CONFIG_DIR; default: OS config dir/Queravue)"),
		stateDir:       fs.String("state-dir", getenv("QUERAVUE_STATE_DIR"), "directory for run/ and logs/ (env QUERAVUE_STATE_DIR; default: per OS, or the config dir when --config-dir is set)"),
		secretsBackend: fs.String("secrets", envOr(getenv, "QUERAVUE_SECRETS", "keychain"), "keychain|memory (env QUERAVUE_SECRETS); memory is for tests"),
		spoolCap:       fs.Int64("spool-cap", envInt(getenv, "QUERAVUE_SPOOL_CAP", results.DefaultCap), "max bytes of spooled rows per result (env QUERAVUE_SPOOL_CAP)"),
		sessionIdle:    fs.Duration("session-idle", session.DefaultIdleTimeout, "close sessions idle for this long"),
		leaseGrace:     fs.Duration("lease-grace", agent.LeaseGrace, "close sessions this long after the last client stream ends"),
	}
}

func (f coreFlags) logger(w io.Writer) (*slog.Logger, error) {
	var level slog.Level
	if err := level.UnmarshalText([]byte(*f.logLevel)); err != nil {
		return nil, fmt.Errorf("invalid --log-level: %w", err)
	}
	return slog.New(slog.NewJSONHandler(w, &slog.HandlerOptions{Level: level})), nil
}

func (f coreFlags) dirs(getenv func(string) string) (agent.Dirs, error) {
	switch {
	case *f.stateDir != "":
		return agent.NewDirs(*f.stateDir, ""), nil
	case *f.configDir != "":
		return agent.NewDirs(*f.configDir, ""), nil
	}
	return agent.DefaultDirs(getenv)
}

// runChild parses configuration and serves until SIGTERM/SIGINT or, with
// --exit-on-stdin-eof, until stdin closes (the parent UI died).
func runChild(args []string, getenv func(string) string, stdin io.Reader, stderr io.Writer) error {
	fs := flag.NewFlagSet("queravued", flag.ContinueOnError)
	fs.SetOutput(stderr)
	socket := fs.String("socket", getenv("QUERAVUE_SOCKET"), "Unix socket path (env QUERAVUE_SOCKET)")
	token := fs.String("token", "", "auth token; prefer env QUERAVUE_TOKEN so it does not show in ps")
	common := registerCoreFlags(fs, getenv)
	stdinEOF := fs.Bool("exit-on-stdin-eof", false, "exit when stdin closes; set by the UI launcher")
	showVersion := fs.Bool("version", false, "print version and exit")
	if err := fs.Parse(args); err != nil {
		return fmt.Errorf("parse flags: %w", err)
	}
	if *showVersion {
		if _, err := fmt.Fprintln(stderr, version.Version); err != nil {
			return fmt.Errorf("print version: %w", err)
		}
		return nil
	}
	if *token == "" {
		*token = getenv("QUERAVUE_TOKEN")
	}
	if *socket == "" || *token == "" {
		return errors.New("--socket and a token (QUERAVUE_TOKEN or --token) are required")
	}
	log, err := common.logger(stderr)
	if err != nil {
		return err
	}
	dirs, err := common.dirs(getenv)
	if err != nil {
		return err
	}
	return serveCore(coreParams{
		flags: common, log: log, getenv: getenv, dirs: dirs, mode: agent.ModeChild,
		socket: *socket, token: *token, stdin: stdin, stdinEOF: *stdinEOF,
	})
}

type coreParams struct {
	flags    coreFlags
	log      *slog.Logger
	getenv   func(string) string
	dirs     agent.Dirs
	mode     agent.Mode
	socket   string
	token    string
	stdin    io.Reader
	stdinEOF bool
}

// approvalClock is nil in production; the MCP e2e test installs a fake to expire approvals without waiting.
var approvalClock mcp.Clock

// builtinRunners are the job runners of this build; tests append fakes.
var builtinRunners []tasks.Runner

// jobRunners lists the default runners, each replaced by a builtinRunners entry of the same kind.
func jobRunners(deps tasks.RunnerDeps) []tasks.Runner {
	overridden := map[tasks.Kind]bool{}
	for _, r := range builtinRunners {
		overridden[r.Kind()] = true
	}
	var out []tasks.Runner
	for _, r := range tasks.DefaultRunners(deps) {
		if !overridden[r.Kind()] {
			out = append(out, r)
		}
	}
	return append(out, builtinRunners...)
}

func serveCore(p coreParams) error {
	log, getenv := p.log, p.getenv
	configDir, secretsBackend, spoolCap, sessionIdle := p.flags.configDir, p.flags.secretsBackend, p.flags.spoolCap, p.flags.sessionIdle

	instance, err := agent.Acquire(p.dirs)
	if errors.Is(err, agent.ErrAlreadyRunning) {
		return &exitError{code: agent.AlreadyRunningCode, err: errors.New("already running")}
	}
	if err != nil {
		return err
	}
	defer instance.Release()
	socket, token := p.socket, p.token
	runMode := queravuev1.RunMode_RUN_MODE_CHILD
	if p.mode == agent.ModeAgent {
		runMode = queravuev1.RunMode_RUN_MODE_AGENT
		socket = p.dirs.Socket()
		if token, err = instance.RotateToken(); err != nil {
			return err
		}
	}
	log.Info("starting", "version", version.Version, "protocol", version.ProtocolVersion, "pid", os.Getpid(), "mode", string(p.mode))

	connSvc, secretStore, err := newConnectionService(*configDir, *secretsBackend, p.mode == agent.ModeAgent, log)
	if err != nil {
		return err
	}
	actualConfigDir := *configDir
	if actualConfigDir == "" {
		base, err := os.UserConfigDir()
		if err != nil {
			return fmt.Errorf("locate config dir: %w", err)
		}
		actualConfigDir = filepath.Join(base, "Queravue")
	}

	startedAt := time.Now()
	crashreport.Install(filepath.Join(p.dirs.State, agent.LogDirName))
	histStore, err := history.NewStore(filepath.Join(actualConfigDir, "history.db"), history.DefaultCap, log)
	if err != nil {
		return fmt.Errorf("open history store: %w", err)
	}
	defer func() { _ = histStore.Close() }()

	mcpAuditPath := filepath.Join(actualConfigDir, "mcp-audit.ndjson")
	mcpAudit, err := agent.OpenRotatingFile(mcpAuditPath, mcp.AuditFileBytes, mcp.AuditFiles)
	if err != nil {
		return fmt.Errorf("open mcp audit log: %w", err)
	}
	defer func() { _ = mcpAudit.Close() }()
	mcpApprovals := mcp.NewApprovals(mcp.ApprovalsConfig{Clock: approvalClock, Notifier: notify.NewDesktopNotifier(), Log: log})
	defer mcpApprovals.Close()
	mcpServer := mcp.NewServer(mcp.Config{
		Backend: mcp.ServiceBackend{Connections: connSvc}, History: histStore, Audit: mcpAudit, Log: log, Approvals: mcpApprovals,
	})

	spools, err := results.NewManager(results.DefaultBaseDir(), *spoolCap, log)
	if err != nil {
		return err
	}
	defer spools.Shutdown()
	// The shell service needs the session manager, which needs this hook.
	var closeShells atomic.Pointer[func(string)]
	schemaCache := schema.NewCache()
	catalogs := completion.NewManager()
	defer catalogs.Shutdown()
	schemaCache.OnInvalidate(catalogs.Invalidate)
	sessions := session.NewManager(connSvc, session.WithIdleTimeout(*sessionIdle), session.WithLogger(log),
		session.WithOnOpen(func(s *session.Session) {
			if s.Dialect != nil {
				catalogs.Start(s, "")
			}
		}),
		session.WithOnClose(func(id string) {
			spools.CloseSession(id)
			schemaCache.CloseSession(id)
			catalogs.CloseSession(id)
			if f := closeShells.Load(); f != nil {
				(*f)(id)
			}
		}))
	defer sessions.Shutdown()
	shells := api.NewShellService(sessions, connSvc, log)
	shells.SetHistory(histStore)
	closeShellsOfSession := shells.CloseSession
	closeShells.Store(&closeShellsOfSession)

	workspaceSvc := workspace.NewService(workspace.Options{ConfigDir: actualConfigDir, DefaultRoot: getenv("QUERAVUE_WORKSPACE")})

	outputRoots := tasks.NewOutputRoots(actualConfigDir, getenv("QUERAVUE_EXPORTS"))
	runners := jobRunners(tasks.RunnerDeps{
		Connections: connSvc, Roots: outputRoots, Workspace: workspaceSvc,
		Parquet:  transfer.ParquetConfig{Dir: spools.Dir(), MemoryLimit: api.ParquetMemoryLimit},
		StateDir: p.dirs.State,
	})
	notifications := &tasks.LateSink{}
	taskMgr, err := tasks.NewManager(tasks.ManagerConfig{
		DropSyncSlot: func(ctx context.Context, sourceID, handle string) error {
			return syncpg.DropSlot(ctx, connSvc, sourceID, handle, log)
		},
		ConfigDir: actualConfigDir, StateDir: p.dirs.State, Runners: runners, OutputRoots: outputRoots, Sink: notifications, Logger: log,
	})
	if err != nil {
		return fmt.Errorf("open task store: %w", err)
	}
	defer taskMgr.Shutdown(false, 0)
	channels, err := notify.OpenStore(filepath.Join(actualConfigDir, "channels.json"))
	if err != nil {
		return fmt.Errorf("open notification channels: %w", err)
	}
	notifier := notify.NewService(notify.Config{
		Channels: channels, Secrets: secretStore, Runs: taskMgr.Runs, Clock: taskMgr.Clock, Logger: log,
		OnChannelDeleted: func(id string) { taskMgr.Jobs.RemoveNotifyChannel(id) },
	})
	notifications.Bind(notifier)

	signalCtx, stopSignals := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
	defer stopSignals()
	ctx, stop := context.WithCancel(signalCtx)
	var bg sync.WaitGroup
	defer bg.Wait()
	defer stop()
	if p.stdinEOF {
		ctx = watchStdin(ctx, p.stdin, log)
	}
	if err := taskMgr.Start(ctx); err != nil {
		return fmt.Errorf("start scheduler: %w", err)
	}
	bg.Add(1)
	go func() {
		defer bg.Done()
		defer func() {
			if r := recover(); r != nil {
				crashreport.Record("notifier", r)
				log.Error("notifier panic", "panic", r)
			}
		}()
		notifier.Run(ctx)
	}()
	leases := agent.NewLeases(*p.flags.leaseGrace, func() {
		sessions.CloseAll()
		debug.FreeOSMemory()
	})
	binary, _ := os.Executable()

	err = server.Serve(ctx, server.Config{
		SocketPath:    socket,
		StateDir:      p.dirs.State,
		Token:         token,
		RunMode:       runMode,
		Leases:        leases,
		Tasks:         taskMgr,
		Notifications: notifier,
		Agent: api.NewLiveAgentService(api.LiveAgentConfig{
			RunMode: runMode, StartedAt: startedAt, Stop: stop,
			ActiveRuns: taskMgr.Scheduler.ActiveRuns, NextFire: taskMgr.Scheduler.NextFire,
		}),
		OnListening: func() {
			err := instance.PublishDescriptor(agent.Descriptor{
				PID: os.Getpid(), StartedAt: startedAt, Socket: socket, Version: version.Version,
				ProtocolVersion: version.ProtocolVersion, Binary: binary, Mode: p.mode,
			})
			if err != nil {
				log.Error("publish descriptor", "err", err)
			}
		},
		ShutdownTimeout: 5 * time.Second,
		Logger:          log,
		Connections:     connSvc,
		Mcp:             mcpServer,
		McpAuditPath:    mcpAuditPath,
		McpApprovals:    mcpApprovals,
		Assistant:       assistant.NewRegistry(actualConfigDir, secretStore, nil),
		Sessions:        sessions,
		Results:         spools,
		History:         histStore,
		Shells:          shells,
		SchemaCache:     schemaCache,
		Completion:      catalogs,
		Workspace:       workspaceSvc,
	})
	if err != nil {
		return err
	}
	log.Info("stopped")
	return nil
}

// watchStdin returns a context cancelled when stdin reaches EOF. The UI keeps
// the pipe open for the core's lifetime, so EOF means the UI is gone.
func watchStdin(parent context.Context, stdin io.Reader, log *slog.Logger) context.Context {
	ctx, cancel := context.WithCancel(parent)
	go func() {
		defer cancel()
		_, _ = io.Copy(io.Discard, stdin)
		log.Info("stdin closed; parent gone")
	}()
	return ctx
}

// newConnectionService builds the connection manager with all engines.
func newConnectionService(configDir, secretsBackend string, unattended bool, log *slog.Logger) (*connections.Service, secrets.Store, error) {
	if configDir == "" {
		base, err := os.UserConfigDir()
		if err != nil {
			return nil, nil, fmt.Errorf("locate config dir: %w", err)
		}
		configDir = filepath.Join(base, "Queravue")
	}
	var store, raw secrets.Store
	switch secretsBackend {
	case "keychain":
		store = secrets.Keyring{}
		raw = store
		if unattended {
			store = secrets.WithDeadline(store, secrets.DefaultReadDeadline)
		}
	case "memory":
		store = secrets.NewMemory()
		raw = store
	default:
		return nil, nil, fmt.Errorf("invalid --secrets %q: want keychain or memory", secretsBackend)
	}
	reg, err := engines.Registry()
	if err != nil {
		return nil, nil, err
	}
	log.Info("config", "dir", configDir, "secrets", secretsBackend)
	svc := connections.NewService(reg, connections.NewFileStore(configDir), store, connections.WithLogger(log),
		connections.WithKnownHosts(netpath.DefaultUserKnownHosts(), filepath.Join(configDir, "known_hosts")))
	return svc, raw, nil
}

func envInt(getenv func(string) string, key string, def int64) int64 {
	if v, err := strconv.ParseInt(getenv(key), 10, 64); err == nil && v > 0 {
		return v
	}
	return def
}

func envOr(getenv func(string) string, key, def string) string {
	if v := getenv(key); v != "" {
		return v
	}
	return def
}
