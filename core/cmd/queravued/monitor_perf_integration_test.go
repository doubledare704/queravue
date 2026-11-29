//go:build integration

package main

import (
	"context"
	"errors"
	"os"
	"testing"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/engine/enginetest"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestIntegrationMonitorTenMinuteRSS(t *testing.T) {
	if os.Getenv("MONITOR_MEMORY_PERF") != "1" {
		t.Skip("set MONITOR_MEMORY_PERF=1 to measure a ten-minute watch")
	}
	cc, ctx, stop := startCoreRPC(t.Context(), t, t.TempDir(), "memory")
	defer stop()

	id := monitorPostgresTarget().open(ctx, t, cc)

	rss := enginetest.StartRSSSampler(t)
	defer func() {
		baseline, peak := rss.Stop()
		t.Logf("core RSS baseline %.2f MiB, peak %.2f MiB (+%.2f MiB)", baseline, peak, peak-baseline)
		if peak-baseline > 20 {
			t.Errorf("core RSS growth %.2f MiB exceeds the 20 MiB budget", peak-baseline)
		}
	}()
	watchCtx, cancel := context.WithTimeout(ctx, 10*time.Minute)
	defer cancel()
	watch, err := queravuev1.NewMonitorServiceClient(cc).WatchMetrics(watchCtx, &queravuev1.WatchMetricsRequest{SessionId: id})
	if err != nil {
		t.Fatal(err)
	}
	first, err := watch.Recv()
	if err != nil || first.GetBackfill() == nil {
		t.Fatalf("first event: %v, %v", first, err)
	}
	count := 0
	for {
		event, err := watch.Recv()
		if status.Code(err) == codes.DeadlineExceeded && errors.Is(watchCtx.Err(), context.DeadlineExceeded) {
			break
		}
		if err != nil || event.GetSample() == nil {
			t.Fatalf("watch event: %v, %v", event, err)
		}
		count++
	}
	t.Logf("received %d samples", count)
	if count < 285 {
		t.Errorf("received %d samples in ten minutes, expected at least 285", count)
	}
}
