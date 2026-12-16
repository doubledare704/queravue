package mcp

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"runtime/debug"
	"sync"
	"time"
)

const (
	maxFrameBytes    = 32 << 20
	reattachWait     = 15 * time.Second
	closeWait        = 2 * time.Second
	reattachID       = `"queravue-reattach"`
	codeInternal     = -32603
	methodInitialize = "initialize"
	methodInitDone   = "notifications/initialized"
)

// Link is one open Session stream to the core.
type Link struct {
	Frames FrameFuncs
	// CloseSend ends the client half so the core finishes the session.
	CloseSend func()
	// Close releases the stream and its connection; it must unblock Frames.Recv.
	Close func()
}

// Bridge pipes newline-delimited JSON-RPC from In to the core and replies to Out.
// When the link breaks, requests in flight fail and the next frame redials.
type Bridge struct {
	Dial func(ctx context.Context) (*Link, error)
	In   io.Reader
	Out  io.Writer
	Log  *slog.Logger

	outMu   sync.Mutex
	mu      sync.Mutex
	cur     *liveLink
	pending map[string]struct{}
	initReq []byte
	initAck []byte
	wg      sync.WaitGroup
}

type liveLink struct {
	*Link
	ready chan struct{}
	done  chan struct{}
}

type frameHead struct {
	ID     json.RawMessage `json:"id"`
	Method string          `json:"method"`
}

// Run serves until In reaches EOF or ctx ends. The goroutine reading In ends when In closes.
func (b *Bridge) Run(ctx context.Context) error {
	if b.Log == nil {
		b.Log = slog.Default()
	}
	b.pending = map[string]struct{}{}
	lines := make(chan []byte)
	go b.readLines(lines)
	defer b.closeLink()
	for {
		select {
		case <-ctx.Done():
			return nil
		case line, ok := <-lines:
			if !ok {
				return nil
			}
			b.forward(ctx, line)
		}
	}
}

func (b *Bridge) readLines(out chan<- []byte) {
	defer close(out)
	defer b.recoverLog("bridge stdin reader")
	sc := bufio.NewScanner(b.In)
	sc.Buffer(make([]byte, 64<<10), maxFrameBytes)
	for sc.Scan() {
		line := bytes.TrimSpace(sc.Bytes())
		if len(line) > 0 {
			out <- bytes.Clone(line)
		}
	}
	if err := sc.Err(); err != nil {
		b.Log.Error("mcp bridge: read stdin", "err", err)
	}
}

func (b *Bridge) forward(ctx context.Context, line []byte) {
	var head frameHead
	_ = json.Unmarshal(line, &head)
	isRequest := head.Method != "" && len(head.ID) > 0
	switch head.Method {
	case methodInitialize:
		b.initReq = line
		b.initAck = nil
	case methodInitDone:
		b.initAck = line
	}
	l, err := b.link(ctx)
	if err == nil {
		if isRequest {
			b.mu.Lock()
			b.pending[string(head.ID)] = struct{}{}
			b.mu.Unlock()
		}
		if err = l.Frames.Send(line); err != nil {
			b.mu.Lock()
			delete(b.pending, string(head.ID))
			b.mu.Unlock()
			b.drop(l, "send failed")
		}
	}
	if err != nil {
		b.Log.Error("mcp bridge: forward", "err", err)
		if isRequest {
			b.writeError(head.ID, "queravue: "+err.Error())
		}
	}
}

func (b *Bridge) link(ctx context.Context) (*liveLink, error) {
	b.mu.Lock()
	cur := b.cur
	b.mu.Unlock()
	if cur != nil {
		return cur, nil
	}
	raw, err := b.Dial(ctx)
	if err != nil {
		return nil, err
	}
	l := &liveLink{Link: raw, ready: make(chan struct{}), done: make(chan struct{})}
	b.mu.Lock()
	b.cur = l
	b.mu.Unlock()
	b.wg.Add(1)
	go b.receive(l)
	if err := b.replayHandshake(ctx, l); err != nil {
		b.drop(l, "handshake failed")
		return nil, err
	}
	return l, nil
}

// The new session has not seen the client's initialize, which the SDK requires of legacy clients.
func (b *Bridge) replayHandshake(ctx context.Context, l *liveLink) error {
	if b.initReq == nil {
		close(l.ready)
		return nil
	}
	var m map[string]json.RawMessage
	if err := json.Unmarshal(b.initReq, &m); err != nil {
		return fmt.Errorf("decode initialize: %w", err)
	}
	m["id"] = json.RawMessage(reattachID)
	frame, _ := json.Marshal(m)
	if err := l.Frames.Send(frame); err != nil {
		return err
	}
	timer := time.NewTimer(reattachWait)
	defer timer.Stop()
	select {
	case <-l.ready:
	case <-l.done:
		return errors.New("agent connection lost during reattach")
	case <-timer.C:
		return errors.New("agent did not answer the reattach handshake")
	case <-ctx.Done():
		return fmt.Errorf("reattach: %w", ctx.Err())
	}
	if b.initAck != nil {
		return l.Frames.Send(b.initAck)
	}
	return nil
}

func (b *Bridge) receive(l *liveLink) {
	defer b.wg.Done()
	defer b.recoverLog("bridge receiver")
	defer close(l.done)
	for {
		frame, err := l.Frames.Recv()
		if err != nil {
			b.drop(l, "stream ended: "+err.Error())
			return
		}
		var head frameHead
		_ = json.Unmarshal(frame, &head)
		if head.Method == "" && len(head.ID) > 0 {
			if string(head.ID) == reattachID {
				close(l.ready)
				continue
			}
			b.mu.Lock()
			delete(b.pending, string(head.ID))
			b.mu.Unlock()
		}
		b.write(frame)
	}
}

// drop retires l and fails every request in flight; it is a no-op when l is no longer current.
func (b *Bridge) drop(l *liveLink, reason string) {
	b.mu.Lock()
	if b.cur != l {
		b.mu.Unlock()
		return
	}
	b.cur = nil
	ids := make([]string, 0, len(b.pending))
	for id := range b.pending {
		ids = append(ids, id)
	}
	clear(b.pending)
	b.mu.Unlock()
	b.Log.Warn("mcp bridge: link dropped", "reason", reason, "in_flight", len(ids))
	l.Close()
	for _, id := range ids {
		b.writeError(json.RawMessage(id), "queravue: connection to the agent was lost; retry the call")
	}
}

func (b *Bridge) closeLink() {
	b.mu.Lock()
	l := b.cur
	b.mu.Unlock()
	if l == nil {
		return
	}
	l.CloseSend()
	select {
	case <-l.done:
	case <-time.After(closeWait):
	}
	b.drop(l, "bridge closing")
	b.wg.Wait()
}

func (b *Bridge) writeError(id json.RawMessage, msg string) {
	frame, _ := json.Marshal(map[string]any{
		"jsonrpc": "2.0", "id": id, "error": map[string]any{"code": codeInternal, "message": msg},
	})
	b.write(frame)
}

func (b *Bridge) write(frame []byte) {
	b.outMu.Lock()
	defer b.outMu.Unlock()
	if _, err := b.Out.Write(append(bytes.Clone(frame), '\n')); err != nil {
		b.Log.Error("mcp bridge: write stdout", "err", err)
	}
}

func (b *Bridge) recoverLog(where string) {
	if r := recover(); r != nil {
		b.Log.Error(where+" panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
	}
}
