//go:build integration

package netcells

import (
	"context"
	"io"
	"net"
	"strconv"
	"sync/atomic"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
	"github.com/doubledare704/queravue/core/internal/monitor"
	"github.com/doubledare704/queravue/core/internal/session"
)

func testMonitorTunnel(t *testing.T, draft connections.Connection, secrets connections.Secrets) {
	t.Helper()
	tunnel := *draft.SSH
	proxy, accepted := countBastionConnections(t, net.JoinHostPort(tunnel.Host, strconv.Itoa(tunnel.Port)))
	tunnel.Host, tunnel.Port = "127.0.0.1", proxy.Addr().(*net.TCPAddr).Port
	draft.SSH = &tunnel

	svc := newService(t)
	probe := testTrusting(t, svc, connections.TestRequest{Draft: &draft, Secrets: secrets, Password: secrets.Password})
	if probe.Err != nil {
		t.Fatal(probe.Err)
	}
	ctx, cancel := context.WithTimeout(t.Context(), 15*time.Second)
	defer cancel()
	profile, err := svc.CreateWith(ctx, draft, secrets)
	if err != nil {
		t.Fatal(err)
	}
	sessions := session.NewManager(svc)
	defer sessions.Shutdown()
	before := accepted.Load()
	s, err := sessions.Open(ctx, profile.ID)
	if err != nil {
		t.Fatal(err)
	}
	m := monitor.NewManager(nil)
	watch, err := m.Watch(ctx, s, s.Conn.(engine.Monitor).MetricCatalog(), time.Second)
	if err != nil {
		t.Fatal(err)
	}
	defer watch.Close()
	select {
	case event := <-watch.Events:
		if event.Err != nil || event.Sample == nil {
			t.Fatalf("first monitoring sample: %+v", event)
		}
	case <-ctx.Done():
		t.Fatal(ctx.Err())
	}
	if got := accepted.Load() - before; got != 1 {
		t.Fatalf("session and monitor opened %d SSH connections, want one", got)
	}
	if got := monitorBackendCount(ctx, t, s.Conn); got != 1 {
		t.Fatalf("found %d dedicated PostgreSQL backends, want one", got)
	}

	watch.Close()
	if got := monitorBackendCount(ctx, t, s.Conn); got != 0 {
		t.Fatalf("found %d dedicated backends after watch close", got)
	}
	if got := accepted.Load() - before; got != 1 {
		t.Fatalf("session required a new SSH connection after watch close: %d total", got)
	}
}

func monitorBackendCount(ctx context.Context, t *testing.T, conn engine.Conn) int64 {
	t.Helper()
	var count int64
	sql := "SELECT count(*) FROM pg_stat_activity WHERE application_name = '" + monitorutil.ApplicationName + "'"
	_, err := conn.(engine.Executor).Execute(ctx, engine.Statement{SQL: sql}, monitorCountSink{count: &count})
	if err != nil {
		t.Fatal(err)
	}
	return count
}

type monitorCountSink struct{ count *int64 }

func (monitorCountSink) Columns([]engine.Column) error { return nil }

func (s monitorCountSink) Batch(rows [][]engine.Value) error {
	*s.count = rows[0][0].Int
	return nil
}

func countBastionConnections(t *testing.T, target string) (net.Listener, *atomic.Int64) {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = listener.Close() })
	accepted := &atomic.Int64{}
	go func() {
		for {
			client, err := listener.Accept()
			if err != nil {
				return
			}
			accepted.Add(1)
			go forwardToBastion(client, target)
		}
	}()
	return listener, accepted
}

func forwardToBastion(client net.Conn, target string) {
	defer func() { _ = client.Close() }()
	bastion, err := net.DialTimeout("tcp", target, 5*time.Second)
	if err != nil {
		return
	}
	defer func() { _ = bastion.Close() }()
	go func() {
		_, _ = io.Copy(bastion, client)
		_ = bastion.Close()
	}()
	_, _ = io.Copy(client, bastion)
}
