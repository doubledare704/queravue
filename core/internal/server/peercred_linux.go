//go:build linux

package server

import (
	"fmt"
	"net"

	"golang.org/x/sys/unix"
)

func systemPeerUID(conn net.Conn) (uint32, error) {
	uc, ok := conn.(*net.UnixConn)
	if !ok {
		return 0, fmt.Errorf("server: peer uid: %T is not a unix connection", conn)
	}
	raw, err := uc.SyscallConn()
	if err != nil {
		return 0, fmt.Errorf("server: peer uid: %w", err)
	}
	var cred *unix.Ucred
	var sockErr error
	if err := raw.Control(func(fd uintptr) {
		cred, sockErr = unix.GetsockoptUcred(int(fd), unix.SOL_SOCKET, unix.SO_PEERCRED)
	}); err != nil {
		return 0, fmt.Errorf("server: peer uid: %w", err)
	}
	if sockErr != nil {
		return 0, fmt.Errorf("server: SO_PEERCRED: %w", sockErr)
	}
	return cred.Uid, nil
}
