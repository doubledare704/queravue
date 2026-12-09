//go:build integration

package tasks_test

import (
	"context"
	"fmt"
	"net"
	"os"
	"os/exec"
	"os/signal"
	"strings"
	"syscall"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

const rolloverOplogMiB = 990

// startDisposableReplicaSet runs one throwaway single-node replica set and returns its host:port.
// QV_SYNC_ROLLOVER_MONGO_IMAGE overrides the image.
func startDisposableReplicaSet(t *testing.T, ctx context.Context) string {
	t.Helper()
	if _, err := exec.LookPath("docker"); err != nil {
		t.Skip("docker not available")
	}
	image := os.Getenv("QV_SYNC_ROLLOVER_MONGO_IMAGE")
	if image == "" {
		image = "mongo:8.0.34"
	}
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	port := listener.Addr().(*net.TCPAddr).Port
	_ = listener.Close()
	name := fmt.Sprintf("qv-rollover-%d", time.Now().UnixNano())
	remove := func() {
		_ = exec.Command("docker", "rm", "-f", "-v", name).Run()
	}
	t.Cleanup(remove)
	// A killed or interrupted test run must not leave the container behind.
	signals := make(chan os.Signal, 1)
	signal.Notify(signals, os.Interrupt, syscall.SIGTERM)
	t.Cleanup(func() { signal.Stop(signals) })
	go func() {
		if _, ok := <-signals; ok {
			remove()
			os.Exit(130)
		}
	}()
	out, err := exec.CommandContext(ctx, "docker", "run", "-d", "--rm", "--name", name, "--label", "qv-test=mongo-rollover",
		"-p", fmt.Sprintf("127.0.0.1:%d:27017", port), "-v", "/data/db", image,
		"--replSet", "rs0", "--bind_ip_all", "--oplogSize", fmt.Sprint(rolloverOplogMiB)).CombinedOutput()
	if err != nil {
		t.Fatalf("docker run: %v: %s", err, out)
	}
	host := fmt.Sprintf("127.0.0.1:%d", port)
	client, err := mongo.Connect(options.Client().ApplyURI("mongodb://" + host + "/?directConnection=true"))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = client.Disconnect(context.Background()) }()
	admin := client.Database("admin")
	initiate := bson.D{{Key: "replSetInitiate", Value: bson.M{"_id": "rs0", "members": bson.A{bson.M{"_id": 0, "host": "127.0.0.1:27017"}}}}}
	deadline := time.Now().Add(90 * time.Second)
	for {
		err = admin.RunCommand(ctx, initiate).Err()
		var hello struct {
			Primary bool `bson:"isWritablePrimary"`
		}
		if err == nil || strings.Contains(err.Error(), "already initialized") {
			if admin.RunCommand(ctx, bson.D{{Key: "hello", Value: 1}}).Decode(&hello) == nil && hello.Primary {
				return host
			}
		}
		if time.Now().After(deadline) {
			t.Fatalf("replica set did not become primary: %v", err)
		}
		time.Sleep(500 * time.Millisecond)
	}
}
