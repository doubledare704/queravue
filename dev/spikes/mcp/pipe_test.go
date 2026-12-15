package main

import (
	"context"
	"io"
	"net"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/modelcontextprotocol/go-sdk/mcp"
)

func startServer(t *testing.T) (socket string, stop func()) {
	t.Helper()
	return startServerWith(t, newMCPServer(filepath.Join(t.TempDir(), "clients.jsonl")))
}

func startServerWith(t *testing.T, srv *mcp.Server) (socket string, stop func()) {
	t.Helper()
	socket = filepath.Join(t.TempDir(), "s.sock")
	lis, err := net.Listen("unix", socket)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() {
		defer close(done)
		_ = serveGRPC(ctx, lis, srv, nil)
	}()
	return socket, func() { cancel(); <-done }
}

func connectThroughBridge(t *testing.T, ctx context.Context, socket string) *mcp.ClientSession {
	t.Helper()
	toBridge, clientOut := io.Pipe()
	clientIn, fromBridge := io.Pipe()
	go func() {
		_ = bridge(ctx, socket, toBridge, fromBridge)
		_ = fromBridge.Close()
	}()
	client := mcp.NewClient(&mcp.Implementation{Name: "spike-test", Version: "0"}, nil)
	cs, err := client.Connect(ctx, &mcp.IOTransport{Reader: clientIn, Writer: clientOut}, nil)
	if err != nil {
		t.Fatal(err)
	}
	return cs
}

func TestToolCallThroughBridgeAndGRPC(t *testing.T) {
	socket, stop := startServer(t)
	defer stop()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	began := time.Now()
	cs := connectThroughBridge(t, ctx, socket)
	defer cs.Close()
	t.Logf("handshake through bridge: %v", time.Since(began))

	tools, err := cs.ListTools(ctx, nil)
	if err != nil || len(tools.Tools) != 1 || tools.Tools[0].Name != "list_connections" {
		t.Fatalf("tools = %+v, err %v", tools, err)
	}

	const calls = 2000
	lat := make([]time.Duration, 0, calls)
	for range calls {
		t0 := time.Now()
		res, err := cs.CallTool(ctx, &mcp.CallToolParams{Name: "list_connections"})
		lat = append(lat, time.Since(t0))
		if err != nil || res.IsError || res.StructuredContent == nil {
			t.Fatalf("call: %+v %v", res, err)
		}
	}
	slices.Sort(lat)
	t.Logf("list_connections round trip over %d calls: p50 %v p99 %v max %v", calls, lat[calls/2], lat[calls*99/100], lat[calls-1])
}

func TestCallFailsWhenServerGoesAway(t *testing.T) {
	socket, stop := startServer(t)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	cs := connectThroughBridge(t, ctx, socket)
	defer cs.Close()
	stop()
	t0 := time.Now()
	_, err := cs.CallTool(ctx, &mcp.CallToolParams{Name: "list_connections"})
	if err == nil || ctx.Err() != nil {
		t.Fatalf("call after the server stopped: err %v, ctx %v", err, ctx.Err())
	}
	t.Logf("call failed after %v: %v", time.Since(t0), err)
}

func TestPanickingToolLeavesServerUp(t *testing.T) {
	srv := newMCPServer("")
	mcp.AddTool(srv, &mcp.Tool{Name: "boom"}, func(context.Context, *mcp.CallToolRequest, struct{}) (*mcp.CallToolResult, struct{}, error) {
		panic("boom")
	})
	socket, stop := startServerWith(t, srv)
	defer stop()
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	cs := connectThroughBridge(t, ctx, socket)
	defer cs.Close()
	if _, err := cs.CallTool(ctx, &mcp.CallToolParams{Name: "boom"}); err == nil {
		t.Fatal("panicking tool reported success")
	}
	if _, err := cs.CallTool(ctx, &mcp.CallToolParams{Name: "list_connections"}); err != nil {
		t.Fatalf("call after panic: %v", err)
	}
}
