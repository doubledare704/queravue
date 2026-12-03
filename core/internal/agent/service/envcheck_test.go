package service

import (
	"errors"
	"runtime"
	"testing"

	"github.com/doubledare704/queravue/core/internal/secrets"
)

type erroringStore struct{ err error }

func (erroringStore) Set(string, string) error { return nil }
func (erroringStore) Delete(string) error      { return nil }

func (s erroringStore) Get(string) (string, error) { return "", s.err }

func TestCheckEnvironment(t *testing.T) {
	tests := []struct {
		name      string
		store     secrets.Store
		sock      string
		reachable bool
		detail    string
	}{
		{"memory store", secrets.NewMemory(), "", true, ""},
		{"locked store", erroringStore{err: secrets.ErrLocked}, "", false, "SECRETS_LOCKED"},
		{"broken store", erroringStore{err: errors.New("boom")}, "", false, "unavailable"},
		{"missing sock path", secrets.NewMemory(), "/nonexistent/agent.sock", true, ""},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			env := CheckEnvironment(func(string) string { return tt.sock }, tt.store)
			if env.SecretStoreReachable != tt.reachable || env.SecretStoreDetail != tt.detail {
				t.Fatalf("env = %+v", env)
			}
			if env.SSHAuthSock != (tt.sock != "") || (env.SSHAgentReachable && runtime.GOOS != "windows") {
				t.Fatalf("ssh fields = %+v", env)
			}
		})
	}
}
