package server

import (
	"fmt"
	"log/slog"
	"net"
)

// PeerUIDFunc returns the uid of the process on the other end of conn.
type PeerUIDFunc func(conn net.Conn) (uint32, error)

// peerCheckListener closes connections whose peer uid is not wantUID.
type peerCheckListener struct {
	net.Listener
	wantUID uint32
	peerUID PeerUIDFunc
	log     *slog.Logger
}

func newPeerCheckListener(lis net.Listener, wantUID uint32, peerUID PeerUIDFunc, log *slog.Logger) net.Listener {
	return &peerCheckListener{Listener: lis, wantUID: wantUID, peerUID: peerUID, log: log}
}

func (l *peerCheckListener) Accept() (net.Conn, error) {
	for {
		conn, err := l.Listener.Accept()
		if err != nil {
			return nil, fmt.Errorf("server: accept: %w", err)
		}
		uid, err := l.peerUID(conn)
		if err != nil {
			l.log.Warn("rejecting connection: peer credentials unavailable", "err", err)
			_ = conn.Close()
			continue
		}
		if uid != l.wantUID {
			l.log.Warn("rejecting connection from another user", "peer_uid", uid)
			_ = conn.Close()
			continue
		}
		return conn, nil
	}
}
