//go:build !linux && !darwin

package server

import (
	"errors"
	"net"
)

func systemPeerUID(net.Conn) (uint32, error) {
	return 0, errors.New("server: peer credentials unsupported on this platform")
}
