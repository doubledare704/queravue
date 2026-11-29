# Iteration 14 performance

## Lane W

The opt-in benchmark runs the Go sidecar in the test process and consumes a real gRPC `WatchMetrics` stream against PostgreSQL 17.11 for ten minutes at the default two-second interval. It takes the baseline after opening the user session and before starting the watch. The existing core RSS harness samples `ps -o rss=` every 100 ms. The gate is a peak within 20 MiB of the baseline and at least 285 samples.

```bash
docker compose -f dev/docker-compose.yml up -d --wait postgres
MONITOR_MEMORY_PERF=1 go -C core test -count=1 -tags=integration -v -timeout 12m \
  -run '^TestIntegrationMonitorTenMinuteRSS$' ./cmd/queravued
```

### Results

Apple M4 Pro, macOS 27.2.1, Go 1.27.4, 2026-11-29.

| PostgreSQL fixture | Duration | Samples | Baseline | Peak | Growth |
|---|---:|---:|---:|---:|---:|
| Development Compose | 600.07 s | 300 | 40.73 MiB | 45.16 MiB | +4.42 MiB |
| Dedicated Compose project | 600.06 s | 300 | 40.80 MiB | 46.16 MiB | +5.36 MiB |

Both runs passed the 20 MiB RSS growth gate.

### Integration coverage

The gRPC tests cover the metric catalog, live samples, rates where available, and activity on PostgreSQL, MySQL, MariaDB, TiDB, SQL Server, MongoDB, Redis, and Valkey. The PostgreSQL test receives two samples while a 30-second `pg_sleep` is active, then cancels the statement and checks the watch ends when the session closes. The PostgreSQL SSH matrix counts bastion TCP connections and observes one SSH connection carrying both the user session and its dedicated monitoring backend.

```bash
docker compose -f dev/docker-compose.yml up -d --wait \
  postgres mysql mariadb tidb mssql mongo redis valkey
go -C core test -count=1 -tags=integration -v \
  -run '^TestIntegrationMonitor(MetricsAndActivity|ContinuesDuringPGSleep)$' ./cmd/queravued
dev/run-connectivity-cell.sh postgres ssh
```
