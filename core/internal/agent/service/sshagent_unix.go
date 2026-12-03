//go:build !windows

package service

import (
	"net"
	"time"
)

func sshAgentReachable(sock string) bool {
	if sock == "" {
		return false
	}
	conn, err := net.DialTimeout("unix", sock, time.Second)
	if err != nil {
		return false
	}
	_ = conn.Close()
	return true
}
