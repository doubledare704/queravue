//go:build integration

package syncpg_test

import (
	"context"
	"fmt"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/syncpg"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func TestIntegrationDeleteJobDropsPostgresSlotAndPublication(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	_, _, cfg, _, sec := setupTwoDatabases(t, "qv_delete_job")
	sql := connectDB(t, cfg, sec)
	reg, err := engine.NewRegistry(postgres.New(postgres.VariantPostgres))
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(reg, connections.NewFileStore(t.TempDir()), secrets.NewMemory())
	pass := sec.Reveal()
	source, err := conns.Create(ctx, connections.Connection{Name: "scratch", EngineID: "postgres", Params: cfg.Params}, &pass)
	if err != nil {
		t.Fatal(err)
	}
	manager, err := tasks.NewManager(tasks.ManagerConfig{ConfigDir: t.TempDir(), StateDir: t.TempDir(), DropSyncSlot: func(ctx context.Context, sourceID, handle string) error {
		return syncpg.DropSlot(ctx, conns, sourceID, handle, nil)
	}})
	if err != nil {
		t.Fatal(err)
	}
	defer manager.Shutdown(false, 0)
	jobID := fmt.Sprintf("qv_delete_%d", time.Now().UnixNano())
	handle := logical.SlotName(jobID)
	job, err := manager.Jobs.Create(&v1.Job{Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: &v1.SyncSpec{SourceConnectionId: source.ID}}}, jobID)
	if err != nil {
		t.Fatal(err)
	}
	if err := manager.Runs.ClaimSyncSlot(ctx, job.Id, source.ID, handle); err != nil {
		t.Fatal(err)
	}
	if _, err := sql.Exec(ctx, "SELECT pg_create_logical_replication_slot($1,'pgoutput')", handle); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		cleanup, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = syncpg.DropSlot(cleanup, conns, source.ID, handle, nil)
	})
	if _, err := sql.Exec(ctx, "CREATE PUBLICATION "+pgx.Identifier{handle}.Sanitize()); err != nil {
		t.Fatal(err)
	}
	if err := manager.DeleteJob(ctx, job.Id); err != nil {
		t.Fatal(err)
	}
	var exists bool
	if err := sql.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM pg_replication_slots WHERE slot_name=$1) OR EXISTS(SELECT 1 FROM pg_publication WHERE pubname=$1)`, handle).Scan(&exists); err != nil || exists {
		t.Fatalf("slot or publication still present = %v, err = %v", exists, err)
	}
	if orphans, err := manager.Runs.ListOrphans(ctx, source.ID); err != nil || len(orphans) != 0 {
		t.Fatalf("recorded orphans = %v, %v", orphans, err)
	}
}
