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

## Lane C: close-out measurements

Apple M4 Pro, macOS 27.2.1, 2026-11-30, docker databases from `dev/docker-compose.yml` (PostgreSQL 17.11, MySQL 8.4.13, SQL Server 2022 CU27 under emulation, MongoDB 8.0.34, Redis 7.4.12). Each number is from one run unless a range is shown.

### App, ten-minute dashboard on a release build
`make perf-monitor-release`: release macOS build, real core, PostgreSQL, monitor dashboard open for 600 s.

| Measure | MiB |
|---|---:|
| App RSS idle 30 s after launch | 153.5 |
| App RSS baseline (dashboard just opened) | 166.8 |
| App RSS peak during the 600 s | 193.8 |
| App RSS after the run (closed, disconnected) | 149.0 |
| Core RSS peak | 42.0 (idle 37.1) |

Growth over the baseline is **27.0 MiB against the 30 MiB gate: passed**, by 3 MiB. The gate measures from the baseline taken after the dashboard opens, which is already 13 MiB above idle; against the idle figure the peak is 40.3 MiB higher. The per-minute checkpoints go up and down (141 to 172 MiB) with no trend, and the app ends below its baseline, so the peak is allocator churn and not a leak. The 10-minute topology view was not open in this run (PostgreSQL has no replicas here), so the topology polling is covered only by the ten-minute core run in Lane W.

### Explain time for a 50-join PostgreSQL query
A 51-table self-join over `workload_users` (1,000 rows), 152 plan nodes, ten runs through `ExplainService` (`EXPLAIN_PERF=1`):

| Mode | Round trip, mean | Max |
|---|---:|---:|
| Estimate | 171 ms | 202 ms |
| Analyze | 178 ms | 202 ms |

The server's own planning time was 146 ms in Analyze; PostgreSQL's estimate output carries no planning time, so the estimate shows 0.

### Plan graph, 500 nodes
Profile build, no core, `make test-perf-plan-graph`: 500 nodes in a binary tree, 120 mouse-drag steps.

| Pan | Frames | Mean build | p90 build | p99 build | Worst |
|---|---:|---:|---:|---:|---:|
| Fitted to the window | 118 | 2.7 ms | 3.6 ms | 4.0 ms | 4.0 ms |
| Full size | 118 | 0.8 ms | 0.9 ms | 1.4 ms | 1.7 ms |

Opening the graph takes 470 ms. Both pans pass the 8 ms p90 build gate shared with the diagram. Raster times are not reported on this macOS backend.

### Sampling cost per engine
`MONITOR_COST_PERF=1`, 30 s windows after two warm-up ticks. Statements and server time are the difference in the server's own counters (`pg_stat_statements`, the MySQL digest table, `sys.dm_exec_query_stats`, Mongo `opcounters.command`, Redis `total_commands_processed`), excluding the statements that read them. CPU is the whole test process (core in-process plus the gRPC client) as a share of one core.

| Engine | Interval | Statements per tick | Server ms per tick | CPU |
|---|---:|---:|---:|---:|
| PostgreSQL | 2 s | 2.99 | 0.41 | 0.08 % |
| PostgreSQL | 1 s | 2.98 | 0.36 | 0.14 % |
| MySQL | 2 s | 0.26 | 0.09 | 0.01 % |
| MySQL | 1 s | 0.17 | 0.09 | 0.01 % |
| SQL Server | 2 s | 1.97 | 23.21 | 0.08 % |
| SQL Server | 1 s | 1.95 | 20.75 | 0.15 % |
| MongoDB | 2 s | 8.18 | not measured | 0.11 % |
| MongoDB | 1 s | 4.91 | not measured | 0.25 % |
| Redis | 2 s | 1.93 | 0.14 | 0.11 % |
| Redis | 1 s | 1.46 | 0.12 | 0.15 % |

Read these with care:
- **The "at most one query per metric source every 2 s" budget is not shown by this table.** PostgreSQL issues about 3 statements per tick and SQL Server about 2, because a sample covers several sources (database stats, activity counts, replication or I/O). One statement per source per tick holds only if each of those counts as a source, which this test cannot tell.
- MySQL's digest counter under-reports: the monitor reads `SHOW` and `information_schema`, which the digest table does not always keep. Treat 0.2 to 0.3 as a lower bound.
- MongoDB's `opcounters.command` also counts driver heartbeats and replication commands, so 8.18 and 4.91 are upper bounds; the per-tick figure shrinks at 1 s because the background rate is fixed. Server time is not measured, because the profiler would add load.
- SQL Server's 21 to 23 ms of server time per tick is the most expensive source here (`sys.dm_os_performance_counters`, under x86 emulation).
- CPU stays below 0.3 % of one core at either interval.

### Time from `rs.stepDown()` to the new primary
`mongo-rs3` (3 members, one hidden and delayed), `TOPOLOGY_STEPDOWN=1`. Core reports the new primary, polled every 250 ms; the app polls every 5 s, so the view shows it within the election time plus at most 5 s.

| Step-down | Election seen by core | View, worst case |
|---|---:|---:|
| `replSetStepDown: 15` (as `rs.stepDown()`), 3 runs | 260 to 280 ms | 5.3 s |
| same with `force: true` | 1.3 s in one run; 9.3 to 10.7 s in three earlier runs | up to 15.7 s |

The criterion (new primary in the view within 10 s of `rs.stepDown()`) holds for the unforced step-down. A forced step-down skips the hand-over to a caught-up secondary, so the others wait for the 10 s election timeout, and the view can take longer than 10 s. `TestIntegrationTopologySeesNewPrimaryAfterStepDown` steps down without `force`, as `rs.stepDown()` does, so its 10 s deadline checks this criterion.

### Time from workload start to all planted queries in the top 5
`make test-e2e-workload`: the clock starts when the workload process starts, after its build and `-setup-only` reset. The test refreshes the slow-queries list every 2 s; the monitor tab itself loads it on open and on manual refresh.

| Engine | Runs | Time to all three in the top 5 |
|---|---:|---|
| PostgreSQL | 2 | 4.7 s, 4.8 s |
| MongoDB | 2 | 8.7 s, 12.8 s |

Both are far inside the 60 s limit. The core API exit test (`make test-integration-workload`) passes on PostgreSQL, MySQL, SQL Server and MongoDB. The join culprit may be the join or the scan under it (`JOIN|SCAN`): SQL Server picked either between runs. MySQL 8.4 runs the inequality join as a hash join with a `Filter` on top, so its culprit may also be that filter (`JOIN|SCAN|FILTER`). Its sort and the table scan under it take about the same time, and a CI run had the scan as the hottest node, so the MySQL sort accepts `SORT|SCAN`; the `SORT_SPILL` finding is still required. SQL Server sorts in parallel on a machine with many cores (`EXCHANGE` hottest) and serially on a 4-core CI runner (`SORT` hottest), so the sort accepts either.

```bash
make perf-monitor-release
make test-perf-plan-graph
EXPLAIN_PERF=1 go -C core test -count=1 -tags=integration -run FiftyJoin -v ./cmd/queravued
MONITOR_COST_PERF=1 go -C core test -count=1 -timeout 30m -tags=integration -run SamplingCost -v ./cmd/queravued
make db-mongo-rs3-up && TOPOLOGY_STEPDOWN=1 go -C core test -count=1 -tags=integration -run TopologyViewSees -v ./cmd/queravued
make test-e2e-workload
```
