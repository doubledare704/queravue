//go:build windows

package service

import "os"

const openSSHAgentPipe = `\\.\pipe\openssh-ssh-agent`

func sshAgentReachable(string) bool {
	_, err := os.Stat(openSSHAgentPipe)
	return err == nil
}
