//go:build integration

package main

import (
	"context"
	"errors"
	"io"
	"net"
	"slices"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type monitorTarget struct {
	engineID string
	params   map[string]string
	password string
}

func monitorSQLTarget(id, envPrefix, port, db, user, password string) monitorTarget {
	return monitorTarget{id, map[string]string{
		"host": getenvOr(envPrefix+"_HOST", "127.0.0.1"), "port": getenvOr(envPrefix+"_PORT", port),
		"user": getenvOr(envPrefix+"_USER", user), "database": getenvOr(envPrefix+"_DB", db),
	}, getenvOr(envPrefix+"_PASSWORD", password)}
}

func monitorPostgresTarget() monitorTarget {
	target := monitorSQLTarget("postgres", "PG", "5432", "queravue", "queravue", "queravue")
	target.params["sslmode"] = "disable"
	return target
}

func (target monitorTarget) open(ctx context.Context, t *testing.T, cc *grpc.ClientConn) string {
	t.Helper()
	profile, err := queravuev1.NewConnectionServiceClient(cc).CreateConnection(ctx, &queravuev1.CreateConnectionRequest{
		Connection: &queravuev1.Connection{Name: "Monitoring " + target.engineID, EngineId: target.engineID, Params: target.params},
		Password:   &target.password,
	})
	if err != nil {
		t.Fatal(err)
	}
	sess, err := queravuev1.NewSessionServiceClient(cc).Open(ctx, &queravuev1.OpenRequest{ConnectionId: profile.GetConnection().GetId()})
	if err != nil || sess.GetSessionId() == "" || !slices.Contains(sess.GetCapabilities(), string(engine.CapMonitor)) {
		t.Fatalf("open session for %s: %v, %v", target.engineID, sess, err)
	}
	return sess.GetSessionId()
}

func TestIntegrationMonitorMetricsAndActivity(t *testing.T) {
	mysql := monitorSQLTarget("mysql", "MYSQL", "3306", "queravue", "queravue", "queravue")
	mysql.params["tls"] = "disable"
	maria := monitorSQLTarget("mariadb", "MARIADB", "3307", "queravue", "queravue", "queravue")
	maria.params["tls"] = "disable"
	tidb := monitorSQLTarget("tidb", "TIDB", "4000", "test", "root", "")
	tidb.params["tls"] = "disable"
	mssql := monitorSQLTarget("mssql", "MSSQL", "1433", "master", "sa", "")
	mssql.params["trust_server_certificate"] = "true"
	mssql.password = getenvOr("MSSQL_SA_PASSWORD", "Queravue_dev1")
	mongo := monitorTarget{"mongodb", map[string]string{
		"hosts":             net.JoinHostPort(getenvOr("MONGO_HOST", "127.0.0.1"), getenvOr("MONGO_PORT", "27017")),
		"direct_connection": "true",
	}, ""}
	redisHost := getenvOr("REDIS_HOST", "127.0.0.1")
	redis := monitorTarget{"redis", map[string]string{"hosts": net.JoinHostPort(redisHost, getenvOr("REDIS_PORT", "6379"))},
		getenvOr("REDIS_PASSWORD", "queravue")}
	valkey := monitorTarget{"valkey", map[string]string{"hosts": net.JoinHostPort(redisHost, getenvOr("VALKEY_PORT", "6380"))}, redis.password}

	for _, tc := range []struct {
		target         monitorTarget
		gauge, counter string
	}{
		{monitorPostgresTarget(), engine.MetricConnectionsOpen, engine.MetricCommitsPerSec},
		{mysql, engine.MetricConnectionsOpen, engine.MetricQueriesPerSec},
		{maria, engine.MetricConnectionsOpen, engine.MetricQueriesPerSec},
		{tidb, engine.MetricConnectionsOpen, ""},
		{mssql, engine.MetricMemoryUsedBytes, "mssql.batches_per_sec"},
		{mongo, engine.MetricConnectionsOpen, engine.MetricOpsPerSec},
		{redis, engine.MetricConnectionsOpen, engine.MetricOpsPerSec},
		{valkey, engine.MetricConnectionsOpen, engine.MetricOpsPerSec},
	} {
		t.Run(tc.target.engineID, func(t *testing.T) {
			ctx, cancel := context.WithTimeout(t.Context(), 12*time.Second)
			defer cancel()
			cc, ctx, stop := startCoreRPC(ctx, t, t.TempDir(), "memory")
			defer stop()
			id := tc.target.open(ctx, t, cc)
			client := queravuev1.NewMonitorServiceClient(cc)

			catalog, err := client.ListMetrics(ctx, &queravuev1.ListMetricsRequest{SessionId: id})
			if err != nil || catalog.GetError() != nil || len(catalog.GetMetrics()) < 3 {
				t.Fatalf("catalog = %v, %v", catalog, err)
			}
			watch := startMonitorWatch(ctx, t, client, id)
			first := sampleMonitor(t, watch, tc.target.engineID)
			if value := metricByKey(first, tc.gauge); value == nil || *value <= 0 {
				t.Fatalf("first sample has no %s value: %v", tc.gauge, first)
			}

			list, err := client.ListActivity(ctx, &queravuev1.ListActivityRequest{SessionId: id, IncludeIdle: true})
			limitedProcessList := (tc.target.engineID == "mysql" || tc.target.engineID == "mariadb") &&
				list.GetError().GetKind() == queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_PERMISSION &&
				list.GetError().GetHint() == "PROCESS"
			if err != nil || list.GetError() != nil && !limitedProcessList || len(list.GetActivities()) == 0 {
				t.Fatalf("activity = %v, %v", list, err)
			}
			for _, activity := range list.GetActivities() {
				if activity.GetClient() == monitorutil.ApplicationName || activity.GetId() == "" {
					t.Fatalf("unexpected activity: %v", activity)
				}
			}

			if tc.counter != "" {
				if value := metricByKey(first, tc.counter); value != nil {
					t.Fatalf("first %s rate = %v, expected unset", tc.counter, *value)
				}
				if next := sampleMonitor(t, watch, tc.target.engineID); metricByKey(next, tc.counter) == nil {
					t.Fatalf("second sample has no %s rate: %v", tc.counter, next)
				}
			}
		})
	}
}

func startMonitorWatch(ctx context.Context, t *testing.T, client queravuev1.MonitorServiceClient, id string) queravuev1.MonitorService_WatchMetricsClient {
	t.Helper()
	watch, err := client.WatchMetrics(ctx, &queravuev1.WatchMetricsRequest{SessionId: id, IntervalMs: 1000})
	if err != nil {
		t.Fatal(err)
	}
	first, err := watch.Recv()
	if err != nil || first.GetBackfill().GetIntervalMs() != 1000 || len(first.GetBackfill().GetMetrics()) == 0 {
		t.Fatalf("backfill = %v, %v", first, err)
	}
	return watch
}

func sampleMonitor(t *testing.T, watch queravuev1.MonitorService_WatchMetricsClient, engineID string) *queravuev1.MetricSample {
	t.Helper()
	for {
		event, err := watch.Recv()
		if err != nil {
			t.Fatal(err)
		}
		if event.GetSample() != nil {
			return event.GetSample()
		}
		failure := event.GetError()
		if (engineID != "mysql" && engineID != "mariadb") ||
			failure.GetKind() != queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_PERMISSION ||
			!strings.Contains(failure.GetHint(), "REPLI") {
			t.Fatalf("unexpected watch event: %v", event)
		}
	}
}

func metricByKey(sample *queravuev1.MetricSample, key string) *float64 {
	for _, metric := range sample.GetValues() {
		if metric.GetKey() == key {
			return metric.Value
		}
	}
	return nil
}

func TestIntegrationMonitorContinuesDuringPGSleep(t *testing.T) {
	ctx, cancel := context.WithTimeout(t.Context(), 8*time.Second)
	defer cancel()
	cc, ctx, stop := startCoreRPC(ctx, t, t.TempDir(), "memory")
	defer stop()
	id := monitorPostgresTarget().open(ctx, t, cc)
	monitorClient := queravuev1.NewMonitorServiceClient(cc)
	query := queravuev1.NewQueryServiceClient(cc)
	watch := startMonitorWatch(ctx, t, monitorClient, id)
	sampleMonitor(t, watch, "postgres")

	const sql = "SELECT pg_sleep(30)"
	run, err := query.Execute(ctx, &queravuev1.ExecuteRequest{SessionId: id, Text: sql, Mode: queravuev1.ExecuteMode_EXECUTE_MODE_ALL})
	if err != nil {
		t.Fatal(err)
	}
	for range 2 {
		event, err := run.Recv()
		if err != nil || event.GetError() != nil {
			t.Fatalf("start pg_sleep: %v, %v", event, err)
		}
	}
	activityID := findSleepingActivity(ctx, t, monitorClient, id, sql)
	sampleMonitor(t, watch, "postgres")
	sampleMonitor(t, watch, "postgres")
	stillSleeping := findSleepingActivity(ctx, t, monitorClient, id, sql)
	if stillSleeping != activityID {
		t.Fatal("activity changed while the watch was sampling")
	}
	result, err := monitorClient.CancelActivity(ctx, &queravuev1.CancelActivityRequest{
		SessionId: id, ActivityId: activityID, Confirmed: true,
	})
	if err != nil || result.GetError() != nil {
		t.Fatalf("cancel pg_sleep: %v, %v", result, err)
	}

	var canceled bool
	for {
		event, err := run.Recv()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			t.Fatal(err)
		}
		canceled = canceled || event.GetError() != nil
	}
	if !canceled {
		t.Fatal("pg_sleep completed without a cancellation error")
	}
	sessions := queravuev1.NewSessionServiceClient(cc)
	if _, err := sessions.Close(ctx, &queravuev1.CloseRequest{SessionId: id}); err != nil {
		t.Fatal(err)
	}
	for {
		_, err := watch.Recv()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			t.Fatalf("watch did not close with the session: %v", err)
		}
	}
}

func findSleepingActivity(ctx context.Context, t *testing.T, client queravuev1.MonitorServiceClient, id, query string) string {
	t.Helper()
	tick := time.NewTicker(20 * time.Millisecond)
	defer tick.Stop()
	for {
		list, err := client.ListActivity(ctx, &queravuev1.ListActivityRequest{SessionId: id})
		if err != nil || list.GetError() != nil {
			t.Fatalf("list activity: %v, %v", list, err)
		}
		for _, a := range list.GetActivities() {
			if a.GetState() == "active" && strings.Contains(a.GetQuery(), query) && a.GetCancellable() {
				return a.GetId()
			}
		}
		select {
		case <-ctx.Done():
			t.Fatalf("pg_sleep never appeared in the activity list: %v", list)
		case <-tick.C:
		}
	}
}
