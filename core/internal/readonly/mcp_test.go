package readonly

import (
	"context"
	"errors"
	"testing"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
)

type plainConn struct{ engine.Conn }

func (plainConn) Execute(context.Context, engine.Statement, engine.RowSink) (engine.Summary, error) {
	return engine.Summary{}, nil
}

type roConn struct{ plainConn }

func (roConn) ExecuteReadOnly(context.Context, engine.Statement, engine.RowSink) (engine.Summary, error) {
	return engine.Summary{}, nil
}

func TestMcpPolicy(t *testing.T) {
	const (
		off, read, rw = connections.McpAccessOff, connections.McpAccessRead, connections.McpAccessReadWrite
	)
	tests := []struct {
		name       string
		access     connections.McpAccess
		production bool
		readOnly   bool
		wantErr    error
		wantWrites bool
	}{
		{"off", off, false, true, ErrMcpOff, false},
		{"off prod", off, true, true, ErrProductionRefused, false},
		{"read ro", read, false, true, nil, false},
		{"read no ro", read, false, false, ErrUnavailable, false},
		{"read prod ro", read, true, true, ErrProductionRefused, false},
		{"read prod no ro", read, true, false, ErrProductionRefused, false},
		{"rw ro", rw, false, true, nil, true},
		{"rw no ro", rw, false, false, nil, true},
		{"rw prod ro", rw, true, true, ErrProductionRefused, false},
		{"rw prod no ro", rw, true, false, ErrProductionRefused, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var c engine.Conn = plainConn{}
			if tt.readOnly {
				c = roConn{}
			}
			d, err := McpPolicy(context.Background(), connections.Connection{EngineID: "postgres", McpAccess: tt.access, Production: tt.production}, c)
			if !errors.Is(err, tt.wantErr) || d.Writes != tt.wantWrites {
				t.Fatalf("err=%v writes=%v, want err=%v writes=%v", err, d.Writes, tt.wantErr, tt.wantWrites)
			}
			if tt.wantErr == nil && d.Execute == nil {
				t.Fatal("no executor")
			}
		})
	}
}
