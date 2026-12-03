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
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func TestTasksCapabilityFollowsTheScheduler(t *testing.T) {
	for _, withTasks := range []bool{false, true} {
		sock := shortSocketPath(t)
		cfg := Config{SocketPath: sock, Token: testToken, Logger: slog.New(slog.NewTextHandler(io.Discard, nil))}
		if withTasks {
			mgr, err := tasks.NewManager(tasks.ManagerConfig{ConfigDir: t.TempDir(), StateDir: t.TempDir(), Logger: cfg.Logger})
			if err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { mgr.Shutdown(false, 0) })
			cfg.Tasks = mgr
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
		if err != nil {
			t.Fatal(err)
		}
		_, jobsErr := queravuev1.NewTaskServiceClient(conn).ListJobs(callCtx, &queravuev1.ListJobsRequest{})
		stop()
		_ = conn.Close()
		cancel()
		if err := <-done; err != nil {
			t.Error(err)
		}
		if got := slices.Contains(hello.GetCapabilities(), "tasks"); got != withTasks {
			t.Errorf("withTasks=%v: tasks capability = %v", withTasks, got)
		}
		if !withTasks && status.Code(jobsErr) != codes.FailedPrecondition {
			t.Errorf("ListJobs without scheduler: code = %v", status.Code(jobsErr))
		}
		if withTasks && jobsErr != nil {
			t.Errorf("ListJobs with scheduler: %v", jobsErr)
		}
	}
}
