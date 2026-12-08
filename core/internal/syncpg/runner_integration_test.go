//go:build integration

package syncpg_test

import (
	"bytes"
	"context"
	"fmt"
	"log/slog"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/syncpg"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

type syncNotices chan tasks.Notification

func (n syncNotices) Emit(_ context.Context, _ *v1.Job, notice tasks.Notification) {
	select {
	case n <- notice:
	default:
	}
}

func TestIntegrationSyncRunnerRestartsFromCheckpoint(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	_, _, srcCfg, dstCfg, secret := setupTwoDatabases(t, "qv_sync_runner")
	src, dst := connectDB(t, srcCfg, secret), connectDB(t, dstCfg, secret)
	if _, err := src.Exec(ctx, "CREATE TABLE items(id bigint PRIMARY KEY, label text NOT NULL); INSERT INTO items VALUES (1,'copy row'),(2,'updated later')"); err != nil {
		t.Fatal(err)
	}
	if _, err := dst.Exec(ctx, "CREATE TABLE items(id bigint PRIMARY KEY, label text NOT NULL)"); err != nil {
		t.Fatal(err)
	}
	registry, err := engine.NewRegistry(postgres.New(postgres.VariantPostgres))
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(registry, connections.NewFileStore(t.TempDir()), secrets.NewMemory())
	add := func(name string, cfg engine.Config) string {
		t.Helper()
		password := secret.Reveal()
		conn, err := conns.Create(ctx, connections.Connection{Name: name, EngineID: "postgres", Params: cfg.Params}, &password)
		if err != nil {
			t.Fatal(err)
		}
		return conn.ID
	}
	sourceID, targetID := add("scratch source", srcCfg), add("scratch target", dstCfg)
	var processLog bytes.Buffer
	notices := make(syncNotices, 8)
	cfg := tasks.ManagerConfig{ConfigDir: t.TempDir(), StateDir: t.TempDir(), Sink: notices, Logger: slog.New(slog.NewTextHandler(&processLog, nil)), DropSyncSlot: func(ctx context.Context, id, handle string) error {
		return syncpg.DropSlot(ctx, conns, id, handle, nil)
	}}
	open := func() *tasks.Manager {
		t.Helper()
		cfg.Runners = tasks.DefaultRunners(tasks.RunnerDeps{Connections: conns})
		mgr, err := tasks.NewManager(cfg)
		if err != nil {
			t.Fatal(err)
		}
		return mgr
	}
	mgr := open()
	defer func() { mgr.Shutdown(false, 5*time.Second) }()
	job := &v1.Job{Name: "scratch replication", Enabled: true, Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: &v1.SyncSpec{SourceConnectionId: sourceID, TargetConnectionId: targetID, ReplayDeletes: true, Tables: []*v1.TablePair{{Source: &v1.TableRef{Table: "items"}}}}}}
	if err := tasks.GateJob(ctx, mgr.Registry, job, true, time.Now()); err != nil {
		t.Fatal(err)
	}
	job, err = mgr.Jobs.Create(job, "sync_runner")
	if err != nil {
		t.Fatal(err)
	}
	if err = mgr.Start(ctx); err != nil {
		t.Fatal(err)
	}
	var first string
	waitUntil(t, 10*time.Second, func() bool {
		status, err := mgr.SyncStatus(ctx, job.GetId())
		if err == nil && status.GetPhase() == v1.SyncPhase_SYNC_PHASE_STREAMING {
			first = status.GetCheckpoint()
		}
		return first != ""
	})
	mgr.Shutdown(false, 10*time.Second)
	if _, err = src.Exec(ctx, "DELETE FROM items WHERE id=1; UPDATE items SET label='restarted' WHERE id=2; INSERT INTO items VALUES (3,'while offline')"); err != nil {
		t.Fatal(err)
	}
	mgr = open()
	if err = mgr.Start(ctx); err != nil {
		t.Fatal(err)
	}
	waitUntil(t, 10*time.Second, func() bool {
		status, err := mgr.SyncStatus(ctx, job.GetId())
		return err == nil && status.GetCheckpoint() != "" && status.GetCheckpoint() != first
	})
	if got, want := tableMD5(t, dst, "items", "id"), tableMD5(t, src, "items", "id"); got != want {
		t.Fatalf("source and target differ: %s != %s", got, want)
	}
	const canary = "qv_sensitive_document_value"
	if _, err = dst.Exec(ctx, "ALTER TABLE items ADD CHECK (id < 4)"); err != nil {
		t.Fatal(err)
	}
	if _, err = src.Exec(ctx, "INSERT INTO items VALUES (4,$1)", canary); err != nil {
		t.Fatal(err)
	}
	var notice tasks.Notification
	for notice.Status != tasks.StatusNeedsAttention {
		select {
		case notice = <-notices:
		case <-ctx.Done():
			t.Fatal("sync attention notification was not delivered")
		}
	}
	lines, err := mgr.Runs.Lines(ctx, notice.RunID, 0, 100)
	if err != nil {
		t.Fatal(err)
	}
	state, err := mgr.SyncStatus(ctx, job.GetId())
	if err != nil {
		t.Fatal(err)
	}
	if err = mgr.DeleteJob(ctx, job.GetId()); err != nil {
		t.Fatal(err)
	}
	mgr.Shutdown(false, 5*time.Second)
	output := fmt.Sprint(notice, lines, state, processLog.String())
	if strings.Contains(output, canary) || strings.Contains(output, "password="+secret.Reveal()) {
		t.Fatal("sync output contained a value or credentials")
	}
}
