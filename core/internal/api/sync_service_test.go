package api

import (
	"context"
	"io"
	"log/slog"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

type syncStatusTestStream struct {
	queravuev1.SyncService_GetSyncStatusServer
}

func (syncStatusTestStream) Context() context.Context { return context.Background() }

func TestSyncServiceValidationAndDropSlotConfirmation(t *testing.T) {
	reg, err := engine.NewRegistry()
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(reg, connections.NewFileStore(t.TempDir()), secrets.NewMemory())
	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(),
		StateDir:  t.TempDir(),
		Logger:    slog.New(slog.NewTextHandler(io.Discard, nil)),
	})
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 0)

	svc := NewSyncService(conns, mgr, nil)
	ctx := context.Background()

	resp, err := svc.Preflight(ctx, &queravuev1.PreflightRequest{})
	if err != nil {
		t.Fatalf("Preflight returned gRPC error: %v", err)
	}
	if resp.GetError().GetKind() != queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID {
		t.Fatalf("expected INVALID, got %v", resp.GetError().GetKind())
	}

	dropResp, err := svc.DropSlot(ctx, &queravuev1.DropSlotRequest{JobId: "job1", Confirmed: false})
	if err != nil {
		t.Fatalf("DropSlot returned gRPC error: %v", err)
	}
	if dropResp.GetError().GetKind() != queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Fatalf("expected CONFIRMATION_REQUIRED, got %v", dropResp.GetError().GetKind())
	}

	if err := svc.GetSyncStatus(&queravuev1.GetSyncStatusRequest{JobId: "job1"}, syncStatusTestStream{}); status.Code(err) != codes.NotFound {
		t.Fatalf("GetSyncStatus code = %v, want NotFound", status.Code(err))
	}
}
