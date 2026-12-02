package server

import (
	"errors"
	"io"
	"log/slog"
	"net"
	"os"
	"path/filepath"
	"runtime"
	"testing"
	"time"
)

func listenTemp(t *testing.T) net.Listener {
	t.Helper()
	dir, err := os.MkdirTemp("", "qv")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	lis, err := net.Listen("unix", filepath.Join(dir, "s.sock"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = lis.Close() })
	return lis
}

func TestPeerCheckListener(t *testing.T) {
	tests := []struct {
		name    string
		peer    PeerUIDFunc
		accepts bool
	}{
		{"same uid", func(net.Conn) (uint32, error) { return 501, nil }, true},
		{"another uid", func(net.Conn) (uint32, error) { return 502, nil }, false},
		{"credentials unavailable", func(net.Conn) (uint32, error) { return 0, errors.New("no cred") }, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			lis := newPeerCheckListener(listenTemp(t), 501, tt.peer, slog.New(slog.NewTextHandler(io.Discard, nil)))
			accepted := make(chan net.Conn, 1)
			go func() {
				if c, err := lis.Accept(); err == nil {
					accepted <- c
				}
			}()
			client, err := net.Dial("unix", lis.Addr().String())
			if err != nil {
				t.Fatal(err)
			}
			defer func() { _ = client.Close() }()
			if tt.accepts {
				select {
				case c := <-accepted:
					_ = c.Close()
				case <-time.After(2 * time.Second):
					t.Fatal("connection was not accepted")
				}
				return
			}
			_ = client.SetReadDeadline(time.Now().Add(2 * time.Second))
			if _, err := client.Read(make([]byte, 1)); !errors.Is(err, io.EOF) {
				t.Fatalf("read on rejected connection = %v, want EOF", err)
			}
			select {
			case <-accepted:
				t.Fatal("rejected connection was handed to the server")
			default:
			}
		})
	}
}

func TestSystemPeerUIDIsOurUID(t *testing.T) {
	if runtime.GOOS != "linux" && runtime.GOOS != "darwin" {
		t.Skip("no peer credentials")
	}
	lis := listenTemp(t)
	got := make(chan uint32, 1)
	go func() {
		c, err := lis.Accept()
		if err != nil {
			return
		}
		defer func() { _ = c.Close() }()
		uid, _ := systemPeerUID(c)
		got <- uid
	}()
	client, err := net.Dial("unix", lis.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = client.Close() }()
	select {
	case uid := <-got:
		if int(uid) != os.Getuid() {
			t.Errorf("peer uid = %d, want %d", uid, os.Getuid())
		}
	case <-time.After(2 * time.Second):
		t.Fatal("no peer uid")
	}
}
