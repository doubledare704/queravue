package server

import (
	"context"
	"io"
	"log/slog"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

func TestDashboardsCapabilityFollowsTheWorkspace(t *testing.T) {
	for _, withWorkspace := range []bool{false, true} {
		sock := shortSocketPath(t)
		cfg := Config{SocketPath: sock, Token: testToken, Logger: slog.New(slog.NewTextHandler(io.Discard, nil))}
		if withWorkspace {
			cfg.Workspace = workspace.NewService(workspace.Options{ConfigDir: t.TempDir(), DefaultRoot: t.TempDir()})
		}
		ready := make(chan struct{})
		cfg.OnListening = func() { close(ready) }
		ctx, cancel := context.WithCancel(context.Background())
		done := make(chan error, 1)
		go func() { done <- Serve(ctx, cfg) }()
		<-ready
		conn, err := grpc.NewClient("unix://"+filepath.ToSlash(sock), grpc.WithTransportCredentials(insecure.NewCredentials()))
		if err != nil {
			t.Fatal(err)
		}
		callCtx, stop := context.WithTimeout(withToken(ctx, testToken), 5*time.Second)
		hello, err := queravuev1.NewCoreServiceClient(conn).Hello(callCtx, &queravuev1.HelloRequest{})
		stop()
		_ = conn.Close()
		cancel()
		if serveErr := <-done; serveErr != nil {
			t.Error(serveErr)
		}
		if err != nil {
			t.Fatal(err)
		}
		if got := slices.Contains(hello.GetCapabilities(), "dashboards"); got != withWorkspace {
			t.Errorf("withWorkspace=%v: dashboards capability = %v", withWorkspace, got)
		}
	}
}
