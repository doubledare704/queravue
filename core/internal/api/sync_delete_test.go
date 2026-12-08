package api

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func TestDeleteAnywayPersistsUnreachableSlotForPreflightAfterRestart(t *testing.T) {
	ctx := context.Background()
	const source = "unreachable-source"
	const handle = "queravue_job"
	const secret = "private-row-and-password-canary"
	var output bytes.Buffer
	var attempts int
	cfg := tasks.ManagerConfig{ConfigDir: t.TempDir(), StateDir: t.TempDir(), Logger: slog.New(slog.NewTextHandler(&output, nil)),
		DropSyncSlot: func(_ context.Context, id, slot string) error {
			attempts++
			if id != source || slot != handle {
				t.Fatalf("unexpected cleanup %s %s", id, slot)
			}
			return errors.New(secret)
		},
	}
	reg, err := engine.NewRegistry()
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(reg, connections.NewFileStore(t.TempDir()), secrets.NewMemory())
	mgr, err := tasks.NewManager(cfg)
	if err != nil {
		t.Fatal(err)
	}
	svc := NewSyncService(conns, mgr, nil)
	job, err := mgr.Jobs.Create(&v1.Job{Kind: v1.JobKind_JOB_KIND_SYNC, Enabled: true, Spec: &v1.Job_Sync{Sync: &v1.SyncSpec{SourceConnectionId: source}}}, "job")
	if err != nil {
		t.Fatal(err)
	}
	if err = mgr.Runs.ClaimSyncSlot(ctx, job.Id, source, handle); err != nil {
		t.Fatal(err)
	}
	if err = mgr.Runs.Checkpoints(job.Id, "spec").Save(ctx, "position", time.Now()); err != nil {
		t.Fatal(err)
	}
	drop, err := svc.DropSlot(ctx, &v1.DropSlotRequest{JobId: job.Id, Confirmed: true})
	if err != nil || drop.GetError().GetKind() != v1.CompareErrorKind_COMPARE_ERROR_KIND_PREFLIGHT_FAILED || strings.Contains(drop.String(), secret) {
		t.Fatalf("unreachable source returned %v, %v", drop, err)
	}
	if after, ok := mgr.Jobs.Get(job.Id); !ok || after.GetEnabled() {
		t.Fatal("failed cleanup must keep the paused job")
	}
	if err = mgr.DeleteJob(ctx, job.Id); err != nil {
		t.Fatal(err)
	}
	if attempts != 2 {
		t.Fatalf("cleanup attempts = %d", attempts)
	}
	mgr.Shutdown(false, 0)
	mgr, err = tasks.NewManager(cfg)
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 0)
	if _, ok := mgr.Jobs.Get(job.Id); ok {
		t.Fatal("deleted job survived restart")
	}
	if cp, err := mgr.Runs.Checkpoints(job.Id, "spec").Load(ctx); err != nil || cp != "" {
		t.Fatalf("checkpoint after delete = %s, %v", cp, err)
	}
	preflight, err := NewSyncService(conns, mgr, nil).Preflight(ctx, &v1.PreflightRequest{SourceConnectionId: source, TargetConnectionId: "target", Tables: []*v1.TableRef{{Table: "items"}}})
	if err != nil || len(preflight.GetOrphans()) != 1 || preflight.GetOrphans()[0].GetName() != handle {
		t.Fatalf("offline preflight = %v, %v", preflight, err)
	}
	if strings.Contains(output.String(), secret) {
		t.Fatal("cleanup error leaked to logs")
	}
}

func TestConfirmedDropThenDeleteRemovesOwnedSlotOnce(t *testing.T) {
	ctx := context.Background()
	var calls int
	mgr, err := tasks.NewManager(tasks.ManagerConfig{ConfigDir: t.TempDir(), StateDir: t.TempDir(), DropSyncSlot: func(_ context.Context, source, handle string) error {
		calls++
		if source != "source" || handle != "queravue_one" {
			t.Fatal("cleanup used client-supplied slot metadata")
		}
		return nil
	}})
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 0)
	job, err := mgr.Jobs.Create(&v1.Job{Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: &v1.SyncSpec{SourceConnectionId: "edited", SourceHandle: "queravue_other"}}}, "one")
	if err != nil {
		t.Fatal(err)
	}
	if err = mgr.Runs.ClaimSyncSlot(ctx, job.Id, "source", "queravue_one"); err != nil {
		t.Fatal(err)
	}
	if err = mgr.DropSyncSlot(ctx, job.Id); err != nil {
		t.Fatal(err)
	}
	if err = mgr.DeleteJob(ctx, job.Id); err != nil {
		t.Fatal(err)
	}
	if calls != 1 {
		t.Fatalf("remote drops = %d, want 1", calls)
	}
	if orphans, err := mgr.Runs.ListOrphans(ctx, "source"); err != nil || len(orphans) != 0 {
		t.Fatalf("orphan records = %v, %v", orphans, err)
	}
}
