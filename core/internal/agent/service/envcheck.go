package service

import (
	"errors"

	"github.com/doubledare704/queravue/core/internal/secrets"
)

// Environment is what an unattended core can reach (ADR 0029 §5, §6).
type Environment struct {
	SSHAuthSock          bool   `json:"ssh_auth_sock"`
	SSHAgentReachable    bool   `json:"ssh_agent_reachable"`
	SecretStoreReachable bool   `json:"secret_store_reachable"`
	SecretStoreDetail    string `json:"secret_store_detail,omitempty"`
}

// CheckEnvironment probes the SSH agent and the secret store.
func CheckEnvironment(getenv func(string) string, store secrets.Store) Environment {
	env := Environment{SSHAuthSock: getenv("SSH_AUTH_SOCK") != ""}
	env.SSHAgentReachable = sshAgentReachable(getenv("SSH_AUTH_SOCK"))
	_, err := store.Get("agent-status-probe")
	switch {
	case err == nil, errors.Is(err, secrets.ErrNotFound):
		env.SecretStoreReachable = true
	case errors.Is(err, secrets.ErrLocked):
		env.SecretStoreDetail = "SECRETS_LOCKED"
	default:
		env.SecretStoreDetail = "unavailable"
	}
	return env
}
