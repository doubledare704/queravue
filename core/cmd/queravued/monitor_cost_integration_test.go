//go:build integration

package main

import (
	"context"
	"database/sql"
	"fmt"
	"net"
	"os"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"

	_ "github.com/go-sql-driver/mysql"
	_ "github.com/jackc/pgx/v5/stdlib"
	_ "github.com/microsoft/go-mssqldb"
	"github.com/redis/go-redis/v9"
	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const costWindow = 30 * time.Second

type serverCounters struct {
	statements float64
	serverMs   float64
	timed      bool
}

func sqlCounters(t *testing.T, driver, dsn, query string, millisDivisor float64) func(context.Context) serverCounters {
	db, err := sql.Open(driver, dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	return func(ctx context.Context) serverCounters {
		var calls, units float64
		if err := db.QueryRowContext(ctx, query).Scan(&calls, &units); err != nil {
			t.Fatalf("%s counters: %v", driver, err)
		}
		return serverCounters{statements: calls, serverMs: units / millisDivisor, timed: true}
	}
}

func mongoCounters(t *testing.T) func(context.Context) serverCounters {
	client, err := mongo.Connect(options.Client().ApplyURI("mongodb://" + net.JoinHostPort(getenvOr("MONGO_HOST", "127.0.0.1"), getenvOr("MONGO_PORT", "27017")) + "/?directConnection=true"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = client.Disconnect(context.Background()) })
	return func(ctx context.Context) serverCounters {
		var status struct {
			Opcounters struct{ Command int64 }
		}
		if err := client.Database("admin").RunCommand(ctx, bson.D{{Key: "serverStatus", Value: 1}}).Decode(&status); err != nil {
			t.Fatal(err)
		}
		return serverCounters{statements: float64(status.Opcounters.Command)}
	}
}

func redisCounters(t *testing.T) func(context.Context) serverCounters {
	client := redis.NewClient(&redis.Options{Addr: net.JoinHostPort(getenvOr("REDIS_HOST", "127.0.0.1"), getenvOr("REDIS_PORT", "6379")), Password: getenvOr("REDIS_PASSWORD", "queravue")})
	t.Cleanup(func() { _ = client.Close() })
	return func(ctx context.Context) serverCounters {
		stats, err := client.Info(ctx, "stats").Result()
		if err != nil {
			t.Fatal(err)
		}
		var total float64
		for _, line := range strings.Split(stats, "\r\n") {
			if value, ok := strings.CutPrefix(line, "total_commands_processed:"); ok {
				total, _ = strconv.ParseFloat(value, 64)
			}
		}
		commands, err := client.Info(ctx, "commandstats").Result()
		if err != nil {
			t.Fatal(err)
		}
		var usec float64
		for _, line := range strings.Split(commands, "\r\n") {
			if _, rest, ok := strings.Cut(line, "usec="); ok {
				value, _, _ := strings.Cut(rest, ",")
				part, _ := strconv.ParseFloat(value, 64)
				usec += part
			}
		}
		return serverCounters{statements: total, serverMs: usec / 1000, timed: true}
	}
}

func cpuSeconds() float64 {
	var usage syscall.Rusage
	_ = syscall.Getrusage(syscall.RUSAGE_SELF, &usage)
	return float64(usage.Utime.Sec) + float64(usage.Utime.Usec)/1e6 + float64(usage.Stime.Sec) + float64(usage.Stime.Usec)/1e6
}

func TestIntegrationMonitorSamplingCost(t *testing.T) {
	if os.Getenv("MONITOR_COST_PERF") != "1" {
		t.Skip("set MONITOR_COST_PERF=1 to measure sampling cost per engine")
	}
	mysqlTarget := workloadTarget("mysql")
	mssqlTarget := workloadTarget("mssql")
	mssqlTarget.params["database"] = "master"
	cases := []struct {
		name     string
		target   monitorTarget
		counters func(*testing.T) func(context.Context) serverCounters
	}{
		{"PostgreSQL", monitorPostgresTarget(), func(t *testing.T) func(context.Context) serverCounters {
			return sqlCounters(t, "pgx", fmt.Sprintf("postgres://queravue:queravue@%s/queravue?sslmode=disable", net.JoinHostPort(getenvOr("PG_HOST", "127.0.0.1"), getenvOr("PG_PORT", "5432"))),
				"SELECT coalesce(sum(calls),0)::float8, coalesce(sum(total_exec_time),0)::float8 FROM pg_stat_statements WHERE query NOT ILIKE '%pg_stat_statements%'", 1)
		}},
		{"MySQL", mysqlTarget, func(t *testing.T) func(context.Context) serverCounters {
			return sqlCounters(t, "mysql", fmt.Sprintf("root:%s@tcp(%s)/", getenvOr("MYSQL_ROOT_PASSWORD", "queravue"), net.JoinHostPort(getenvOr("MYSQL_HOST", "127.0.0.1"), getenvOr("MYSQL_PORT", "3306"))),
				"SELECT CAST(COALESCE(SUM(COUNT_STAR),0) AS DOUBLE), CAST(COALESCE(SUM(SUM_TIMER_WAIT),0) AS DOUBLE) FROM performance_schema.events_statements_summary_by_digest WHERE DIGEST_TEXT NOT LIKE '%events_statements_summary_by_digest%'", 1e9)
		}},
		{"SQL Server", mssqlTarget, func(t *testing.T) func(context.Context) serverCounters {
			return sqlCounters(t, "sqlserver", fmt.Sprintf("sqlserver://sa:%s@%s?TrustServerCertificate=true", getenvOr("MSSQL_SA_PASSWORD", "Queravue_dev1"), net.JoinHostPort(getenvOr("MSSQL_HOST", "127.0.0.1"), getenvOr("MSSQL_PORT", "1433"))),
				"SELECT CAST(COALESCE(SUM(s.execution_count),0) AS FLOAT), CAST(COALESCE(SUM(s.total_elapsed_time),0) AS FLOAT) FROM sys.dm_exec_query_stats s CROSS APPLY sys.dm_exec_sql_text(s.sql_handle) t WHERE t.text NOT LIKE '%dm_exec_query_stats%'", 1000)
		}},
		{"MongoDB", workloadTarget("mongodb"), mongoCounters},
		{"Redis", monitorTarget{"redis", map[string]string{"hosts": net.JoinHostPort(getenvOr("REDIS_HOST", "127.0.0.1"), getenvOr("REDIS_PORT", "6379"))}, getenvOr("REDIS_PASSWORD", "queravue")}, redisCounters},
	}
	t.Log("| Engine | Interval | Statements per tick | Server ms per tick | Core + test client CPU |")
	t.Log("|---|---:|---:|---:|---:|")
	for _, tc := range cases {
		for _, interval := range []time.Duration{2 * time.Second, time.Second} {
			t.Run(fmt.Sprintf("%s/%s", tc.name, interval), func(t *testing.T) {
				statements, server, cpu := measureCost(t, tc.target, tc.counters, interval)
				t.Logf("| %s | %s | %.2f | %s | %.2f %% |", tc.name, interval, statements, server, cpu)
			})
		}
	}
}

func measureCost(t *testing.T, target monitorTarget, newCounters func(*testing.T) func(context.Context) serverCounters, interval time.Duration) (statements float64, server string, cpu float64) {
	t.Helper()
	cc, ctx, stop := startCoreRPC(t.Context(), t, t.TempDir(), "memory")
	defer stop()
	id := target.open(ctx, t, cc)
	counters := newCounters(t)
	watchCtx, cancel := context.WithCancel(ctx)
	defer cancel()
	watch, err := queravuev1.NewMonitorServiceClient(cc).WatchMetrics(watchCtx, &queravuev1.WatchMetricsRequest{SessionId: id, IntervalMs: uint32(interval / time.Millisecond)})
	if err != nil {
		t.Fatal(err)
	}
	const warmUpTicks = 2
	ticks, warm := 0, 0
	var windowStart, windowEnd time.Time
	var before, after serverCounters
	var cpuBefore, cpuAfter float64
	deadline := time.Now().Add(costWindow + 20*time.Second)
	for time.Now().Before(deadline) && windowEnd.IsZero() {
		event, err := watch.Recv()
		if err != nil {
			t.Fatal(err)
		}
		if event.GetSample() == nil {
			continue
		}
		switch {
		case windowStart.IsZero() && warm < warmUpTicks:
			warm++
			if warm == warmUpTicks {
				before, cpuBefore, windowStart = counters(ctx), cpuSeconds(), time.Now()
			}
		case !windowStart.IsZero():
			ticks++
			if time.Since(windowStart) >= costWindow {
				after, windowEnd, cpuAfter = counters(ctx), time.Now(), cpuSeconds()
			}
		}
	}
	if windowEnd.IsZero() || ticks == 0 {
		t.Fatal("the measurement window did not complete")
	}
	cpu = (cpuAfter - cpuBefore) / windowEnd.Sub(windowStart).Seconds() * 100
	statements = (after.statements - before.statements) / float64(ticks)
	server = "n/a"
	if before.timed {
		server = fmt.Sprintf("%.2f", (after.serverMs-before.serverMs)/float64(ticks))
	}
	return statements, server, cpu
}
