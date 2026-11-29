//go:build integration

package postgres

import (
	"context"
	"errors"
	"strconv"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

func TestIntegrationMonitorRestrictedPostgresActivity(t *testing.T) {
	ctx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
	defer cancel()
	params, secret := pgParams()
	target, err := connectPG(ctx, params, secret)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = target.Close() }()
	source, err := New(VariantPostgres).Connect(ctx, engine.Config{
		EngineID: IDPostgres, Params: params, ApplicationName: monitorutil.ApplicationName,
	}, secret)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = source.Close() }()
	c := source.(*Conn)
	if _, err := c.conn.Exec(ctx, "SET ROLE pg_read_all_settings"); err != nil {
		t.Fatal(err)
	}
	sample, err := c.SampleMetrics(ctx)
	var grant *monitorutil.GrantError
	if !errors.As(err, &grant) || grant.Hint != "pg_read_all_stats" {
		t.Fatalf("restricted sample permission = %v", err)
	}
	if _, exists := sample.Values[engine.MetricConnectionsActive]; exists || sample.Values[engine.MetricConnectionsMax] <= 0 {
		t.Fatalf("restricted sample values = %v", sample.Values)
	}

	pid := strconv.FormatUint(uint64(target.(*Conn).conn.PgConn().PID()), 10)
	for _, terminate := range []bool{false, true} {
		err = c.CancelActivity(ctx, pid, terminate)
		if !errors.As(err, &grant) || grant.Hint != "pg_signal_backend" {
			t.Fatalf("unauthorized cancel (terminate=%t) = %v", terminate, err)
		}
	}
	if err := target.Ping(ctx); err != nil {
		t.Fatalf("target should still be connected: %v", err)
	}
}
