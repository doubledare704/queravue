package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"strings"
	"time"

	"github.com/zalando/go-keyring"
)

const service = "com.queravue.spike.keyring"

func main() {
	op, deadline := os.Args[1], 10*time.Second
	if len(os.Args) > 2 {
		deadline, _ = time.ParseDuration(os.Args[2])
	}
	ctx, cancel := context.WithTimeout(context.Background(), deadline)
	defer cancel()
	start := time.Now()
	var val string
	var err error
	done := make(chan struct{})
	go func() {
		defer close(done)
		switch op {
		case "set":
			err = keyring.Set(service, "spike-item", "spike-secret-value")
		case "get":
			val, err = keyring.Get(service, "spike-item")
		case "del":
			err = keyring.Delete(service, "spike-item")
		case "getfile":
			val, err = securityGet(ctx, os.Args[3])
		}
	}()
	select {
	case <-done:
		fmt.Printf("op=%s elapsed=%s val=%q err=%v notfound=%v\n", op, time.Since(start).Round(time.Millisecond), val, err, errors.Is(err, keyring.ErrNotFound))
	case <-ctx.Done():
		fmt.Printf("op=%s elapsed=%s DEADLINE EXCEEDED (read blocked)\n", op, time.Since(start).Round(time.Millisecond))
		os.Exit(3)
	}
}

// same argv as go-keyring's macOS Get, plus an explicit keychain file
func securityGet(ctx context.Context, keychain string) (string, error) {
	out, err := exec.CommandContext(ctx, "/usr/bin/security", "find-generic-password", "-s", service, "-wa", "spike-item", keychain).CombinedOutput()
	text := strings.TrimSpace(string(out))
	if err != nil {
		return "", fmt.Errorf("%w: %s", err, text)
	}
	return text, nil
}
