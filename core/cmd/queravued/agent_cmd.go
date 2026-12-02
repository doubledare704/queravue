package main

import (
	"context"
	"encoding/json"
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
		return errors.New("usage: queravued agent run|status|stop")
	}
	switch args[0] {
	case "run":
		return runAgent(args[1:], getenv, stderr)
	case "status":
		return runAgentStatus(args[1:], getenv, stdout, stderr)
	case "stop":
		return runAgentStop(args[1:], getenv, stderr)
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

func runAgentStatus(args []string, getenv func(string) string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("queravued agent status", flag.ContinueOnError)
	fs.SetOutput(stderr)
	common := registerCoreFlags(fs, getenv)
	asJSON := fs.Bool("json", false, "print machine-readable JSON")
	if err := fs.Parse(args); err != nil {
		return fmt.Errorf("parse flags: %w", err)
	}
	dirs, err := common.dirs(getenv)
	if err != nil {
		return err
	}
	status, err := currentAgentStatus(dirs)
	if err != nil {
		return err
	}
	if *asJSON {
		if err := json.NewEncoder(stdout).Encode(status); err != nil {
			return fmt.Errorf("write status: %w", err)
		}
		return nil
	}
	if !status.Running {
		_, _ = fmt.Fprintln(stdout, "not running")
		return &exitError{code: notRunningExitCode, err: errors.New("agent is not running")}
	}
	d := status.Descriptor
	_, err = fmt.Fprintf(stdout, "running: pid %d, mode %s, version %s, protocol %d, since %s\nsocket: %s\n",
		d.PID, d.Mode, d.Version, d.ProtocolVersion, d.StartedAt.Local().Format(time.RFC3339), d.Socket)
	if err != nil {
		return fmt.Errorf("write status: %w", err)
	}
	return nil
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
	if err := requestStop(dirs, status.Descriptor.Socket, *drain, *wait); err != nil {
		return err
	}
	return waitUntilStopped(dirs, *wait+5*time.Second)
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
