package netpath

import (
	"fmt"
	"log/slog"
	"net"
	"os"
	"sync"
	"time"
)

// An ssh channel has no deadlines, but drivers set them for timeouts and to
// interrupt a blocked read. deadlineConn adds them: reads are pumped through a
// goroutine so a read can time out without losing data, and a write deadline
// that already passed fails the write.

const pumpChunk = 32 << 10

var pumpBufPool = sync.Pool{
	New: func() any {
		b := make([]byte, pumpChunk)
		return &b
	},
}

func getPumpBuf() *[]byte { return pumpBufPool.Get().(*[]byte) }

func putPumpBuf(bp *[]byte) {
	if bp != nil {
		pumpBufPool.Put(bp)
	}
}

type chunk struct {
	buf  *[]byte
	data []byte
	err  error
}

type deadlineConn struct {
	net.Conn

	pumpOnce sync.Once
	chunks   chan chunk
	closed   chan struct{}
	closeMu  sync.Once

	readMu  sync.Mutex
	leftBuf *[]byte
	left    []byte
	err     error

	readDL  deadline
	writeDL deadline
}

func newDeadlineConn(c net.Conn) *deadlineConn {
	return &deadlineConn{
		Conn: c, chunks: make(chan chunk), closed: make(chan struct{}),
		readDL: newDeadline(), writeDL: newDeadline(),
	}
}

func (c *deadlineConn) pump() {
	defer func() {
		if r := recover(); r != nil {
			slog.Error("netpath: deadline conn pump panicked", "panic", fmt.Sprint(r))
			select {
			case c.chunks <- chunk{err: fmt.Errorf("netpath: read panicked: %v", r)}:
			case <-c.closed:
			}
		}
	}()
	for {
		bp := getPumpBuf()
		n, err := c.Conn.Read(*bp)
		var ch chunk
		if n > 0 {
			ch = chunk{buf: bp, data: (*bp)[:n], err: err}
		} else {
			putPumpBuf(bp)
			ch = chunk{err: err}
		}
		select {
		case c.chunks <- ch:
		case <-c.closed:
			putPumpBuf(ch.buf)
			return
		}
		if err != nil {
			return
		}
	}
}

func (c *deadlineConn) Read(p []byte) (int, error) {
	c.pumpOnce.Do(func() { go c.pump() })
	c.readMu.Lock()
	defer c.readMu.Unlock()
	for {
		if len(c.left) > 0 {
			n := copy(p, c.left)
			c.left = c.left[n:]
			if len(c.left) == 0 {
				c.releaseLeftLocked()
			}
			return n, nil
		}
		if c.err != nil {
			return 0, c.err
		}
		select {
		case ch := <-c.chunks:
			c.leftBuf, c.left, c.err = ch.buf, ch.data, ch.err
		case <-c.readDL.wait():
			return 0, os.ErrDeadlineExceeded
		case <-c.closed:
			return 0, net.ErrClosed
		}
	}
}

func (c *deadlineConn) releaseLeftLocked() {
	putPumpBuf(c.leftBuf)
	c.leftBuf = nil
	c.left = nil
}

func (c *deadlineConn) Write(p []byte) (int, error) {
	select {
	case <-c.writeDL.wait():
		return 0, os.ErrDeadlineExceeded
	default:
	}
	n, err := c.Conn.Write(p)
	if err != nil {
		return n, fmt.Errorf("netpath: write: %w", err)
	}
	return n, nil
}

func (c *deadlineConn) Close() error {
	c.closeMu.Do(func() { close(c.closed) })
	c.readDL.stop()
	c.writeDL.stop()
	err := c.Conn.Close()
	c.readMu.Lock()
	c.releaseLeftLocked()
	c.readMu.Unlock()
	if err != nil {
		return fmt.Errorf("netpath: close: %w", err)
	}
	return nil
}

func (c *deadlineConn) SetDeadline(t time.Time) error {
	c.readDL.set(t)
	c.writeDL.set(t)
	return nil
}

func (c *deadlineConn) SetReadDeadline(t time.Time) error  { c.readDL.set(t); return nil }
func (c *deadlineConn) SetWriteDeadline(t time.Time) error { c.writeDL.set(t); return nil }

// deadline is a resettable timer that closes a channel when it fires, the way
// net.Pipe does it.
type deadline struct {
	mu     sync.Mutex
	timer  *time.Timer
	cancel chan struct{}
}

func newDeadline() deadline { return deadline{cancel: make(chan struct{})} }

func (d *deadline) set(t time.Time) {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.timer != nil && !d.timer.Stop() {
		<-d.cancel
	}
	d.timer = nil
	closed := isClosed(d.cancel)
	if t.IsZero() {
		if closed {
			d.cancel = make(chan struct{})
		}
		return
	}
	if dur := time.Until(t); dur > 0 {
		if closed {
			d.cancel = make(chan struct{})
		}
		cancel := d.cancel
		d.timer = time.AfterFunc(dur, func() { close(cancel) })
		return
	}
	if !closed {
		close(d.cancel)
	}
}

func (d *deadline) stop() {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.timer != nil && d.timer.Stop() {
		d.timer = nil
	}
}

func (d *deadline) wait() chan struct{} {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.cancel
}

func isClosed(c chan struct{}) bool {
	select {
	case <-c:
		return true
	default:
		return false
	}
}
