// Command mcpspike is spike S1 of iteration 18; see docs/perf/iteration-18.md.
package main

import (
	"context"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"net"
	"os"
	"os/signal"
	"path/filepath"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
)

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "usage: mcpspike serve|bridge [-socket path] [-record file]")
		os.Exit(2)
	}
	fs := flag.NewFlagSet(os.Args[1], flag.ExitOnError)
	socket := fs.String("socket", filepath.Join(os.TempDir(), "queravue-mcp-spike.sock"), "unix socket of the serving process")
	record := fs.String("record", "clients.jsonl", "file the server appends each client's initialize info to")
	frames := fs.String("frames", "", "file the server appends every inbound JSON-RPC frame to")
	_ = fs.Parse(os.Args[2:])
	slog.SetDefault(slog.New(slog.NewTextHandler(os.Stderr, nil)))
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()

	var err error
	switch os.Args[1] {
	case "serve":
		err = serve(ctx, *socket, *record, *frames)
	case "bridge":
		err = bridge(ctx, *socket, os.Stdin, os.Stdout)
	default:
		err = fmt.Errorf("unknown mode %q", os.Args[1])
	}
	if err != nil {
		slog.Error(os.Args[1], "err", err)
		os.Exit(1)
	}
}

func serve(ctx context.Context, socket, record, frames string) error {
	var trace io.Writer
	if frames != "" {
		f, err := os.OpenFile(frames, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o600)
		if err != nil {
			return err
		}
		defer f.Close()
		trace = f
	}
	_ = os.Remove(socket)
	lis, err := net.Listen("unix", socket)
	if err != nil {
		return err
	}
	slog.Info("serving", "socket", socket)
	return serveGRPC(ctx, lis, newMCPServer(record), trace)
}

func bridge(ctx context.Context, socket string, in io.Reader, out io.Writer) error {
	cc, err := grpc.NewClient("unix://"+socket, grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		return err
	}
	defer cc.Close()
	stream, err := cc.NewStream(ctx, &sessionDesc, sessionMethod)
	if err != nil {
		return err
	}
	conn := &frameConn{stream: stream}
	go func() {
		_, _ = io.Copy(conn, in)
		_ = stream.CloseSend()
	}()
	_, err = io.Copy(out, conn)
	return err
}
