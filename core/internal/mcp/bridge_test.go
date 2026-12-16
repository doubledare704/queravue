package mcp

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"
	"go.uber.org/goleak"
)

type probeServer struct {
	started chan struct{}
}

type empty struct{}

func newProbeServer() (*mcpsdk.Server, *probeServer) {
	p := &probeServer{started: make(chan struct{}, 4)}
	srv := mcpsdk.NewServer(&mcpsdk.Implementation{Name: "probe", Version: "1"}, nil)
	mcpsdk.AddTool(srv, &mcpsdk.Tool{Name: "ping"}, func(context.Context, *mcpsdk.CallToolRequest, empty) (*mcpsdk.CallToolResult, empty, error) {
		return nil, empty{}, nil
	})
	mcpsdk.AddTool(srv, &mcpsdk.Tool{Name: "block"}, func(ctx context.Context, _ *mcpsdk.CallToolRequest, _ empty) (*mcpsdk.CallToolResult, empty, error) {
		p.started <- struct{}{}
		<-ctx.Done()
		return nil, empty{}, ctx.Err()
	})
	return srv, p
}

type fakeAgent struct {
	srv   *mcpsdk.Server
	dials atomic.Int32
	mu    sync.Mutex
	kills []func()
	wg    sync.WaitGroup
}

func (a *fakeAgent) dial(context.Context) (*Link, error) {
	a.dials.Add(1)
	up, down, dead := make(chan []byte), make(chan []byte), make(chan struct{})
	sendClosed := make(chan struct{})
	var once sync.Once
	kill := func() { once.Do(func() { close(dead) }) }
	a.mu.Lock()
	a.kills = append(a.kills, kill)
	a.mu.Unlock()
	serverSide := FrameFuncs{
		Recv: func() ([]byte, error) {
			select {
			case b := <-up:
				return b, nil
			case <-sendClosed:
				return nil, io.EOF
			case <-dead:
				return nil, errors.New("killed")
			}
		},
		Send: func(b []byte) error {
			select {
			case down <- b:
				return nil
			case <-dead:
				return errors.New("killed")
			}
		},
	}
	ctx, cancel := context.WithCancel(context.Background())
	a.wg.Add(1)
	go func() {
		defer a.wg.Done()
		defer kill()
		defer cancel()
		_ = ServeSession(ctx, a.srv, serverSide)
	}()
	go func() { <-dead; cancel() }()
	return &Link{
		Frames: FrameFuncs{
			Recv: func() ([]byte, error) {
				select {
				case b := <-down:
					return b, nil
				case <-dead:
					return nil, io.EOF
				}
			},
			Send: func(b []byte) error {
				select {
				case up <- b:
					return nil
				case <-dead:
					return errors.New("link is dead")
				}
			},
		},
		CloseSend: func() { close(sendClosed) },
		Close:     kill,
	}, nil
}

func (a *fakeAgent) killAll() {
	a.mu.Lock()
	defer a.mu.Unlock()
	for _, kill := range a.kills {
		kill()
	}
}

func TestBridgeFailsInFlightCallAndReattachesForTheNext(t *testing.T) {
	defer goleak.VerifyNone(t)
	srv, probe := newProbeServer()
	agent := &fakeAgent{srv: srv}
	inR, inW := io.Pipe()
	outR, outW := io.Pipe()
	bridge := &Bridge{Dial: agent.dial, In: inR, Out: outW, Log: slog.New(slog.DiscardHandler)}
	done := make(chan error, 1)
	go func() { done <- bridge.Run(t.Context()); _ = outW.Close() }()

	client, err := mcpsdk.NewClient(&mcpsdk.Implementation{Name: "bridge-test", Version: "1"}, nil).
		Connect(t.Context(), &mcpsdk.IOTransport{Reader: outR, Writer: inW}, nil)
	if err != nil {
		t.Fatal(err)
	}
	call := func(name string) error {
		ctx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
		defer cancel()
		_, err := client.CallTool(ctx, &mcpsdk.CallToolParams{Name: name})
		return err
	}
	if err := call("ping"); err != nil {
		t.Fatalf("first call: %v", err)
	}

	blocked := make(chan error, 1)
	go func() { blocked <- call("block") }()
	<-probe.started
	agent.killAll()
	if err := <-blocked; err == nil {
		t.Fatal("in-flight call survived the agent dying")
	}

	if err := call("ping"); err != nil {
		t.Fatalf("call after reattach: %v", err)
	}
	if n := agent.dials.Load(); n != 2 {
		t.Errorf("dials = %d, want 2", n)
	}

	_ = client.Close()
	if err := <-done; err != nil {
		t.Errorf("bridge: %v", err)
	}
	agent.wg.Wait()
}

func TestBridgeReportsDialFailureAsJSONRPCError(t *testing.T) {
	defer goleak.VerifyNone(t)
	inR, inW := io.Pipe()
	outR, outW := io.Pipe()
	bridge := &Bridge{
		Dial: func(context.Context) (*Link, error) { return nil, errors.New("no agent") },
		In:   inR, Out: outW, Log: slog.New(slog.DiscardHandler),
	}
	done := make(chan error, 1)
	go func() { done <- bridge.Run(t.Context()) }()
	go func() { _, _ = inW.Write([]byte(`{"jsonrpc":"2.0","id":7,"method":"tools/list"}` + "\n")) }()
	buf := make([]byte, 512)
	n, err := outR.Read(buf)
	if err != nil {
		t.Fatal(err)
	}
	got := string(buf[:n])
	if want := `"id":7`; !strings.Contains(got, want) || !strings.Contains(got, "no agent") {
		t.Errorf("reply = %q", got)
	}
	_ = inW.Close()
	if err := <-done; err != nil {
		t.Error(err)
	}
}
