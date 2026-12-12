//go:build integration

package synctunnel_test

import (
	"context"
	"fmt"
	"strconv"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/syncpg"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func pgConnect(t *testing.T, port int) *pgx.Conn {
	t.Helper()
	conn, err := pgx.Connect(context.Background(), fmt.Sprintf("host=127.0.0.1 port=%d user=queravue password=queravue dbname=queravue sslmode=disable", port))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.Close(context.Background()) })
	return conn
}

func tableMD5(t *testing.T, conn *pgx.Conn) string {
	t.Helper()
	var hash string
	err := conn.QueryRow(context.Background(), `SELECT COALESCE(md5(string_agg(t::text, E'\n' ORDER BY id)), '') FROM items t`).Scan(&hash)
	if err != nil {
		t.Fatal(err)
	}
	return hash
}

func waitUntil(t *testing.T, timeout time.Duration, what string, cond func() bool) {
	t.Helper()
	for deadline := time.Now().Add(timeout); time.Now().Before(deadline); time.Sleep(100 * time.Millisecond) {
		if cond() {
			return
		}
	}
	t.Fatalf("timed out waiting for %s", what)
}

func TestPostgresSyncThroughSSHTunnel(t *testing.T) {
	stack := startStack(t)
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Minute)
	defer cancel()
	src, dst := pgConnect(t, stack.pgSrc), pgConnect(t, stack.pgDst)
	const ddl = "CREATE TABLE items(id bigint PRIMARY KEY, label text NOT NULL, n int NOT NULL)"
	for _, c := range []*pgx.Conn{src, dst} {
		if _, err := c.Exec(ctx, ddl); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := src.Exec(ctx, "INSERT INTO items SELECT g, 'initial '||g, g FROM generate_series(1,500) g"); err != nil {
		t.Fatal(err)
	}
	svc := stack.services(t)
	sourceID := stack.addTunneled(t, svc, "postgres", "tunnelled source", map[string]string{"host": "pg-src", "port": "5432", "user": "queravue", "database": "queravue"}, "queravue")
	targetID := stack.addTunneled(t, svc, "postgres", "tunnelled target", map[string]string{"host": "pg-dst", "port": "5432", "user": "queravue", "database": "queravue"}, "queravue")

	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(), StateDir: t.TempDir(),
		Runners: tasks.DefaultRunners(tasks.RunnerDeps{Connections: svc}),
		DropSyncSlot: func(ctx context.Context, id, handle string) error {
			return syncpg.DropSlot(ctx, svc, id, handle, nil)
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 5*time.Second)
	job := &v1.Job{Name: "tunnelled replication", Enabled: true, Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: &v1.SyncSpec{
		SourceConnectionId: sourceID, TargetConnectionId: targetID, ReplayDeletes: true, AllowUnboundedWal: true,
		Tables: []*v1.TablePair{{Source: &v1.TableRef{Table: "items"}}},
	}}}
	if gateErr := tasks.GateJob(ctx, mgr.Registry, job, true, time.Now()); gateErr != nil {
		t.Fatalf("gate: %s", gateErr.GetMessage())
	}
	if job, err = mgr.Jobs.Create(job, "tunnel_sync"); err != nil {
		t.Fatal(err)
	}
	if err = mgr.Start(ctx); err != nil {
		t.Fatal(err)
	}
	waitUntil(t, 60*time.Second, "streaming phase", func() bool {
		status, err := mgr.SyncStatus(ctx, job.GetId())
		if err == nil && status.GetPhase() == v1.SyncPhase_SYNC_PHASE_NEEDS_ATTENTION {
			t.Fatalf("sync needs attention: %v", status.GetError())
		}
		return err == nil && status.GetPhase() == v1.SyncPhase_SYNC_PHASE_STREAMING
	})
	if got, want := tableMD5(t, dst), tableMD5(t, src); got != want {
		t.Fatalf("after initial copy: target %s != source %s", got, want)
	}

	const streamed = `
		INSERT INTO items SELECT g, 'streamed '||g, g FROM generate_series(501,800) g;
		UPDATE items SET label = 'updated '||id, n = n + 1 WHERE id % 7 = 0;
		DELETE FROM items WHERE id % 11 = 0`
	if _, err = src.Exec(ctx, streamed); err != nil {
		t.Fatal(err)
	}
	waitUntil(t, 60*time.Second, "streamed changes to reach the target", func() bool {
		return tableMD5(t, dst) == tableMD5(t, src)
	})
	var rows int
	if err = dst.QueryRow(ctx, "SELECT count(*) FROM items").Scan(&rows); err != nil || rows < 500 {
		t.Fatalf("target rows = %d, err = %v", rows, err)
	}

	slotCount := func() string {
		var n int
		if err := src.QueryRow(ctx, "SELECT count(*) FROM pg_replication_slots").Scan(&n); err != nil {
			t.Fatal(err)
		}
		return strconv.Itoa(n)
	}
	if slotCount() != "1" {
		t.Fatalf("slots while streaming = %s, want 1", slotCount())
	}
	if err = mgr.DeleteJob(ctx, job.GetId()); err != nil {
		t.Fatal(err)
	}
	if slotCount() != "0" {
		t.Fatalf("slots after DeleteJob = %s, want 0", slotCount())
	}
	var publications int
	if err = src.QueryRow(ctx, "SELECT count(*) FROM pg_publication").Scan(&publications); err != nil || publications != 0 {
		t.Fatalf("publications after DeleteJob = %d, err = %v", publications, err)
	}
}
