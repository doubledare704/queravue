package main

import (
	"bytes"
	"errors"
	"io"
	"sync"

	"google.golang.org/grpc"
	"google.golang.org/protobuf/types/known/wrapperspb"
)

// Stands in for McpService.Session of D1: one gRPC message per JSON-RPC frame.
const sessionMethod = "/spike.Mcp/Session"

var sessionDesc = grpc.StreamDesc{StreamName: "Session", ServerStreams: true, ClientStreams: true}

type msgStream interface {
	SendMsg(any) error
	RecvMsg(any) error
}

// frameConn turns a frame stream into the newline-delimited byte stream mcp.IOTransport reads.
type frameConn struct {
	stream  msgStream
	rbuf    []byte
	wmu     sync.Mutex
	wbuf    []byte
	onClose func() error
	trace   io.Writer
}

func (c *frameConn) Read(p []byte) (int, error) {
	if len(c.rbuf) == 0 {
		m := new(wrapperspb.BytesValue)
		if err := c.stream.RecvMsg(m); err != nil {
			if errors.Is(err, io.EOF) {
				return 0, io.EOF
			}
			return 0, err
		}
		c.rbuf = append(m.Value, '\n')
		if c.trace != nil {
			_, _ = c.trace.Write(c.rbuf)
		}
	}
	n := copy(p, c.rbuf)
	c.rbuf = c.rbuf[n:]
	return n, nil
}

func (c *frameConn) Write(p []byte) (int, error) {
	c.wmu.Lock()
	defer c.wmu.Unlock()
	c.wbuf = append(c.wbuf, p...)
	for {
		i := bytes.IndexByte(c.wbuf, '\n')
		if i < 0 {
			return len(p), nil
		}
		frame := c.wbuf[:i]
		c.wbuf = c.wbuf[i+1:]
		if len(bytes.TrimSpace(frame)) == 0 {
			continue
		}
		if err := c.stream.SendMsg(wrapperspb.Bytes(frame)); err != nil {
			return 0, err
		}
	}
}

func (c *frameConn) Close() error {
	if c.onClose == nil {
		return nil
	}
	return c.onClose()
}
