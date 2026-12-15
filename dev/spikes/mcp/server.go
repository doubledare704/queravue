package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net"
	"os"
	"reflect"
	"sync"
	"time"

	"github.com/modelcontextprotocol/go-sdk/mcp"
	"google.golang.org/grpc"
)

type listConnectionsIn struct{}

type connectionInfo struct {
	ID        string `json:"id"`
	Name      string `json:"name"`
	Engine    string `json:"engine"`
	MCPAccess string `json:"mcp_access"`
}

type listConnectionsOut struct {
	Connections []connectionInfo `json:"connections"`
}

type clientRecord struct {
	Method          string          `json:"method"`
	At              time.Time       `json:"at"`
	Name            string          `json:"name"`
	Title           string          `json:"title,omitempty"`
	Version         string          `json:"version"`
	ProtocolVersion string          `json:"protocol_version"`
	Capabilities    json.RawMessage `json:"capabilities"`
}

func newMCPServer(recordPath string) *mcp.Server {
	s := mcp.NewServer(&mcp.Implementation{Name: "queravue", Version: "spike"}, nil)
	s.AddReceivingMiddleware(recoverPanics, recordClients(recordPath))
	mcp.AddTool(s, &mcp.Tool{Name: "list_connections", Description: "List saved Queravue connections the agent may use."},
		func(context.Context, *mcp.CallToolRequest, listConnectionsIn) (*mcp.CallToolResult, listConnectionsOut, error) {
			return nil, listConnectionsOut{Connections: []connectionInfo{
				{ID: "c1", Name: "local pg", Engine: "postgres", MCPAccess: "READ_ONLY"},
				{ID: "c2", Name: "orders (prod)", Engine: "mysql", MCPAccess: "READ_ONLY"},
			}}, nil
		})
	return s
}

func serveGRPC(ctx context.Context, lis net.Listener, srv *mcp.Server, trace io.Writer) error {
	gs := grpc.NewServer()
	gs.RegisterService(&grpc.ServiceDesc{
		ServiceName: "spike.Mcp",
		HandlerType: (*any)(nil),
		Streams: []grpc.StreamDesc{{
			StreamName:    sessionDesc.StreamName,
			ServerStreams: true,
			ClientStreams: true,
			Handler: func(_ any, stream grpc.ServerStream) error {
				conn := &frameConn{stream: stream, trace: trace}
				ss, err := srv.Connect(stream.Context(), &mcp.IOTransport{Reader: conn, Writer: conn}, nil)
				if err != nil {
					return err
				}
				return ss.Wait()
			},
		}},
	}, struct{}{})
	go func() {
		<-ctx.Done()
		gs.Stop()
	}()
	return gs.Serve(lis)
}

// Clients on protocol 2026-07-28 (SEP-2575) send no initialize; they carry clientInfo in every request's _meta.
// `claude mcp list` health checks also disconnect before a legacy initialized would arrive.
func recordClients(recordPath string) mcp.Middleware {
	var mu sync.Mutex
	return func(next mcp.MethodHandler) mcp.MethodHandler {
		return func(ctx context.Context, method string, req mcp.Request) (mcp.Result, error) {
			if rec, ok := clientOf(method, req.GetParams()); ok {
				slog.Info("mcp client", "method", method, "name", rec.Name, "version", rec.Version, "protocol", rec.ProtocolVersion)
				mu.Lock()
				appendRecord(recordPath, rec)
				mu.Unlock()
			}
			return next(ctx, method, req)
		}
	}
}

func clientOf(method string, params mcp.Params) (clientRecord, bool) {
	rec := clientRecord{Method: method, At: time.Now().UTC()}
	var info mcp.Implementation
	if p, ok := params.(*mcp.InitializeParams); ok && p.ClientInfo != nil {
		info, rec.ProtocolVersion = *p.ClientInfo, p.ProtocolVersion
		rec.Capabilities, _ = json.Marshal(p.Capabilities)
	} else if params != nil && !reflect.ValueOf(params).IsNil() {
		meta := params.GetMeta()
		raw, ok := meta[mcp.MetaKeyClientInfo]
		if !ok {
			return rec, false
		}
		b, _ := json.Marshal(raw)
		if json.Unmarshal(b, &info) != nil {
			return rec, false
		}
		rec.ProtocolVersion, _ = meta[mcp.MetaKeyProtocolVersion].(string)
		rec.Capabilities, _ = json.Marshal(meta["io.modelcontextprotocol/clientCapabilities"])
	} else {
		return rec, false
	}
	rec.Name, rec.Title, rec.Version = info.Name, info.Title, info.Version
	return rec, true
}

func appendRecord(path string, rec clientRecord) {
	if path == "" {
		return
	}
	line, _ := json.Marshal(rec)
	f, err := os.OpenFile(path, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o600)
	if err != nil {
		slog.Error("record client", "err", err)
		return
	}
	defer f.Close()
	_, _ = f.Write(append(line, '\n'))
}

// The SDK recovers no panic in handlers or middleware; one would take down core.
func recoverPanics(next mcp.MethodHandler) mcp.MethodHandler {
	return func(ctx context.Context, method string, req mcp.Request) (res mcp.Result, err error) {
		defer func() {
			if r := recover(); r != nil {
				slog.Error("mcp handler panic", "method", method, "panic", r)
				res, err = nil, fmt.Errorf("internal error in %s", method)
			}
		}()
		return next(ctx, method, req)
	}
}
