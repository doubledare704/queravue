package mcp

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"sync"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"
)

// FrameFuncs moves whole JSON-RPC messages over a message stream, such as a gRPC bidi stream.
type FrameFuncs struct {
	Recv func() ([]byte, error)
	Send func([]byte) error
}

// frameConn presents frames as the newline-delimited byte stream the SDK's IOTransport expects.
type frameConn struct {
	f    FrameFuncs
	rbuf []byte
	wmu  sync.Mutex
	wbuf []byte
}

func (c *frameConn) Read(p []byte) (int, error) {
	if len(c.rbuf) == 0 {
		frame, err := c.f.Recv()
		if err != nil {
			return 0, err
		}
		c.rbuf = append(bytes.Clone(frame), '\n')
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
		frame := bytes.Clone(c.wbuf[:i])
		c.wbuf = c.wbuf[i+1:]
		if len(bytes.TrimSpace(frame)) == 0 {
			continue
		}
		if err := c.f.Send(frame); err != nil {
			return 0, err
		}
	}
}

func (*frameConn) Close() error { return nil }

// ServeSession runs one MCP session of srv over frames until the peer closes the stream or ctx ends.
func ServeSession(ctx context.Context, srv *mcpsdk.Server, frames FrameFuncs) error {
	conn := &frameConn{f: frames}
	ss, err := srv.Connect(ctx, &mcpsdk.IOTransport{Reader: conn, Writer: conn}, nil)
	if err != nil {
		return fmt.Errorf("mcp: attach session: %w", err)
	}
	err = ss.Wait()
	if err == nil || errors.Is(err, io.EOF) || errors.Is(err, context.Canceled) {
		return nil
	}
	return fmt.Errorf("mcp: session: %w", err)
}
