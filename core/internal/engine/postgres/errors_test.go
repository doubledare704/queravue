package postgres

import (
	"context"
	"crypto/x509"
	"errors"
	"fmt"
	"net"
	"strings"
	"syscall"
	"testing"

	"github.com/jackc/pgx/v5/pgconn"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestClassify(t *testing.T) {
	secret := engine.NewSecret("hunter2")
	tests := []struct {
		name string
		err  error
		want engine.Kind
	}{
		{"bad password", &pgconn.PgError{Code: "28P01", Message: "password authentication failed for user \"u\""}, engine.KindAuth},
		{"no such role", &pgconn.PgError{Code: "28000", Message: "role does not exist"}, engine.KindAuth},
		{"no such db", &pgconn.PgError{Code: "3D000", Message: "database \"x\" does not exist"}, engine.KindNotFound},
		{"wrapped pg error", fmt.Errorf("wrap: %w", &pgconn.PgError{Code: "28P01"}), engine.KindAuth},
		{"refused", &net.OpError{Op: "dial", Net: "tcp", Err: syscall.ECONNREFUSED}, engine.KindNetwork},
		{"dns", &net.DNSError{Err: "no such host", Name: "nope"}, engine.KindNetwork},
		{"deadline", fmt.Errorf("dial: %w", context.DeadlineExceeded), engine.KindTimeout},
		{"cert", x509.UnknownAuthorityError{}, engine.KindTLS},
		{"server no ssl", errors.New("server refused TLS connection"), engine.KindTLS},
		{"other", errors.New("boom"), engine.KindUnknown},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := classify(IDPostgres, "connect", tt.err, secret)
			if k := engine.KindOf(got); k != tt.want {
				t.Errorf("kind = %v, want %v (%v)", k, tt.want, got)
			}
			if !errors.Is(got, tt.err) {
				t.Error("cause not preserved")
			}
		})
	}
}

func TestClassifyRedacts(t *testing.T) {
	err := classify(IDPostgres, "connect", errors.New("failed to connect to `user=u database=d`: bad password hunter2"), engine.NewSecret("hunter2"))
	if strings.Contains(err.Error(), "hunter2") {
		t.Errorf("leaked: %v", err)
	}
	if strings.Contains(err.Error(), "failed to connect to `") {
		t.Errorf("prefix not trimmed: %v", err)
	}
}

func TestClosedConnReturnsConnectionLost(t *testing.T) {
	c := &Conn{id: IDPostgres, notices: &notices{}}
	ctx := context.Background()
	calls := []struct {
		name string
		fn   func() error
	}{
		{"Ping", func() error { return c.Ping(ctx) }},
		{"ServerInfo", func() error { _, err := c.ServerInfo(ctx); return err }},
		{"SampleMetrics", func() error { _, err := c.SampleMetrics(ctx); return err }},
		{"ListActivity", func() error { _, err := c.ListActivity(ctx, false); return err }},
		{"CancelActivity", func() error { return c.CancelActivity(ctx, "1", false) }},
		{"Topology", func() error { _, err := c.Topology(ctx); return err }},
		{"SlowQuerySources", func() error { _, err := c.SlowQuerySources(ctx); return err }},
		{"ListSlowQueries", func() error { _, err := c.ListSlowQueries(ctx, engine.SlowQueryRequest{}); return err }},
		{"Execute", func() error { _, err := c.Execute(ctx, engine.Statement{SQL: "SELECT 1"}, nil); return err }},
		{"ListDatabases", func() error { _, err := c.ListDatabases(ctx); return err }},
		{"ListSchemas", func() error { _, err := c.ListSchemas(ctx, ""); return err }},
		{"ListObjects", func() error { _, err := c.ListObjects(ctx, "", ""); return err }},
		{"DescribeTable", func() error { _, err := c.DescribeTable(ctx, "", "", "t"); return err }},
		{"ListColumns", func() error { _, err := c.ListColumns(ctx, "", ""); return err }},
		{"ListIndexes", func() error { _, err := c.ListIndexes(ctx, "", "", "t"); return err }},
		{"TableStats", func() error { _, err := c.TableStats(ctx, "", "", "t"); return err }},
		{"ListKeyedColumns", func() error { _, err := c.ListKeyedColumns(ctx, "", ""); return err }},
		{"ListRelations", func() error { _, err := c.ListRelations(ctx, "", ""); return err }},
		{"Explain", func() error {
			_, err := c.Explain(ctx, engine.ExplainRequest{SQL: &engine.SQLExplainTarget{Text: "SELECT 1"}})
			return err
		}},
		{"LoadRows", func() error {
			_, err := c.LoadRows(ctx, engine.LoadTarget{Table: "t"}, []string{"a"}, nil)
			return err
		}},
	}
	for _, tc := range calls {
		t.Run(tc.name, func(t *testing.T) {
			err := tc.fn()
			if engine.KindOf(err) != engine.KindConnectionLost {
				t.Fatalf("kind = %v (%v), want connection_lost", engine.KindOf(err), err)
			}
		})
	}
}
