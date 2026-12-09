//go:build integration

package synctunnel_test

import (
	"context"
	"errors"
	"net"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	mongoengine "github.com/doubledare704/queravue/core/internal/engine/mongo"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	"github.com/doubledare704/queravue/core/internal/netpath"
	"github.com/doubledare704/queravue/core/internal/secrets"
)

const sshPassword = "queravue"

type stack struct {
	pgSrc, pgDst, mongo, bastion int
}

func compose(project string, args ...string) *exec.Cmd {
	file, _ := filepath.Abs("../../../dev/docker-compose.sync-tunnel.yml")
	return exec.Command("docker", append([]string{"compose", "-p", project, "-f", file}, args...)...)
}

// startStack brings up a private compose project on random host ports and
// removes it with its volumes on test end, on SIGINT and on SIGTERM.
func startStack(t *testing.T) stack {
	t.Helper()
	if _, err := exec.LookPath("docker"); err != nil {
		t.Skip("docker is not available")
	}
	project := "qv-synctunnel-" + strconv.Itoa(os.Getpid())
	down := func() { _ = compose(project, "down", "-v", "--remove-orphans", "--timeout", "3").Run() }
	signals := make(chan os.Signal, 1)
	signal.Notify(signals, syscall.SIGINT, syscall.SIGTERM)
	go func() {
		if _, ok := <-signals; ok {
			down()
			os.Exit(1)
		}
	}()
	t.Cleanup(func() {
		signal.Stop(signals)
		close(signals)
		down()
	})
	if out, err := compose(project, "up", "-d", "--wait", "--wait-timeout", "180").CombinedOutput(); err != nil {
		t.Fatalf("compose up: %v\n%s", err, out)
	}
	port := func(service string, inner int) int {
		out, err := compose(project, "port", service, strconv.Itoa(inner)).Output()
		if err != nil {
			t.Fatalf("compose port %s: %v", service, err)
		}
		_, p, err := net.SplitHostPort(strings.TrimSpace(string(out)))
		if err != nil {
			t.Fatal(err)
		}
		n, _ := strconv.Atoi(p)
		return n
	}
	return stack{pgSrc: port("pg-src", 5432), pgDst: port("pg-dst", 5432), mongo: port("mongo", 27017), bastion: port("ssh-bastion", 2222)}
}

func (s stack) tunnel() *connections.SSHTunnel {
	return &connections.SSHTunnel{Host: "127.0.0.1", Port: s.bastion, User: "queravue", Auth: netpath.SSHAuthPassword, KeepAliveSeconds: 5}
}

func (s stack) services(t *testing.T) *connections.Service {
	t.Helper()
	reg, err := engine.NewRegistry(postgres.New(postgres.VariantPostgres), mongoengine.New(mongoengine.VariantMongoDB))
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	return connections.NewService(reg, connections.NewFileStore(dir), secrets.NewMemory(),
		connections.WithKnownHosts("", filepath.Join(dir, "known_hosts")))
}

// addTunneled saves a connection whose route is the bastion and trusts its host key.
func (s stack) addTunneled(t *testing.T, svc *connections.Service, engineID, name string, params map[string]string, password string) string {
	t.Helper()
	ctx := context.Background()
	pw, ssh := password, sshPassword
	secret := connections.Secrets{Password: &pw, SSH: connections.SSHSecrets{Password: &ssh}}
	draft := connections.Connection{Name: name, EngineID: engineID, Params: params, SSH: s.tunnel()}
	for range 3 {
		res, err := svc.Test(ctx, connections.TestRequest{Draft: &draft, Secrets: secret, Password: &pw, Timeout: 30 * time.Second})
		if err != nil {
			t.Fatal(err)
		}
		var unknown *netpath.HostKeyUnknownError
		if res.Err == nil {
			break
		}
		if !errors.As(res.Err, &unknown) {
			t.Fatalf("%s: %v (steps %+v)", name, res.Err, res.Steps)
		}
		if err := svc.TrustHostKey("127.0.0.1", s.bastion, unknown.Fingerprint); err != nil {
			t.Fatal(err)
		}
	}
	conn, err := svc.CreateWith(ctx, draft, secret)
	if err != nil {
		t.Fatal(err)
	}
	return conn.ID
}
