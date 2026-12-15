package mcp

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
)

// Backend is what the tools need from the rest of core.
type Backend interface {
	List(ctx context.Context) ([]connections.Connection, error)
	Descriptor(engineID string) (engine.Descriptor, bool)
	Open(ctx context.Context, connectionID string) (engine.Conn, func(), error)
}

// ServiceBackend serves tools from the saved connections; each call opens its
// own connection and closes it when done.
type ServiceBackend struct{ Connections *connections.Service }

// List implements Backend.
func (b ServiceBackend) List(ctx context.Context) ([]connections.Connection, error) {
	return b.Connections.List(ctx)
}

// Descriptor implements Backend.
func (b ServiceBackend) Descriptor(engineID string) (engine.Descriptor, bool) {
	for _, d := range b.Connections.Engines() {
		if d.ID == engineID {
			return d, true
		}
	}
	return engine.Descriptor{}, false
}

// Open implements Backend.
func (b ServiceBackend) Open(ctx context.Context, id string) (engine.Conn, func(), error) {
	conn, _, release, err := b.Connections.OpenReleasing(ctx, id)
	if err != nil {
		return nil, nil, err
	}
	return conn, func() {
		_ = conn.Close()
		if release != nil {
			release()
		}
	}, nil
}
