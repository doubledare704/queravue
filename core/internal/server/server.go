// Package server runs the core's gRPC server on a Unix domain socket.
package server

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"os"
	"path/filepath"
	"runtime"
	"time"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"
	"google.golang.org/grpc"

	"github.com/doubledare704/queravue/core/internal/agent"
	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/assistant"
	"github.com/doubledare704/queravue/core/internal/completion"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/diagram"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/mcp"
	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/results"
	"github.com/doubledare704/queravue/core/internal/schema"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

// Config configures Serve.
type Config struct {
	// SocketPath is the Unix socket to listen on. Its parent directory must exist.
	SocketPath string
	// Token is the per-launch auth token every request must present.
	Token string
	// ShutdownTimeout bounds graceful shutdown before connections are cut.
	ShutdownTimeout time.Duration
	// Logger receives structured logs. Defaults to slog.Default().
	Logger *slog.Logger
	// OnListening, if set, is called once the socket accepts connections.
	OnListening func()
	// Connections backs ConnectionService. Nil leaves the service unregistered.
	Connections *connections.Service
	// Workspace backs WorkspaceService. Nil leaves the service unregistered.
	Workspace *workspace.Service
	// Shells backs ShellService. If nil, a handler is created when Sessions
	// and Results are set; pass one to close shells when sessions close.
	Shells *api.ShellService
	// Sessions and Results back SessionService and QueryService. Both must be
	// set to register them.
	Sessions    *session.Manager
	Results     *results.Manager
	History     *history.Store
	SchemaCache *schema.Cache
	// Completion holds the schema catalogs behind CompletionService. If nil, one is created.
	Completion *completion.Manager
	// Tasks backs TaskService and adds the "tasks" capability. Nil leaves
	// every TaskService RPC FAILED_PRECONDITION.
	Tasks *tasks.Manager
	// Notifications backs the channel RPCs of TaskService.
	Notifications *notify.Service
	// Agent replaces the stub AgentService and adds the "agent" capability.
	Agent *api.LiveAgentService
	// Assistant backs AssistantService. Nil leaves every RPC Unimplemented.
	Assistant *assistant.Registry
	// Mcp serves McpService.Session and adds the "mcp" capability. Nil leaves Session Unimplemented.
	Mcp *mcpsdk.Server
	// McpAuditPath is the NDJSON audit log ListAudit reads.
	McpAuditPath string
	// McpApprovals serves WatchApprovals and DecideApproval. Nil leaves them Unimplemented.
	McpApprovals *mcp.Approvals
	// StateDir holds data diff files; empty leaves compare_data off.
	StateDir string
	// RunMode is reported by Hello. Zero means child.
	RunMode queravuev1.RunMode
	// Leases is held by every open Health stream.
	Leases *agent.Leases
	// PeerUID overrides the peer credential lookup (tests). Nil uses the OS.
	PeerUID PeerUIDFunc
}

// Serve listens on cfg.SocketPath and serves until ctx is cancelled, then
// shuts down gracefully and removes the socket file.
func Serve(ctx context.Context, cfg Config) error {
	if cfg.SocketPath == "" {
		return errors.New("server: socket path is required")
	}
	if cfg.Token == "" {
		return errors.New("server: token is required")
	}
	log := cfg.Logger
	if log == nil {
		log = slog.Default()
	}
	if cfg.ShutdownTimeout <= 0 {
		cfg.ShutdownTimeout = 5 * time.Second
	}

	lis, err := listenUnix(cfg.SocketPath)
	if err != nil {
		return err
	}
	// Close also unlinks the socket file for listeners created by net.Listen.
	defer func() { _ = lis.Close() }()
	serveLis := restrictToCurrentUser(lis, cfg.PeerUID, log)

	token := []byte(cfg.Token)
	srv := grpc.NewServer(
		// Documents can be up to 16 MiB of BSON, more as Extended JSON (ADR 0009).
		grpc.MaxRecvMsgSize(48<<20), grpc.MaxSendMsgSize(48<<20),
		grpc.ChainUnaryInterceptor(logUnary(log), recoverUnary(log), authUnary(token)),
		grpc.ChainStreamInterceptor(logStream(log), recoverStream(log), authStream(token)),
	)
	draining := make(chan struct{})
	coreSvc := api.NewCoreService(draining)
	coreSvc.SetRunMode(cfg.RunMode)
	coreSvc.SetLeases(cfg.Leases)
	if cfg.Agent != nil {
		cfg.Agent.SetInstanceID(coreSvc.InstanceID())
	}
	queravuev1.RegisterCoreServiceServer(srv, coreSvc)
	taskSvc := api.NewTaskService(cfg.Tasks, cfg.RunMode == queravuev1.RunMode_RUN_MODE_AGENT)
	taskSvc.SetNotifications(cfg.Notifications)
	queravuev1.RegisterTaskServiceServer(srv, taskSvc)
	if cfg.Tasks != nil {
		coreSvc.AddCapability(api.CapabilityTasks)
	}
	if cfg.Connections != nil {
		queravuev1.RegisterConnectionServiceServer(srv, api.NewConnectionService(cfg.Connections))
		queravuev1.RegisterSyncServiceServer(srv, api.NewSyncService(cfg.Connections, cfg.Tasks, log))
		coreSvc.AddCapability(api.CapabilitySyncPG)
		if cfg.Tasks != nil {
			if _, ok := cfg.Tasks.Registry.Runner(tasks.KindSync); ok {
				coreSvc.AddCapability(api.CapabilitySyncMongo)
			}
		}
	}
	var assistantSvc *api.AssistantService
	if cfg.Assistant != nil {
		assistantSvc = api.NewAssistantService(cfg.Assistant)
	}
	if cfg.Sessions != nil && cfg.Results != nil {
		queravuev1.RegisterSessionServiceServer(srv, api.NewSessionService(cfg.Sessions))
		querySvc := api.NewQueryService(cfg.Sessions, cfg.Results, log)
		if cfg.History != nil {
			querySvc.SetHistory(cfg.History)
		}
		queravuev1.RegisterQueryServiceServer(srv, querySvc)
		schemaCache := cfg.SchemaCache
		if schemaCache == nil {
			schemaCache = schema.NewCache()
		}
		catalogs := cfg.Completion
		if catalogs == nil {
			catalogs = completion.NewManager()
			defer catalogs.Shutdown()
			schemaCache.OnInvalidate(catalogs.Invalidate)
		}
		querySvc.SetSchemaChangeHook(func(sessionID string) { schemaCache.Invalidate(sessionID, nil) })
		queravuev1.RegisterSchemaServiceServer(srv, api.NewSchemaService(cfg.Sessions, schemaCache))
		docSvc := api.NewDocumentService(cfg.Sessions, cfg.Connections, log)
		docSvc.SetMongoCatalog(catalogs.Mongo())
		if cfg.History != nil {
			docSvc.SetHistory(cfg.History)
		}
		queravuev1.RegisterDocumentServiceServer(srv, docSvc)
		queravuev1.RegisterGridFsServiceServer(srv, api.NewGridFsService(cfg.Sessions, cfg.Connections, log))
		transferSvc := api.NewTransferService(cfg.Sessions, cfg.Results, cfg.Connections, log)
		transferSvc.SetSchemaChangeHook(func(sessionID string) { schemaCache.Invalidate(sessionID, nil) })
		queravuev1.RegisterTransferServiceServer(srv, transferSvc)
		queravuev1.RegisterMockDataServiceServer(srv, api.NewMockDataService(cfg.Sessions, cfg.Connections, log))
		explainSvc := api.NewExplainService(cfg.Sessions, cfg.Connections, log)
		if cfg.History != nil {
			explainSvc.SetHistory(cfg.History)
		}
		queravuev1.RegisterExplainServiceServer(srv, explainSvc)
		queravuev1.RegisterMonitorServiceServer(srv, api.NewMonitorService(cfg.Sessions))
		if cfg.Agent != nil {
			queravuev1.RegisterAgentServiceServer(srv, cfg.Agent)
			coreSvc.AddCapability(api.CapabilityAgent)
		} else {
			queravuev1.RegisterAgentServiceServer(srv, api.NewAgentService())
		}
		queravuev1.RegisterKeyValueServiceServer(srv, api.NewKeyValueService(cfg.Sessions, cfg.Connections, log))
		shellSvc := cfg.Shells
		if shellSvc == nil {
			shellSvc = api.NewShellService(cfg.Sessions, cfg.Connections, log)
			if cfg.History != nil {
				shellSvc.SetHistory(cfg.History)
			}
		}
		defer shellSvc.Shutdown()
		queravuev1.RegisterShellServiceServer(srv, shellSvc)
		queravuev1.RegisterTableServiceServer(srv, api.NewTableService(cfg.Sessions, cfg.Results, cfg.Connections, cfg.History, log))
		queravuev1.RegisterIndexServiceServer(srv, api.NewIndexService(cfg.Sessions, cfg.Connections, cfg.History, schemaCache, log))
		design := api.NewSchemaDesignService(cfg.Sessions, cfg.Connections, cfg.History, schemaCache, log)
		queravuev1.RegisterSchemaDesignServiceServer(srv, design)
		compareSvc := api.NewCompareService(cfg.Sessions, cfg.Connections, cfg.History, schemaCache, log)
		queravuev1.RegisterCompareServiceServer(srv, compareSvc)
		defer compareSvc.Shutdown()
		coreSvc.AddCapability(api.CapabilityCompareSchema)
		if cfg.StateDir != "" {
			compareSvc.SetStateDir(cfg.StateDir)
			if err := datadiff.Sweep(ctx, cfg.StateDir, time.Now()); err != nil {
				log.Warn("sweep stale data diff files", "err", err)
			}
			coreSvc.AddCapability(api.CapabilityCompareData)
		}
		queravuev1.RegisterValidationServiceServer(srv, api.NewValidationService(cfg.Sessions, cfg.Connections, cfg.History))
		queravuev1.RegisterStatsServiceServer(srv, api.NewStatsService(cfg.Sessions))
		queravuev1.RegisterCompletionServiceServer(srv, api.NewCompletionService(cfg.Sessions, catalogs))
		graphs := diagram.NewStore()
		schemaCache.OnInvalidate(graphs.Invalidate)
		queravuev1.RegisterDiagramServiceServer(srv, api.NewDiagramService(cfg.Sessions, graphs, design))
		if assistantSvc != nil {
			assistantSvc.SetContextSource(cfg.Sessions, assistant.Source{Connections: cfg.Connections, Catalogs: catalogs, Graphs: graphs})
			coreSvc.AddCapability(api.CapabilityAssistant)
		}
		queravuev1.RegisterQueryBuilderServiceServer(srv, api.NewQueryBuilderService(cfg.Sessions))
	}
	if cfg.Workspace != nil {
		queravuev1.RegisterWorkspaceServiceServer(srv, api.NewWorkspaceService(cfg.Workspace))
		queravuev1.RegisterDashboardServiceServer(srv, api.NewDashboardService(cfg.Sessions, cfg.Connections, cfg.Workspace, log))
		coreSvc.AddCapability(api.CapabilityDashboards)
	}
	if cfg.History != nil {
		queravuev1.RegisterHistoryServiceServer(srv, api.NewHistoryService(cfg.History))
	}
	if assistantSvc != nil {
		queravuev1.RegisterAssistantServiceServer(srv, assistantSvc)
	} else {
		queravuev1.RegisterAssistantServiceServer(srv, queravuev1.UnimplementedAssistantServiceServer{})
	}
	queravuev1.RegisterRbacServiceServer(srv, api.NewRbacService(cfg.Sessions, cfg.Connections, cfg.History, log))
	queravuev1.RegisterMcpServiceServer(srv, api.NewMcpService(cfg.Mcp, cfg.McpAuditPath, cfg.McpApprovals))
	if cfg.Mcp != nil {
		coreSvc.AddCapability(api.CapabilityMcp)
	}

	serveErr := make(chan error, 1)
	go func() { serveErr <- srv.Serve(serveLis) }()
	log.Info("listening", "socket", cfg.SocketPath)
	if cfg.OnListening != nil {
		cfg.OnListening()
	}

	select {
	case err := <-serveErr:
		return fmt.Errorf("server: serve: %w", err)
	case <-ctx.Done():
	}

	log.Info("shutting down")
	close(draining)
	if cfg.McpApprovals != nil {
		cfg.McpApprovals.Close()
	}
	stopped := make(chan struct{})
	go func() {
		srv.GracefulStop()
		close(stopped)
	}()
	select {
	case <-stopped:
	case <-time.After(cfg.ShutdownTimeout):
		log.Warn("graceful shutdown timed out; forcing stop")
		srv.Stop()
	}
	return nil
}

// listenUnix removes a stale socket at path, listens, and restricts the
// socket to the current user.
func listenUnix(path string) (net.Listener, error) {
	if fi, err := os.Lstat(path); err == nil {
		if fi.Mode()&os.ModeSocket == 0 {
			return nil, fmt.Errorf("server: %s exists and is not a socket", path)
		}
		if err := os.Remove(path); err != nil {
			return nil, fmt.Errorf("server: remove stale socket: %w", err)
		}
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return nil, fmt.Errorf("server: create socket dir: %w", err)
	}
	lis, err := net.Listen("unix", path)
	if err != nil {
		return nil, fmt.Errorf("server: listen: %w", err)
	}
	if err := os.Chmod(path, 0o600); err != nil {
		_ = lis.Close()
		return nil, fmt.Errorf("server: chmod socket: %w", err)
	}
	return lis, nil
}

func restrictToCurrentUser(lis net.Listener, peerUID PeerUIDFunc, log *slog.Logger) net.Listener {
	if peerUID == nil {
		if runtime.GOOS != "linux" && runtime.GOOS != "darwin" {
			return lis
		}
		peerUID = systemPeerUID
	}
	uid := uint32(os.Getuid()) //nolint:gosec // uids are non-negative on the unix platforms that reach here
	return newPeerCheckListener(lis, uid, peerUID, log)
}
