package main

import (
	"context"
	"flag"
	"fmt"
	"io"
	"os/signal"
	"syscall"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/metadata"

	"github.com/doubledare704/queravue/core/internal/agent"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/mcp"
)

// runMcpBridge is `queravued mcp`: stdout carries only JSON-RPC, everything else goes to stderr.
func runMcpBridge(args []string, getenv func(string) string, stdin io.Reader, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("queravued mcp", flag.ContinueOnError)
	fs.SetOutput(stderr)
	common := registerCoreFlags(fs, getenv)
	if err := fs.Parse(args); err != nil {
		return fmt.Errorf("parse flags: %w", err)
	}
	log, err := common.logger(stderr)
	if err != nil {
		return err
	}
	dirs, err := common.dirs(getenv)
	if err != nil {
		return err
	}
	startArgs := []string{"--mode", modeProcess, "--secrets", *common.secretsBackend}
	if *common.stateDir != "" {
		startArgs = append(startArgs, "--state-dir", *common.stateDir)
	}
	if *common.configDir != "" {
		startArgs = append(startArgs, "--config-dir", *common.configDir)
	}
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
	defer stop()
	bridge := &mcp.Bridge{
		Dial: func(ctx context.Context) (*mcp.Link, error) {
			if err := runAgentStart(startArgs, getenv, stderr, stderr); err != nil {
				return nil, fmt.Errorf("start agent: %w", err)
			}
			return openAgentSession(ctx, dirs)
		},
		In: stdin, Out: stdout, Log: log,
	}
	return bridge.Run(ctx)
}

func openAgentSession(ctx context.Context, dirs agent.Dirs) (*mcp.Link, error) {
	desc, err := agent.ReadDescriptor(dirs)
	if err != nil {
		return nil, err
	}
	token, err := agent.ReadToken(dirs)
	if err != nil {
		return nil, err
	}
	cc, err := grpc.NewClient("unix://"+desc.Socket, grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		return nil, fmt.Errorf("dial agent: %w", err)
	}
	streamCtx, cancel := context.WithCancel(metadata.AppendToOutgoingContext(context.WithoutCancel(ctx), "authorization", "Bearer "+token))
	stream, err := queravuev1.NewMcpServiceClient(cc).Session(streamCtx)
	if err != nil {
		cancel()
		_ = cc.Close()
		return nil, fmt.Errorf("open mcp session: %w", err)
	}
	return &mcp.Link{
		Frames: mcp.FrameFuncs{
			Recv: func() ([]byte, error) {
				resp, err := stream.Recv()
				if err != nil {
					return nil, fmt.Errorf("receive frame: %w", err)
				}
				return resp.GetJsonRpc(), nil
			},
			Send: func(b []byte) error { return stream.Send(&queravuev1.SessionRequest{JsonRpc: b}) },
		},
		CloseSend: func() { _ = stream.CloseSend() },
		Close:     func() { cancel(); _ = cc.Close() },
	}, nil
}
