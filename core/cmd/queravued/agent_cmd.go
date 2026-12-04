package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/metadata"

	"github.com/doubledare704/queravue/core/internal/agent"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const notRunningExitCode = 3

func runAgentCommand(args []string, getenv func(string) string, stdout, stderr io.Writer) error {
	if len(args) == 0 {
		return errors.New("usage: queravued agent run|install|uninstall|start|stop|status")
	}
	switch args[0] {
	case "run":
		return runAgent(args[1:], getenv, stderr)
	case "status":
		return runAgentStatus(args[1:], getenv, stdout, stderr)
	case "stop":
		return runAgentStop(args[1:], getenv, stderr)
	case "install":
		return runAgentInstall(args[1:], getenv, stdout, stderr)
	case "uninstall":
		return runAgentUninstall(args[1:], getenv, stdout, stderr)
	case "start":
		return runAgentStart(args[1:], getenv, stdout, stderr)
	}
	return fmt.Errorf("unknown agent command %q", args[0])
}

func runAgent(args []string, getenv func(string) string, stderr io.Writer) error {
	fs := flag.NewFlagSet("queravued agent run", flag.ContinueOnError)
	fs.SetOutput(stderr)
	common := registerCoreFlags(fs, getenv)
	if err := fs.Parse(args); err != nil {
		return fmt.Errorf("parse flags: %w", err)
	}
	dirs, err := common.dirs(getenv)
	if err != nil {
		return err
	}
	logFile, err := agent.OpenRotatingFile(dirs.Log(), agent.LogMaxBytes, agent.LogRotatedFiles)
	if err != nil {
		return err
	}
	defer func() { _ = logFile.Close() }()
	log, err := common.logger(logFile)
	if err != nil {
		return err
	}
	return serveCore(coreParams{flags: common, log: log, getenv: getenv, dirs: dirs, mode: agent.ModeAgent})
}

type agentStatus struct {
	Running    bool              `json:"running"`
	Descriptor *agent.Descriptor `json:"descriptor,omitempty"`
}

func currentAgentStatus(dirs agent.Dirs) (agentStatus, error) {
	running, err := agent.Probe(dirs)
	if err != nil || !running {
		return agentStatus{}, err
	}
	d, err := agent.ReadDescriptor(dirs)
	if errors.Is(err, os.ErrNotExist) {
		return agentStatus{Running: true}, nil
	}
	if err != nil {
		return agentStatus{}, err
	}
	return agentStatus{Running: true, Descriptor: &d}, nil
}

func runAgentStop(args []string, getenv func(string) string, stderr io.Writer) error {
	fs := flag.NewFlagSet("queravued agent stop", flag.ContinueOnError)
	fs.SetOutput(stderr)
	common := registerCoreFlags(fs, getenv)
	drain := fs.Bool("drain", true, "let running jobs finish first")
	wait := fs.Duration("wait", agent.DrainTimeout, "longest drain")
	if err := fs.Parse(args); err != nil {
		return fmt.Errorf("parse flags: %w", err)
	}
	dirs, err := common.dirs(getenv)
	if err != nil {
		return err
	}
	return stopAgent(dirs, *drain, *wait)
}

func stopAgent(dirs agent.Dirs, drain bool, wait time.Duration) error {
	status, err := currentAgentStatus(dirs)
	if err != nil {
		return err
	}
	if !status.Running {
		return nil
	}
	if status.Descriptor == nil || status.Descriptor.Mode != agent.ModeAgent {
		return errors.New("the running core is not a background agent; close the app instead")
	}
	wait = max(wait, 0)
	if err := requestStop(dirs, status.Descriptor.Socket, drain, wait); err != nil {
		return err
	}
	return waitUntilStopped(dirs, wait+5*time.Second)
}

func requestStop(dirs agent.Dirs, socket string, drain bool, wait time.Duration) error {
	token, err := agent.ReadToken(dirs)
	if err != nil {
		return err
	}
	conn, err := grpc.NewClient("unix://"+socket, grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		return fmt.Errorf("dial agent: %w", err)
	}
	defer func() { _ = conn.Close() }()
	ctx, cancel := context.WithTimeout(metadata.AppendToOutgoingContext(context.Background(), "authorization", "Bearer "+token), 10*time.Second)
	defer cancel()
	wait = max(wait, 0)
	_, err = queravuev1.NewAgentServiceClient(conn).StopAgent(ctx, &queravuev1.StopAgentRequest{Drain: drain, WaitSeconds: uint32(wait.Seconds())})
	if err != nil {
		return fmt.Errorf("stop agent: %w", err)
	}
	return nil
}

func waitUntilStopped(dirs agent.Dirs, within time.Duration) error {
	deadline := time.Now().Add(within)
	for time.Now().Before(deadline) {
		running, err := agent.Probe(dirs)
		if err != nil {
			return err
		}
		if !running {
			return nil
		}
		time.Sleep(100 * time.Millisecond)
	}
	return errors.New("agent did not stop in time")
}
