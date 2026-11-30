# Iteration 14 plan — Profiler, monitoring, clusters

**Status:** Done · 2026-11-30 · Protocol version 14 · PRs 0 to 2, 4 to 8 merged (#94 to #103 and the close-out); PR 3 (stretch) not built. Results in `docs/perf/iteration-14.md`; deviations in ADRs 0026 and 0027.

## Goal (from ROADMAP)
- Explain-plan visualizer (Postgres, MySQL, Mongo, SQL Server).
- Server monitoring dashboard (connections, ops/sec, slow queries, cache hit).
- Replica set / sharded cluster topology view.
- **Done when:** the slowest queries in a test workload can be found and explained in the app.

The exit criterion as a test:
- A fixed workload (`dev/workload/`, see PR 8) runs against the docker Postgres, MySQL, SQL Server and Mongo. It mixes cheap queries with three planted slow ones per engine: a full scan of a large table filtered on a column without an index, a join without a usable index, and a sort that cannot use an index (for Mongo, a `COLLSCAN` with an in-memory `SORT`).
- In the app, the slow-queries panel lists all three planted queries in its top 5 by total time within 60 s of the workload starting.
- "Explain" on each one opens a plan where the planted culprit node (sequential scan, nested loop over a scan, in-memory sort or `COLLSCAN`) is marked as the hottest node. This is checked by an e2e test on Postgres and Mongo, and by core integration tests on all four engines.

Added exit criteria for the other two features:
- The monitoring dashboard shows connections, throughput, cache hit ratio and replication lag (where the engine has replication) for Postgres, MySQL, SQL Server, Mongo and Redis, refreshed every 2 s. Monitoring a busy server never waits behind a long query on the user's session.
- The topology view shows a 3-member Mongo replica set and a 2-shard Mongo cluster with each member's role, state and lag. After `rs.stepDown()` on the primary, the view shows the new primary within 10 s. Redis Cluster shows its masters, replicas and slot ranges.
- Budgets hold: with the dashboard and topology view open for 10 minutes, app and core memory stay flat (core RSS peak ≤ baseline + 20 MiB, app RSS peak ≤ baseline + 30 MiB), and the core adds at most one monitoring query per metric source every 2 s.

## What we build on
| Need | Existing piece | ADR |
|---|---|---|
| Optional engine features, gated by name | capabilities, `CapabilityInterfaces`, registry test | 0003 |
| Running a statement on the user's session, cancel | `Executor`, `Session.Begin`, `QueryService.Cancel` | 0006 |
| Overlapping calls without the statement slot | `Session.Hold`, `RunWhenFree` | 0006, 0020 |
| One SSH tunnel shared by all connections of a session | `netpath.Tunnel` | 0018 |
| Engine figures shown without per-engine layout | `StatEntry` (key, label, formatted value) | 0012 §3 |
| Index usage and table stats to suggest fixes | `IndexService`, `StatsService` | 0012 |
| SQL per dialect, statement splitting | `sqldialect`, `sqlsplit` | 0008 |
| Mongo commands and EJSON | `engine/mongo`, shell `cursor.explain()` | 0009, 0010 |
| Generated MQL from SQL mode and the pipeline builder | `TranslateMongoSql`, pipeline builder | 0021, 0022 |
| Graph drawing with pan, zoom and export | diagram canvas | 0017 |
| Redis Cluster and Sentinel discovery | `engine/redis/topology.go` | 0020 |
| Production confirmation | `CONFIRMATION_REQUIRED` + `confirmed=true` | 0009 §8, 0012 §5 |
| Typed in-band errors | `AdminError` | 0012 §4 |

## Decisions to record (PR 0)

### ADR 0026 — Explain plans
1. **Capability `CapExplain = "explain"`** with `engine.Explainer{ Explain(ctx, ExplainRequest) (Plan, error) }`, as PRD §8 names it. The request holds the statement (SQL text, or a Mongo command: `find`, `aggregate`, `count`, `distinct`, `update`, `delete`), the database, and a mode:
   - `ESTIMATE`: the planner's plan, nothing runs. Always available.
   - `ANALYZE`: the statement runs and the plan carries actual rows and times. Offered only where the engine supports it. Core reports the supported modes per session in `GetExplainOptions`, so the UI never checks an engine id.
2. **One normalised plan tree**, so the UI has one renderer:
   - `PlanNode`: id, `operation` (a normalised category: `SCAN`, `INDEX_SCAN`, `INDEX_ONLY_SCAN`, `LOOKUP`, `JOIN`, `SORT`, `AGGREGATE`, `FILTER`, `LIMIT`, `MATERIALIZE`, `UNION`, `EXCHANGE`, `WRITE`, `OTHER`), `label` (the engine's own operator name, such as `Hash Join` or `IXSCAN`), the object it touches (table, index, collection), estimated rows and cost, actual rows, loops and time when analysed, an optional I/O figure (buffers, pages, documents examined), extra figures as `StatEntry` rows, and children.
   - `Plan`: the root, totals (planning and execution time), the rejected plans for Mongo, per-shard subtrees for a sharded Mongo cluster, warnings, and the native plan as text (`raw`, JSON or XML as the server sent it) for a "Raw" tab and for copying.
   - Core computes derived figures so the UI does not: self time per node (total minus children, times loops), share of total time, and the misestimate factor (actual over estimated rows).
3. **Hot spots are computed in core** as `PlanFinding`s on nodes, each with a kind and a short message: `HOTTEST_NODE` (largest self time, or largest cost when estimated), `FULL_SCAN_LARGE` (a scan over a table whose stats say more than 10k rows), `MISESTIMATE` (factor ≥ 10 either way), `SORT_SPILL` or in-memory sort over many rows, `NO_INDEX_FOR_FILTER` (a scan with a filter on columns that no index of that table leads with, checked against `ListIndexes`). The exit test asserts on these findings. They are hints; the UI never rewrites queries.
4. **Sources per engine.** Each package parses its own format into the shared tree, with golden tests on captured plans in `testdata/`.

   | Engine | Estimate | Analyze | Notes |
   |---|---|---|---|
   | PostgreSQL | `EXPLAIN (FORMAT JSON, VERBOSE)` | `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)` | `GENERIC_PLAN` (PG16+) for normalised slow-query text with `$n` placeholders |
   | CockroachDB | `EXPLAIN (VERBOSE)` | `EXPLAIN ANALYZE` | text tree; no JSON format, so a text parser; best effort |
   | MySQL | `EXPLAIN FORMAT=JSON` | `EXPLAIN ANALYZE` (tree text; JSON where `explain_json_format_version=2` allows) | PR 2 checks 8.4 and picks one parser |
   | MariaDB | `EXPLAIN FORMAT=JSON` | `ANALYZE FORMAT=JSON` | own JSON shape |
   | TiDB | `EXPLAIN FORMAT='tidb_json'` | `EXPLAIN ANALYZE` | |
   | SQL Server | `SET SHOWPLAN_XML ON` | `SET STATISTICS XML ON` | showplan XML; the `SET` runs on the same connection, so explain holds the statement slot |
   | MongoDB | `explain` with `queryPlanner` | `executionStats` / `allPlansExecution` | winning and rejected plans; aggregation stages; `shards` subtrees on mongos |
   | DocumentDB, Cosmos DB | as Mongo where accepted | as Mongo where accepted | rejection becomes `UNSUPPORTED`, as in ADR 0012 |
   | SQLite | `EXPLAIN QUERY PLAN` | — | cheap; used by the e2e smoke test of the plan view |
   | DuckDB, ClickHouse, Oracle | `EXPLAIN (FORMAT JSON)`, `EXPLAIN json=1`, `EXPLAIN PLAN` + `DBMS_XPLAN` | DuckDB `EXPLAIN ANALYZE` | stretch PR 3; not gated |
5. **Safety.** `ESTIMATE` never runs the statement. `ANALYZE` does, so:
   - A read-only statement (classified by `sqlsplit` or the Mongo command name) runs as is.
   - A write statement needs `confirmed=true` on every connection. Where the engine has transactional DML (Postgres, CockroachDB, SQL Server, MySQL InnoDB), core wraps it in a transaction that is always rolled back, and says so in the plan's warnings. Where it does not, `ANALYZE` of a write is refused with `UNSUPPORTED`. DDL is never analysed.
   - Mongo `explain` with `executionStats` on `update` and `delete` does not write; it is allowed without confirmation.
   - On a production connection, `ANALYZE` of anything needs `confirmed=true`, because it puts real load on the server.
   - Analyse runs on the user's session through `Session.Begin`, so it is cancellable with the existing `Cancel` and shows in the history like any statement.
6. **Contract** (`explain.proto`, `ExplainService`): `GetExplainOptions(session)` returns the supported modes; `Explain(session, statement, mode, confirmed)` returns `Plan` or an in-band `ExplainError` (CONFIRMATION_REQUIRED, UNSUPPORTED, INVALID, SERVER, CANCELED, TIMEOUT). Unary: cancelling the call cancels the context. Plans are small (a 500-node plan is tens of KiB), so they do not stream.

### ADR 0027 — Server monitoring and cluster topology
1. **Three capabilities, not one fat `Monitor`:**
   - `CapMonitor = "monitor"`: `engine.Monitor{ MetricCatalog() []MetricDescriptor; SampleMetrics(ctx) (MetricSample, error); ListActivity(ctx) ([]Activity, error) }`.
   - `CapSlowQueries = "slow_queries"`: `engine.SlowQueryLister{ SlowQuerySources(ctx) []SlowQuerySource; ListSlowQueries(ctx, SlowQueryRequest) ([]SlowQuery, error) }`. Engines that can stop a running query also implement `ActivityKiller{ CancelActivity(ctx, id, terminate bool) error }`, found with `engine.As` like `IndexWriter`, without a capability name of its own.
   - `CapTopology = "topology"`: `engine.TopologyInspector{ Topology(ctx) (Topology, error) }`.
2. **Monitoring uses its own connection.** Statements on a session run one at a time (ADR 0006), and a pgx or SQL Server connection serving another request answers "conn busy". So each watch opens one extra `Conn` from the session's saved config through the same `Opener`, sharing the session's SSH tunnel (ADR 0018). It is named `queravue-monitor` where the engine has an application name, so `ListActivity` can hide it. It closes when the last watch on the session ends or the session closes, and it is never used for user statements. On engines where the extra connection is impossible or pointless (SQLite, DuckDB), the capability is not declared.
3. **Metric model.**
   - `MetricDescriptor`: a stable key, label, unit (`COUNT`, `PER_SECOND`, `BYTES`, `PERCENT`, `MILLISECONDS`, `SECONDS`), kind (`GAUGE`, or `COUNTER` that core turns into a rate), and group (`CONNECTIONS`, `THROUGHPUT`, `CACHE`, `MEMORY`, `REPLICATION`, `STORAGE`, `LOCKS`, `OTHER`).
   - Shared keys where the meaning matches across engines: `connections.active`, `connections.open`, `connections.max`, `throughput.queries_per_sec`, `throughput.commits_per_sec`, `throughput.ops_per_sec` (Mongo and Redis), `cache.hit_ratio`, `memory.used_bytes`, `replication.lag_seconds`. Anything else uses an engine-prefixed key and is rendered from its descriptor. The UI lays out by group and unit, never by engine.
   - Core turns counters into rates over the last interval, handles counter resets (a server restart shows a gap, not a negative rate), and leaves unknown values unset, never zero (the ADR 0012 rule).
4. **Watch lifecycle and cost.**
   - `WatchMetrics` is a server stream. Core samples every `interval` (default 2 s, minimum 1 s) and sends one `MetricSample` per tick. All metrics of one source come from one round trip where the server allows it (`serverStatus`, `INFO`, one `SELECT` over the stats views).
   - Core keeps a ring buffer of the last 15 minutes per watched session (450 samples × about 30 numbers), so a newly opened dashboard fills its charts at once. The UI keeps only the visible window. Nothing is persisted; history across restarts is a task-manager (It. 15) and dashboards (It. 17) concern.
   - Closing the stream stops sampling. A sampling error is sent in-band and sampling continues with backoff; a lost tunnel ends the watch with `NETWORK`, which also feeds the status bar (part of the It. 10 session-health gap).
5. **Sources per engine.**

   | Engine | Metrics | Activity | Slow queries | Topology |
   |---|---|---|---|---|
   | PostgreSQL | `pg_stat_database`, `pg_stat_activity` counts, `pg_stat_io` (17) or `pg_stat_bgwriter`; hit ratio from `blks_hit` / `blks_read` | `pg_stat_activity` | `pg_stat_statements` (needs the extension; otherwise the source says so and how to enable it) and long-running `pg_stat_activity` rows | `pg_stat_replication` on a primary, `pg_stat_wal_receiver` on a replica |
   | CockroachDB | `crdb_internal.node_metrics` subset | `SHOW CLUSTER STATEMENTS` | `crdb_internal.statement_statistics` | `crdb_internal.gossip_nodes` (stretch) |
   | MySQL, MariaDB, TiDB | `SHOW GLOBAL STATUS` (`Questions`, `Com_commit`, `Threads_*`, `Innodb_buffer_pool_read_*`) | `performance_schema.processlist` or `SHOW PROCESSLIST` | `performance_schema.events_statements_summary_by_digest`; MariaDB without it reports the source unavailable | `SHOW REPLICAS` / `SHOW REPLICA STATUS` |
   | SQL Server | `sys.dm_os_performance_counters` | `sys.dm_exec_requests` + `sys.dm_exec_sessions` | `sys.dm_exec_query_stats` + `sys.dm_exec_sql_text`; Query Store when enabled | Availability Groups out of scope |
   | MongoDB | `serverStatus` (`opcounters`, `connections`, `wiredTiger.cache`, `mem`) | `$currentOp` | the database profiler (`system.profile`), plus long-running `$currentOp` entries | `hello`, `replSetGetStatus`, `replSetGetConfig`; on mongos `listShards`, `config.mongos`, `balancerStatus`, chunk counts per shard (capped) |
   | Redis, Valkey | `INFO` (`instantaneous_ops_per_sec`, `connected_clients`, keyspace hits and misses, `used_memory`) | `CLIENT LIST` | `SLOWLOG GET` | `INFO replication`, `CLUSTER SHARDS` (or `CLUSTER NODES`), Sentinel `masters` / `replicas` |
   | ClickHouse, Oracle | `system.metrics`, `system.events`; `v$sysstat` | `system.processes`; `v$session` | `system.query_log`; `v$sql` | — (stretch PR 5) |
6. **Slow query model.** `SlowQuery`: a fingerprint, the normalised text, a sample text when the source keeps one, calls, total, mean and max time, rows, database, user, first and last seen, and the source (`STATEMENT_SUMMARY`, `PROFILER`, `SLOWLOG`, `RUNNING`). Listing is sorted by total time by default and capped (default 50, max 500). Query text can contain literal row data, so the logging rule applies: it is shown, never logged.
7. **Write actions and safety.**
   - Cancelling or terminating someone's query (`pg_cancel_backend` / `pg_terminate_backend`, `KILL QUERY` / `KILL`, `KILL <spid>`, `killOp`) always needs `confirmed=true`.
   - Turning on the Mongo profiler (`profile` level 1 with `slowms`) or `pg_stat_statements` setup is a server change: the UI offers it with the exact command, and it needs `confirmed=true`; on production connections it is never offered as one click, only shown as the command to run.
   - Resetting statistics (`pg_stat_statements_reset`, `SLOWLOG RESET`) is out of scope.
8. **Topology model.** `Topology`: a kind (`STANDALONE`, `REPLICA_SET`, `SHARDED`, `PRIMARY_REPLICA`, `REDIS_CLUSTER`, `SENTINEL`), groups (a replica set, a shard, the config servers, a Redis shard) and members. A member has an address, a role (`PRIMARY`, `SECONDARY`, `ARBITER`, `HIDDEN`, `DELAYED`, `ROUTER`, `CONFIG`, `REPLICA`, `SENTINEL`; a Redis master is `PRIMARY`), a state and health, lag in seconds, its sync source, priority and votes, version and uptime where known, extra figures as `StatEntry`, and `is_current` for the member the session reads from. The current read preference comes from the connection settings (`read_preference` already exists on Mongo); changing it is a connection edit, not a topology action.
9. **Contract** (`monitor.proto`, `MonitorService`): `ListMetrics`, `WatchMetrics` (server stream), `ListActivity`, `CancelActivity` (confirmed), `ListSlowQueries`, `GetSlowQuerySources` (each source's availability and how to enable it), `GetTopology`. Typed in-band `MonitorError` kinds: CONFIRMATION_REQUIRED, UNSUPPORTED, UNAVAILABLE (a source that exists but is off, with a hint), PERMISSION (the user lacks the grant, for example `pg_read_all_stats` or `clusterMonitor`), NETWORK, TIMEOUT, CANCELED, SERVER. Topology is polled by the UI (`GetTopology` every 5 s while the view is open); it is small and failovers are rare, so it does not need its own stream.

## Contract (PR 0)
- `proto/queravue/v1/explain.proto`, `ExplainService` (`GetExplainOptions`, `Explain`), as in ADR 0026 §6. A target is SQL text or a Mongo command (name plus EJSON body); a `Plan` holds the `PlanNode` tree with raw and derived figures, rejected and per-shard plans, `PlanFinding`s, warnings and the native plan.
- `proto/queravue/v1/monitor.proto`, `MonitorService` (`ListMetrics`, `WatchMetrics` with a backfill first, `ListActivity`, `CancelActivity`, `GetSlowQuerySources`, `ListSlowQueries`, `GetTopology`), as in ADR 0027 §9.
- Capabilities `explain`, `monitor`, `slow_queries` and `topology` mapped in `CapabilityInterfaces`; no descriptor declares them until its implementation lands.
- `engine.Explainer`, `engine.Monitor`, `engine.SlowQueryLister`, `engine.ActivityKiller` and `engine.TopologyInspector` in `core/internal/engine`, with the plan, metric, slow-query and topology types.
- Protocol version 14. Stub services return `UNIMPLEMENTED`. Generated Go and Dart code is committed; fakes in `app/test/support/fakes.dart`.

## PRs and lanes
PR 0 lands first. Then two core lanes and one app lane run in parallel: **X** (explain), **W** (watch: monitoring, slow queries, topology), **A** (app). PR 8 is the workload and exit test.

| PR | Lane | Scope | Done when |
|---|---|---|---|
| 0 | — | ADRs 0026 and 0027, `explain.proto`, `monitor.proto`, capability constants and interfaces, stubs, protocol version 14 | `buf lint` and `buf breaking` clean, generated code committed, Hello reports 14 |
| 1 | X | `core/internal/explain` (plan tree helpers, derived figures, findings with `ListIndexes` and `TableStats`); `ExplainService`; Postgres, CockroachDB and SQLite explainers; analyse safety (rollback wrapper, confirmation) | golden tests per captured plan; findings unit tests; integration on Postgres, CockroachDB, SQLite; analyse of an `UPDATE` leaves the table unchanged |
| 2 | X | Explainers for MySQL, MariaDB, TiDB, SQL Server (showplan XML) and Mongo (find, aggregate, write commands, rejected plans, sharded `shards` subtree), DocumentDB as accepted | goldens per engine and version in `testdata/`; integration on the docker DBs and the sharded fixture |
| 3 | X | Stretch: DuckDB (tagged), ClickHouse, Oracle explainers | goldens; integration where the dev image allows; not gated |
| 4 | W | `core/internal/monitor` (monitor connection per session, sampler with rate and reset handling, ring buffer, watch fan-out); `MonitorService` metrics, activity and cancel; Postgres, MySQL family, SQL Server, Mongo and Redis monitors | sampler unit tests with a fake clock; integration per engine; watch shares the tunnel over SSH; 10-minute watch keeps core RSS flat |
| 5 | W | Slow-query listers (`pg_stat_statements`, digest summary, `dm_exec_query_stats`, profiler, `SLOWLOG`) with source availability; topology for Mongo replica set and sharded cluster, Redis Cluster and Sentinel, Postgres and MySQL replication, on the fixtures from PR 5a | integration on each fixture; a step-down test sees the new primary; unavailable sources report how to enable them |
| 5a | W | Dev fixtures (below): `pg_stat_statements`, `postgres-replica`, `mongo-rs3` and `mongo-sharded` profiles, MySQL and SQL Server grants | each profile comes up healthy with a `make` target; a plain `docker compose up` is unchanged |
| 6 | A | Plan view: tree with cost and time bars, a graph mode on the diagram canvas, node details, findings highlighted, raw tab, estimate vs analyse toggle with confirmation; entry points from the SQL editor, Mongo shell and filter bar, pipeline builder, SQL mode for Mongo (explain the generated MQL), history and slow queries; palette entries and shortcuts | widget tests and goldens for the tree, graph and details; e2e explain on SQLite and Postgres |
| 6b | A | Explain from a slow-query row into the plan view (SQL with or without a sample, Mongo profiler entries); `*.plan.json` save and open if small | action tests per slow-query shape; widget test that Explain opens a plan tab |
| 7 | A | Monitoring tab: metric tiles and sparklines by group (`CustomPainter`, no chart dependency), activity list with cancel, slow-queries table with source banners and "Explain"; topology view (members by group, roles, lag, current member, polling) | widget tests and goldens; 10-minute open dashboard with flat app memory |
| 8 | — | Workload runner in `dev/workload/` with planted slow queries; e2e "find and explain the slowest queries" on Postgres and Mongo; integration version on MySQL and SQL Server; docs (`docs/explain.md`, `docs/monitoring.md`, engine notes for grants and quirks), `docs/perf/iteration-14.md`, ROADMAP status and known gaps, ADR status | exit criteria above recorded and green |

Order: PR 1 and PR 4 start as soon as PR 0 merges. PR 2 follows PR 1's tree helpers. PR 5a has no dependency and can start at once. PR 5 follows PR 4's monitor connection and PR 5a. PR 6 and PR 7 start on fakes and finish against PR 1/2 and PR 4/5. PR 6b follows PR 6 and PR 7. PR 8 needs PR 2, 5, 6b and 7.

## Dev fixtures
Added to `dev/docker-compose.yml` under profiles, so a plain `up` stays as it is:
- **Postgres:** the main service starts with `shared_preload_libraries=pg_stat_statements` and the seed creates the extension. A `postgres-replica` profile adds a streaming replica for the replication rows.
- **Mongo `mongo-rs3` profile:** a 3-member replica set (one hidden or delayed member to exercise roles), advertised under names the host can resolve, as the connectivity matrix does.
- **Mongo `mongo-sharded` profile:** a 1-member config replica set, two 1-member shard replica sets and one mongos, with one sharded collection seeded across both shards.
- **MySQL:** `performance_schema` is on by default in 8.4; the seed grants the test user `PROCESS` and `SELECT` on `performance_schema`.
- **SQL Server:** the seed grants `VIEW SERVER STATE` to the test login.
- **Redis:** the existing `redis-cluster` profile; `slowlog-log-slower-than` lowered in the workload setup only.
- The workload uses the existing large Postgres seed (500 tables) plus one table of about 2M rows built by the iteration 13 mock data generator or `generate_series`, so the planted full scans are slow for real.

## Testing
- **Plan goldens:** captured native plans per engine and version in each engine's `testdata/explain/`, parsed into the normalised tree and compared as JSON. Regenerate with `-update` against the docker DBs and review the diff.
- **Findings:** table-driven tests over hand-built trees for every finding kind, including the misestimate factor on both sides and loops.
- **Analyse safety:** integration test per transactional engine that `ANALYZE` of `UPDATE`/`DELETE` leaves the data unchanged; refusal without `confirmed`; refusal of DDL; production confirmation.
- **Sampler:** fake clock and fake source: rates, counter reset, missing values stay unset, backoff after errors, the watch stops when the stream closes, ring buffer bounds.
- **Monitor connection:** integration test that a 30 s `pg_sleep` on the session does not delay samples; over the SSH matrix cell, the watch uses the session's tunnel and opens no second one.
- **Topology:** step-down on `mongo-rs3`; `mongo-sharded` shows both shards and the mongos; Redis Cluster slot ranges match `CLUSTER SHARDS`.
- **Exit e2e (PR 8):** start the workload, open the monitoring tab, read the top 5 slow queries, explain each, assert the culprit finding. Runs on Postgres in the macOS e2e job and on Mongo when the docker DBs are available.
- **Memory:** a 10-minute watch with the dashboard and topology open samples core and app RSS with the fixed method from `docs/perf/iteration-12-app-idle.md` and asserts the peaks.

## Measurements for `docs/perf/iteration-14.md`
- Explain: time to plan for a 50-join Postgres query and for a 500-node plan render in the app (frame times while panning the graph).
- Sampling cost per engine: round trips and server time per tick; core CPU at a 2 s and a 1 s interval.
- Core and app RSS over a 10-minute watch with dashboard and topology open.
- Time from `rs.stepDown()` to the new primary in the view.
- Time from workload start to all planted queries in the top 5.

## Risks
- **Plan formats change between server versions** (MySQL JSON versions, showplan XML attributes, Mongo `explain` layout across 6.0 to 8.0, slot-based engine plans). Parsers keep unknown fields as `StatEntry` rows and fall back to `OTHER` nodes instead of failing; goldens are kept per version we test.
- **Text plans** (CockroachDB, MySQL `EXPLAIN ANALYZE` tree) are fragile to parse. They are best effort, and the raw tab always shows the original.
- **Missing grants and disabled sources** are the normal case on managed servers (`pg_stat_statements` absent, no `clusterMonitor`, no `VIEW SERVER STATE`). Every source reports `UNAVAILABLE` or `PERMISSION` with the grant or setting it needs, and the rest of the dashboard keeps working.
- **Monitoring load on the server:** one round trip per source per tick, a 1 s floor, and sampling only while a watch is open. The Mongo chunk count on big clusters is capped and refreshed at the topology interval, not every tick.
- **A second connection per watch** may hit connection limits on small servers or poolers (PgBouncer in transaction mode). If it cannot connect, the watch reports it and the rest of the session is unaffected.
- **Analyse is real load** and, for writes, real locks until the rollback. The confirmation names it, and production connections always confirm.
- **Mongo sharded fixture on CI** is heavy (five containers). It runs in the docker integration job only, behind its profile.

## Open questions
1. Should plans be saveable in the workspace (`*.plan.json`) and comparable side by side (before and after an index)? Proposed: save in PR 6 if cheap; compare later with data compare (It. 16).
2. Should metric history persist across restarts? Proposed: no in It. 14; the task manager (It. 15) and dashboards (It. 17) decide where history lives.
3. Should the monitor offer "create index" from a `NO_INDEX_FOR_FILTER` finding by opening the index manager prefilled? Proposed: yes as a link into the existing index dialog with a dry-run preview (ADR 0012 §5), no new write path.
4. SQL Server Availability Groups and Postgres logical replication slots in the topology view: out of scope unless asked; logical replication returns in It. 16 (real-time sync).
5. Does It. 14 close the It. 10 gap "idle tunnel loss needs session-health reporting"? Proposed: only for sessions with an open watch; a general health stream stays a separate item.

## Batch 1 prompts (after PR 0)

**Base:** `main` at `d1e4f02` (PR 0 merged as #94). The contract, the stub `ExplainService` and `MonitorService`, the engine interfaces in `core/internal/engine/explain.go` and `monitor.go`, the capabilities `explain` / `monitor` / `slow_queries` / `topology` and protocol version 14 are on main.

| Job | PR | Area | Depends on | Can run now |
|---|---|---|---|---|
| X1 | 1 | `core/internal/explain` (new), `core/internal/api/explain_service.go`, `engine/{postgres,sqlite}` explain files | — | yes |
| W1 | 4 | `core/internal/monitor` (new), `core/internal/api/monitor_service.go`, `engine/{postgres,mysql,mssql,mongo,redis}` monitor files | — | yes |
| F1 | 5a | `dev/docker-compose.yml` profiles, `dev/seed/*`, `Makefile` targets | — | yes |
| A1 | 6 | `app/lib/features/explain/` (new) | X1 for real data; builds on fakes | yes |
| A2 | 7 | `app/lib/features/monitor/` (new) | W1 (and PR 5) for real data; builds on fakes | yes |

PR 2 (X2: MySQL family, SQL Server and Mongo explainers) starts when X1's tree helpers are merged. PR 5 (W2: slow queries and topology) starts when W1 and F1 are merged. PR 3 (stretch explainers) can follow X1 at any time. They go in batch 2, and PR 8 comes last.

**Shared files:**
- X1 and W1 both add a capability to the one-line `Capabilities:` list in `core/internal/engine/postgres/engine.go` (and W1 to the MySQL, SQL Server, Mongo and Redis descriptors). Append at the end of the list and change nothing else on that line; whichever merges second rebases. Put engine code in new files (`explain.go`, `monitor.go`) in each engine package.
- A1 and A2 both touch `app/lib/features/editor/application/editor_tabs.dart` (`TabKind`), `app/lib/features/command_palette/application/builtin_actions.dart` and `app/lib/features/schema/presentation/schema_tree_view.dart`. Keep edits additive (one enum value, one action, one menu entry each).
- F1 edits `dev/docker-compose.yml` and the seeds. No other batch 1 job touches them; W1 uses the existing services.
- No job changes anything under `proto/`, `core/internal/engine/explain.go` or `core/internal/engine/monitor.go`. A contract change goes in a separate PR.

### Prompt X1 — PR 1: explain core, Postgres, CockroachDB and SQLite

```text
Repository: Queravue (Flutter desktop UI in app/, Go core in core/, gRPC contract in proto/). Read AGENTS.md and CLAUDE.md first and follow them: names over comments, ctx first, wrapped errors, table-driven tests, no new dependencies without a reason in the PR. Do NOT change anything under proto/, core/internal/engine/explain.go or core/internal/engine/monitor.go.

Context: Iteration 14 adds an explain-plan visualizer. Read docs/adr/0026-explain-plans.md, docs/plans/iteration-14.md (PR 1 row, Testing), proto/queravue/v1/explain.proto, core/internal/engine/explain.go (Explainer, ExplainRequest, Plan, PlanNode), core/internal/api/explain_service.go (stub), core/internal/api/admin_error.go (isProduction), core/internal/session (Begin, Cancel), core/internal/sqlsplit (statement classification), core/internal/engine/index.go (IndexManager, StatsProvider) and the postgres and sqlite engine packages.

Task: implement PR 1 on a new branch `iteration-14-pr1-explain-core` from the latest origin/main.
1. New package core/internal/explain, pure and engine-neutral:
   - Derived figures per node: self time over all loops (actual total × loops minus the children's), time share (of total self time, or of total cost when estimated) and misestimate factor (actual rows ÷ estimated rows, guarded against zero).
   - Findings (ADR 0026 §3): HOTTEST_NODE, FULL_SCAN_LARGE (more than 10,000 estimated rows, using StatsProvider.TableStats when available), MISESTIMATE (factor ≥ 10 either way), SORT_SPILL, NO_INDEX_FOR_FILTER (scan filter columns that no index from IndexManager.ListIndexes leads with). Lookups of stats and indexes go through small interfaces so tests use fakes; failures there drop the finding, never the plan.
   - Conversion to and from the proto messages.
2. ExplainService:
   - GetExplainOptions from Explainer.ExplainOptions().
   - Explain: classify the statement (sqlsplit for SQL, the command name for Mongo); a write in ANALYZE needs confirmed on every connection; any ANALYZE on a production connection needs confirmed; DDL in ANALYZE is UNSUPPORTED. Return CONFIRMATION_REQUIRED with an operation text, otherwise run through Session.Begin so QueryService.Cancel stops it, then add derived figures and findings. Map engine errors to ExplainError kinds; record the statement in the query history like other statements. NOT_FOUND for an unknown session, FAILED_PRECONDITION without the explain capability.
3. Explainers, in new explain.go files per engine package, each declaring CapExplain by appending it to the descriptor list (see "Shared files" in the plan):
   - PostgreSQL: EXPLAIN (FORMAT JSON, VERBOSE) and EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON); writes in ANALYZE run inside BEGIN … ROLLBACK and add a warning; map node types to PlanOperation, keep unknown keys as StatEntry details; buffers into io; raw JSON kept.
   - CockroachDB (postgres package, VariantCockroach): EXPLAIN (VERBOSE) and EXPLAIN ANALYZE text trees, best effort; unknown lines become OTHER nodes.
   - SQLite: EXPLAIN QUERY PLAN (id/parent rows to a tree); ESTIMATE only.
4. Tests:
   - Goldens: captured plans in each package's testdata/explain/ parsed into the tree and compared as JSON, regenerated with -update against the docker DBs.
   - Unit tests for the derived figures and every finding kind, including loops and zero estimates.
   - API tests with a fake Explainer for confirmation, production, DDL refusal and cancel.
   - Integration tests (//go:build integration) on Postgres, CockroachDB and SQLite. They check that ANALYZE of an UPDATE and a DELETE leaves the table unchanged, and that a seq scan on the large seed is flagged FULL_SCAN_LARGE and NO_INDEX_FOR_FILTER.

Done when: `cd core && go build ./... && go vet ./... && go test ./... && golangci-lint run` and the integration tests above are green, and a PR titled "Iteration 14 PR 1: explain core (Postgres, CockroachDB, SQLite)" is open against main.
```

### Prompt W1 — PR 4: monitoring core and metrics

```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Do NOT change anything under proto/, core/internal/engine/explain.go or core/internal/engine/monitor.go.

Context: Iteration 14 adds a server monitoring dashboard. Read docs/adr/0027-monitoring-and-topology.md (§1–5, §7, §9), docs/plans/iteration-14.md (PR 4 row, Testing, Risks), proto/queravue/v1/monitor.proto, core/internal/engine/monitor.go (Monitor, ActivityKiller, metric types and shared keys), core/internal/api/monitor_service.go (stub), core/internal/session/session.go (Opener, ReleasingOpener, Manager, Hold), core/internal/netpath/tunnel.go (one tunnel shared by every connection of a session) and core/internal/api/admin_error.go (isProduction). Slow queries and topology are PR 5; leave GetSlowQuerySources, ListSlowQueries and GetTopology UNIMPLEMENTED.

Task: implement PR 4 on a new branch `iteration-14-pr4-monitor-core` from the latest origin/main.
1. New package core/internal/monitor:
   - Monitoring connection: one extra engine.Conn per session with an open watch, opened from the session's saved connection through the same Opener and sharing its SSH tunnel. Use application name "queravue-monitor" where the engine supports it. It closes when the last watch ends or the session closes, and it is never used for user statements.
   - Sampler: interval default 2 s, floor 1 s; counters become rates over the interval; a counter that goes down is a reset and yields an unset value; unknown values stay unset; errors are reported and sampling backs off; a NETWORK error ends the watch.
   - Ring buffer: 15 minutes of samples per watched session, shared by all watches on that session. A new watch gets a backfill first.
   - Use an injectable clock so tests need no sleeps.
2. MonitorService: ListMetrics, WatchMetrics (backfill, then samples, in-band errors), ListActivity (hide the monitoring connection), CancelActivity (always needs confirmed; uses engine.As[ActivityKiller]). NOT_FOUND for an unknown session, FAILED_PRECONDITION without the monitor capability. Never log query text from activity.
3. Monitors, in new monitor.go files per engine package, each declaring CapMonitor by appending it to the descriptor list (see "Shared files" in the plan). Sources follow the table in ADR 0027 §5:
   - PostgreSQL (and CockroachDB where the views exist, otherwise do not declare it for that variant): pg_stat_database, pg_stat_activity, pg_stat_io (17) or pg_stat_bgwriter; cache.hit_ratio from blks_hit and blks_read; cancel and terminate with pg_cancel_backend and pg_terminate_backend.
   - MySQL, MariaDB and TiDB: SHOW GLOBAL STATUS, processlist, KILL QUERY and KILL.
   - SQL Server: sys.dm_os_performance_counters, dm_exec_requests and sessions, KILL.
   - Mongo: serverStatus, $currentOp, killOp.
   - Redis and Valkey: INFO, CLIENT LIST, CLIENT KILL ID.
   - Missing grants return a PERMISSION error naming the grant; the other metrics keep working.
4. Tests:
   - Sampler unit tests with a fake clock and source: rates, reset, unset values, backoff, stop on stream close, ring buffer bounds.
   - API tests with a fake Monitor.
   - Integration tests per engine on the docker DBs.
   - A test that a 30 s pg_sleep on the session does not delay samples.
   - Over the SSH matrix cell, a test that the watch reuses the session's tunnel.
   - A 10-minute watch (opt-in env, like GRIDFS_MEMORY_PERF) asserting core RSS peak ≤ baseline + 20 MiB. Put the numbers in docs/perf/iteration-14.md under "Lane W".

Done when: core build, vet, tests and lint are green, the integration tests pass on Postgres, MySQL, SQL Server, Mongo and Redis, and a PR titled "Iteration 14 PR 4: monitoring core and metrics" is open against main.
```

### Prompt F1 — PR 5a: dev fixtures for monitoring and topology

```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Do NOT change anything under proto/, core/ or app/.

Context: Iteration 14 needs slow-query sources and clusters to test against. Read docs/plans/iteration-14.md ("Dev fixtures"), docs/adr/0027-monitoring-and-topology.md §5, dev/docker-compose.yml (existing services, profiles such as large-schema and redis-cluster, the single-member Mongo replica set and its seed), dev/seed/*, dev/.env.example, docs/connectivity.md (advertised names for replica sets) and the Makefile (db-up, db-only and test targets).

Task: implement PR 5a on a new branch `iteration-14-pr5a-dev-fixtures` from the latest origin/main.
1. PostgreSQL:
   - Start the main service with shared_preload_libraries=pg_stat_statements and pg_stat_statements.track=all.
   - Create the extension in the seed.
   - Check that the existing integration tests still pass with it.
2. A postgres-replica profile: a streaming replica of the main service (replication user, pg_basebackup on first start), published on its own port variable.
3. A mongo-rs3 profile: a 3-member replica set with one hidden or delayed member. Members advertise names and ports the host can resolve, as the connectivity matrix does. Seed one collection.
4. A mongo-sharded profile:
   - a 1-member config replica set;
   - two 1-member shard replica sets;
   - one mongos;
   - a seed that enables sharding and shards one collection across both shards with enough documents to split chunks.
5. MySQL: grant the test user PROCESS and SELECT on performance_schema in dev/seed/mysql. SQL Server: grant VIEW SERVER STATE to the test login in the mssql seed.
6. Makefile targets to bring each profile up and down, port variables in dev/.env.example, and a short section in docs/testing.md listing the profiles and what they are for.

Done when: each profile comes up healthy from a clean state with its make target, a plain `docker compose -f dev/docker-compose.yml up -d` starts the same services as before, `cd core && go test -tags=integration ./...` still passes against the default services, and a PR titled "Iteration 14 PR 5a: dev fixtures for monitoring and topology" is open against main, listing the start-up time of each profile.
```

### Prompt A1 — PR 6: plan view in the app

```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Follow these rules from them:
- Riverpod plain Notifiers (ADR 0002) and feature-first folders.
- No business logic in widgets.
- Keyboard-first.
- Gate on capabilities; no engine ids in Dart.
- Golden tests for key widgets.
Do NOT change anything under proto/ or core/.

Context: Read docs/adr/0026-explain-plans.md, docs/plans/iteration-14.md (PR 6 row, open question 1) and proto/queravue/v1/explain.proto (generated Dart in app/lib/core_client/gen/queravue/v1/explain.*). Read app/lib/core_client/core_connection.dart (explainService). Look at app/lib/features/transfer for the repository/controller/fake pattern and at app/lib/features/diagram (diagram_canvas.dart, diagram_painter.dart) for pan, zoom and painting a graph. Look at the editor, shell, query_builder and mongo_sql features for where statements come from. The core ExplainService is a stub until PR 1; build against a fake repository and the real contract.

Task: implement PR 6 on a new branch `iteration-14-pr6-plan-view` from the latest origin/main.
1. app/lib/features/explain: a repository over ExplainService (GetExplainOptions, Explain), a controller per plan tab, and a plan tab kind.
2. Plan view:
   - A tree mode: one row per node with the label, object and index, estimated vs actual rows, and a bar for time share (or cost share when estimated).
   - A graph mode on the diagram canvas, with pan, zoom and export reused.
   - A details pane with every figure and StatEntry details of the selected node.
   - Findings highlighted on their nodes and listed in a side list that selects the node.
   - Tabs for rejected plans and per-shard plans when present, and a raw tab with copy.
   - Warnings shown above the plan.
3. Estimate vs analyse: the mode toggle shows only the modes GetExplainOptions returns. ANALYZE of a write, or on a production connection, shows a confirmation that names what will run and retries with confirmed. Cancel appears after 300 ms and calls QueryService.Cancel.
4. Entry points, each gated on the explain capability:
   - SQL editor: "Explain" and "Explain analyze" for the statement at the cursor or the selection.
   - Mongo shell and the document filter bar: the current find.
   - The pipeline builder: the pipeline.
   - SQL mode for Mongo: the generated MQL.
   - Query history: a past statement.
   - Command palette entries and shortcuts for all of these. Keep edits to shared files additive (see "Shared files" in the plan).
5. If it fits, save and open a plan as a workspace file `*.plan.json` (ADR 0011). Otherwise leave it out and say so in the PR.
6. Tests:
   - Controller tests with a fake repository: modes, confirmation, cancel, errors.
   - Widget tests and goldens for the tree, the graph and the details pane, using fixture plans that include findings, loops and a sharded plan.
   - Once PR 1 has merged, an e2e test (integration_test) that explains a query on SQLite and on the docker Postgres.

Done when: `cd app && flutter analyze && flutter test` are green and a PR titled "Iteration 14 PR 6: plan view" is open against main, noting whether the e2e test ran against a real PR 1 core.
```

### Prompt A2 — PR 7: monitoring tab and topology view in the app

```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Follow these rules from them:
- Riverpod plain Notifiers and feature-first folders.
- No business logic in widgets.
- Keyboard-first.
- Gate on capabilities; no engine ids in Dart.
- Goldens for key widgets.
- Only virtualized lists for long tables.
Do NOT change anything under proto/ or core/.

Context: Read docs/adr/0027-monitoring-and-topology.md, docs/plans/iteration-14.md (PR 7 row, exit criteria, budgets) and proto/queravue/v1/monitor.proto (generated Dart in app/lib/core_client/gen/queravue/v1/monitor.*). Read app/lib/core_client/core_connection.dart (monitorService). Look at app/lib/features/transfer for the repository/controller/fake pattern and at app/lib/features/keyvalue for a server-stream subscription that ends when its tab closes. The core MonitorService is a stub until PR 4 (metrics, activity) and PR 5 (slow queries, topology); build against a fake repository.

Task: implement PR 7 on a new branch `iteration-14-pr7-monitor-ui` from the latest origin/main.
1. app/lib/features/monitor: a repository over MonitorService and controllers for metrics (one WatchMetrics stream per open tab, cancelled when the tab closes or the connection drops), activity, slow queries and topology. Add a monitoring tab kind opened from the connection's context menu and the command palette.
2. Dashboard:
   - Metric tiles grouped by MetricGroup and formatted by MetricUnit, with no per-engine layout.
   - A sparkline per tile, drawn with CustomPainter (no chart dependency), filled from the backfill first.
   - Keep only the visible window of samples (at most 15 minutes).
   - Unset values show as gaps, never zero.
   - In-band errors appear as a banner on the affected group; PERMISSION and UNAVAILABLE show their hint.
3. Activity: a virtualized table, refreshed every 2 s while visible, with "include idle". Cancel and terminate need confirmation and pass confirmed.
4. Slow queries:
   - Source banners from GetSlowQuerySources, showing each hint and, for UNAVAILABLE on a connection not flagged production, the enable command.
   - A sortable table (total time, mean time, calls) with a limit.
   - "Explain" on a row opens the plan view. If PR 6 has not merged, open the editor with the text through one explain callback that PR 6 later points at the plan view.
5. Topology view: groups (replica sets, shards, config, routers, sentinels) with their members' roles, state, health, lag and the current member, plus the read preference. Poll GetTopology every 5 s while the view is open, and highlight a primary that changed.
6. Gate on capabilities: monitor for the dashboard and activity, slow_queries for slow queries, topology for the topology view.
7. Tests:
   - Controller tests with a fake repository: backfill then samples, unset values, stream end on tab close, polling, confirmations.
   - Widget tests and goldens for tiles and sparklines, the slow-query table with banners, and a replica set and sharded topology.
   - A 10-minute open dashboard test (opt-in) asserting the app RSS peak ≤ baseline + 30 MiB with the method from docs/perf/iteration-12-app-idle.md.

Done when: `cd app && flutter analyze && flutter test` are green and a PR titled "Iteration 14 PR 7: monitoring tab and topology view" is open against main, noting which parts ran against a real core.
```

## Batch 2 prompts (after batch 1)

**Base:** `main` at `71be9c8`. Batch 1 is merged:
- PR 1: explain core with Postgres, CockroachDB and SQLite (`core/internal/explain`).
- PR 4: monitoring core with metrics and activity (`core/internal/monitor`).
- PR 5a: dev fixtures (`postgres-replica`, `mongo-rs3`, `mongo-sharded`, and `make db-*-up` targets).
- PR 6: plan view (`app/lib/features/explain`).
- PR 7: monitoring tab and topology view (`app/lib/features/monitor`).

What batch 1 left open:
- `GetSlowQuerySources`, `ListSlowQueries` and `GetTopology` are still `UNIMPLEMENTED`.
- The app's Mongo explain entry points have no core explainer behind them.
- "Explain" on a slow query opens the plan view since PR 6b (`routeSlowQueryExplain` in `app/lib/features/monitor/application/slow_query_explain.dart`). Normalised SQL text with placeholders still opens the editor, because `GetExplainOptions` has no generic-plan flag. Mongo entries are read as the profiler `command` document as JSON (`{"find":"c",...}`).
- Saving a plan as `*.plan.json` was deferred.

| Job | PR | Area | Depends on | Can run now |
|---|---|---|---|---|
| X2 | 2 | `engine/{mysql,mssql,mongo}` explain files, `core/internal/explain` only where shared parsing is needed | X1 ✅ | yes |
| W2 | 5 | `core/internal/monitor`, `core/internal/api/monitor_service.go`, `engine/{postgres,mysql,mssql,mongo,redis}` slow-query and topology files | W1 ✅, F1 ✅ | yes |
| A3 | 6b | `app/lib/features/monitor/application/monitor_actions.dart`, `app/lib/features/explain/` | PR 6 ✅, PR 7 ✅; Mongo rows need X2 for real plans | yes |
| X3 | 3 | `engine/{duckdb,clickhouse,oracle}` explain files (stretch, not gated) | X1 ✅ | yes |
| C1 | 8 | `dev/workload/` (new), e2e tests, docs, perf, ROADMAP | X2, W2, A3 merged | no |

**Shared files:**
- X2 and W2 both work in the MySQL, SQL Server and Mongo packages. Put the code in new files: `explain*.go` for X2, `slowquery*.go` and `topology*.go` for W2. Append capabilities at the end of the descriptor lists (`CapExplain` for X2; `CapSlowQueries` and `CapTopology` for W2). Neither job reorders a list or changes the other's files. Whichever merges second rebases.
- X2 and X3 may both need a shared helper in `core/internal/explain`. Add new files there and do not change the signatures of `Analyze`, `Derive`, `ToProto` or `BuildTree`.
- W2 owns `core/internal/api/monitor_service.go` and `core/internal/monitor` in this batch.
- A3 is the only app job in this batch. No job changes anything under `proto/`, `core/internal/engine/explain.go` or `core/internal/engine/monitor.go`; a contract change goes in a separate PR.

### Prompt X2 — PR 2: explainers for the MySQL family, SQL Server and Mongo

```text
Repository: Queravue (Flutter desktop UI in app/, Go core in core/, gRPC contract in proto/). Read AGENTS.md and CLAUDE.md first and follow them: names over comments, ctx first, wrapped errors, table-driven tests, no new dependencies without a reason in the PR. Do NOT change anything under proto/, core/internal/engine/explain.go or core/internal/engine/monitor.go.

Context: Iteration 14 PR 1 built the shared explain layer and the Postgres, CockroachDB and SQLite explainers. Read:
- docs/adr/0026-explain-plans.md (§2 to §5);
- docs/plans/iteration-14.md (PR 2 row, Testing, Risks, the batch 2 "Shared files");
- core/internal/engine/explain.go;
- core/internal/explain (Analyze, Derive, BuildTree, AssignIDs, classify.go with IsMongoExplainCommand);
- core/internal/api/explain_service.go;
- core/internal/engine/postgres/explain.go, explain_json.go and explain_golden_test.go, the pattern to copy;
- the mysql, mssql and mongo engine packages.
The mongo-sharded and mongo-rs3 fixtures come up with `make db-mongo-sharded-up` and `make db-mongo-rs3-up`.

Task: implement PR 2 on a new branch `iteration-14-pr2-explainers` from the latest origin/main.
1. MySQL family, in new explain files in core/internal/engine/mysql, declaring CapExplain on each variant that passes:
   - MySQL 8.4: EXPLAIN FORMAT=JSON for ESTIMATE. For ANALYZE, use EXPLAIN ANALYZE FORMAT=JSON with explain_json_format_version=2 where the server accepts it, else the EXPLAIN ANALYZE tree text through explain.BuildTree. Record which one 8.4 uses in docs/engines/mysql.md.
   - MariaDB 11.4: EXPLAIN FORMAT=JSON, and ANALYZE FORMAT=JSON for ANALYZE.
   - TiDB 8.5: EXPLAIN FORMAT='tidb_json', and EXPLAIN ANALYZE.
   - Writes in ANALYZE run inside START TRANSACTION … ROLLBACK on InnoDB, with a warning. Report AnalyzeWrites accordingly. Refuse where the engine cannot roll back, as ADR 0026 §5 says.
2. SQL Server, in new explain files in core/internal/engine/mssql:
   - SET SHOWPLAN_XML ON for ESTIMATE and SET STATISTICS XML ON for ANALYZE, on the session's connection inside the statement slot. Always turn the setting off again, also on error and cancel.
   - Parse showplan XML (RelOp tree, PhysicalOp/LogicalOp, EstimateRows, EstimatedTotalSubtreeCost, RunTimeInformation actual rows, loops and elapsed time) into the shared tree.
   - Missing-index hints become details on the root.
   - Writes in ANALYZE run inside BEGIN TRAN … ROLLBACK.
3. Mongo, in new explain files in core/internal/engine/mongo:
   - The explain command for find, aggregate, count, distinct, update and delete, with queryPlanner for ESTIMATE and executionStats for ANALYZE. Offer allPlansExecution as a detail if cheap.
   - Map stages (COLLSCAN, IXSCAN, FETCH, SORT, SORT_KEY_GENERATOR, PROJECTION_*, LIMIT, SKIP, $lookup, $group, EQ_LOOKUP, and SBE stages where present) to PlanOperation. keysExamined, docsExamined and nReturned go into io and details.
   - Fill rejected plans.
   - On mongos, fill Plan.Shards from queryPlanner.winningPlan.shards and executionStats.executionStages.shards, with the merge stage as the root.
   - Update and delete explain do not write, so they need no confirmation (ADR 0026 §5). Make sure the API layer agrees.
   - DocumentDB: accept what the server returns, and map a rejected explain to UNSUPPORTED. Record the result in docs/engines/documentdb.md.
4. Findings must work for these engines: FULL_SCAN_LARGE on COLLSCAN and on full table scans, SORT_SPILL on a blocking in-memory SORT over many documents (usedDisk where reported), and NO_INDEX_FOR_FILTER from the filter columns. Add the parsing of filter columns in a new file in core/internal/explain if the existing FilterColumns does not cover MySQL, SQL Server or Mongo filter shapes.
5. Tests:
   - Goldens per engine and server version in each package's testdata/explain/. Capture them against the docker images, then parse into the tree and compare as JSON with -update.
   - Integration tests (//go:build integration): ESTIMATE and ANALYZE on MySQL, MariaDB, TiDB, SQL Server and Mongo; ANALYZE of UPDATE and DELETE leaves the data unchanged on MySQL and SQL Server; a COLLSCAN with an in-memory sort on Mongo is flagged; and a sharded find on mongo-sharded returns both shards.

Done when: `cd core && go build ./... && go vet ./... && go test ./... && golangci-lint run` and the integration tests above are green, and a PR titled "Iteration 14 PR 2: explainers for MySQL, SQL Server and Mongo" is open against main.
```

### Prompt W2 — PR 5: slow queries and topology

```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Do NOT change anything under proto/, core/internal/engine/explain.go or core/internal/engine/monitor.go.

Context: Iteration 14 PR 4 built the monitoring connection, the sampler and the metric and activity RPCs. Read:
- docs/adr/0027-monitoring-and-topology.md (§2, §5 to §9);
- docs/plans/iteration-14.md (PR 5 row, exit criteria, Dev fixtures, the batch 2 "Shared files");
- proto/queravue/v1/monitor.proto (GetSlowQuerySources, ListSlowQueries, GetTopology and their messages);
- core/internal/engine/monitor.go (SlowQueryLister, TopologyInspector and their types);
- core/internal/monitor (Manager and the dedicated connection);
- core/internal/api/monitor_service.go (the three RPCs are still UNIMPLEMENTED);
- the monitor.go files in the postgres, mysql, mssql, mongo and redis engine packages;
- core/internal/engine/redis/topology.go (existing Cluster and Sentinel discovery);
- docs/testing.md ("Docker Compose profiles").
The fixtures come up with `make db-postgres-replica-up`, `make db-mongo-rs3-up`, `make db-mongo-sharded-up` and `make db-redis-cluster-up`.

Task: implement PR 5 on a new branch `iteration-14-pr5-slow-queries-topology` from the latest origin/main.
1. Slow queries (CapSlowQueries), in new slowquery files per engine. Read them on the dedicated monitoring connection, or a short-lived one when no watch is open, as for activity (ADR 0027 §2):
   - PostgreSQL: pg_stat_statements (queryid as the fingerprint, calls, total, mean and max exec time, rows), plus RUNNING entries from pg_stat_activity over a threshold (default 1 s). If the extension is missing or not preloaded, report UNAVAILABLE with the exact setting and CREATE EXTENSION command. If the user lacks pg_read_all_stats and text is hidden, report PERMISSION.
   - MySQL family: performance_schema.events_statements_summary_by_digest, with DIGEST_TEXT, timers converted from picoseconds, and the sample from QUERY_SAMPLE_TEXT where present. MariaDB without performance_schema reports UNAVAILABLE.
   - SQL Server: sys.dm_exec_query_stats with sys.dm_exec_sql_text (query_hash as the fingerprint), and Query Store when it is enabled. Without VIEW SERVER STATE, report PERMISSION.
   - Mongo: system.profile per database (PROFILER) when profiling is on, otherwise UNAVAILABLE with the `db.setProfilingLevel(1, { slowms: 100 })` hint; plus RUNNING entries from $currentOp. Group profiler entries by queryHash (or planCacheShapeHash on 8.0) for the fingerprint, and set collection.
   - Redis and Valkey: SLOWLOG GET (SLOWLOG source); each entry is its own row.
   - Apply sort, limit (default 50, max 500), database and sources in core. Never log query text.
2. Topology (CapTopology), in new topology files per engine. GetTopology reads it fresh on each call:
   - Mongo: on a replica set, use hello, replSetGetStatus and replSetGetConfig (roles including ARBITER, HIDDEN and DELAYED; state, health, lag from optimes, sync source, priority, votes, uptime, is_current). On mongos, use listShards, config.mongos, the config server replica set, balancerStatus, and chunk counts per shard per sharded collection, capped and taken from config.chunks. read_preference comes from the connection's read_preference parameter.
   - Redis: CLUSTER SHARDS (fall back to CLUSTER NODES) with slot ranges as details; INFO replication for primary and replica; Sentinel masters and replicas, reusing the discovery in topology.go.
   - PostgreSQL: pg_stat_replication on a primary and pg_stat_wal_receiver on a replica (PRIMARY_REPLICA kind; lag from replay_lag). A server with neither is STANDALONE.
   - MySQL family: SHOW REPLICAS and SHOW REPLICA STATUS where permitted. There is no fixture, so test against captured output.
   - SQL Server: STANDALONE only. Availability Groups are out of scope.
3. MonitorService: implement GetSlowQuerySources, ListSlowQueries and GetTopology. Use NOT_FOUND for an unknown session and FAILED_PRECONDITION without slow_queries or topology. Return grants and settings in-band through MonitorError.hint.
4. Tests:
   - Unit tests for each source against captured output: units, grouping, unset values, sort and limit, and the UNAVAILABLE and PERMISSION paths.
   - Unit tests for topology parsing of captured replSetGetStatus, mongos, CLUSTER SHARDS, Sentinel and pg_stat_replication output.
   - Integration tests (//go:build integration):
     - slow queries on Postgres (pg_stat_statements is preloaded by the fixture), MySQL, SQL Server, Mongo with the profiler turned on in test setup, and Redis;
     - topology on postgres-replica, mongo-rs3, mongo-sharded and redis-cluster;
     - a step-down test on mongo-rs3 that sees a new primary within 10 s.

Done when: core build, vet, tests and lint are green, the integration tests above pass on the fixtures, and a PR titled "Iteration 14 PR 5: slow queries and topology" is open against main.
```

### Prompt A3 — PR 6b: explain from slow queries, plan files

```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Follow these rules from them:
- Riverpod plain Notifiers and feature-first folders.
- No business logic in widgets.
- Keyboard-first.
- Gate on capabilities; no engine ids in Dart.
- Goldens for key widgets.
Do NOT change anything under proto/ or core/.

Context: The plan view (PR 6) and the monitoring tab (PR 7) are merged, but "Explain" on a slow query still only opens the editor or shell with the text. Read:
- docs/plans/iteration-14.md (exit criteria, open question 1);
- docs/adr/0011-workspace-saved-queries.md;
- app/lib/features/monitor/application/monitor_actions.dart (explainSlowQueryProvider and defaultExplainSlowQuery);
- app/lib/features/monitor/domain (SlowQueryEntry: text, sample, database, collection, source);
- app/lib/features/explain/application/explain_actions.dart (openExplain, connectionCanExplainProvider);
- app/lib/features/explain/domain/mongo_explain_target.dart;
- app/lib/features/workspace, for saving files.

Task: implement PR 6b on a new branch `iteration-14-pr6b-explain-from-monitor` from the latest origin/main.
1. Point explainSlowQueryProvider at the plan view.
   - A SQL slow query with a sample is explained as is.
   - A SQL slow query without a sample (normalised text with placeholders) shows a short notice. On connections whose explain options allow it, it explains the normalised text. Otherwise it opens the editor with the text so the user can fill in values. Decide from GetExplainOptions and the text, never from an engine id.
   - A Mongo slow query becomes a MongoExplainTarget (database, collection, command and body from the profiler or currentOp entry).
   - Without the explain capability, keep today's fallback to the editor or shell.
   - Remove the "PR 6 overrides" comment.
2. Save and open plans as workspace files (`*.plan.json`, ADR 0011): save the proto Plan as JSON with the target and mode, open one into a read-only plan tab, and add palette entries "Save plan…" and "Open plan…". If this grows past a small PR, leave it out and say so.
3. Tests:
   - Controller and action tests with fake repositories for each slow-query shape (SQL with and without a sample, Mongo profiler entry, no capability).
   - A widget test that Explain on a slow-query row opens a plan tab.
   - A round-trip test for the plan file.

Done when: `cd app && flutter analyze && flutter test` are green and a PR titled "Iteration 14 PR 6b: explain from slow queries and plan files" is open against main.
```

### Prompt X3 — PR 3 (stretch): explainers for DuckDB, ClickHouse and Oracle

```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Do NOT change anything under proto/, core/internal/engine/explain.go or core/internal/engine/monitor.go. This PR is a stretch goal and does not gate iteration 14.

Context: Read docs/adr/0026-explain-plans.md (§4 table, last row), docs/adr/0019-duckdb-cgo.md (build tag, cgo CI job), core/internal/explain, core/internal/engine/postgres/explain.go and explain_golden_test.go (the pattern), and the duckdb, clickhouse and oracle engine packages with their docs/engines notes.

Task: implement PR 3 on a new branch `iteration-14-pr3-more-explainers` from the latest origin/main.
1. DuckDB (behind the duckdb build tag): EXPLAIN (FORMAT JSON) for ESTIMATE and EXPLAIN ANALYZE (FORMAT JSON) for ANALYZE. Writes in ANALYZE run inside a transaction that is rolled back.
2. ClickHouse: EXPLAIN json = 1, indexes = 1 for ESTIMATE only. ClickHouse has no rollback, so ANALYZE is not offered.
3. Oracle: EXPLAIN PLAN SET STATEMENT_ID … FOR …, then read PLAN_TABLE (or DBMS_XPLAN.DISPLAY with format 'ALL') into the tree, for ESTIMATE only. Clean up the statement's PLAN_TABLE rows afterwards.
4. Each engine declares CapExplain, appended at the end of its descriptor list, and gets goldens in testdata/explain/ captured from the dev images. Integration tests run where the image allows it: DuckDB in the cgo job, ClickHouse and Oracle in docker.

Done when: core build, vet, tests and lint are green (and the duckdb-tagged build and tests via `make core-duckdb test-core-duckdb`), and a PR titled "Iteration 14 PR 3: explainers for DuckDB, ClickHouse and Oracle" is open against main.
```

### Prompt C1 — PR 8: workload, exit test and close-out (start after X2, W2 and A3 merge)

```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Do NOT change anything under proto/.

Context: This PR closes iteration 14. Read:
- docs/plans/iteration-14.md (Goal and exit criteria, PR 8 row, Testing, Measurements);
- docs/adr/0026-explain-plans.md and docs/adr/0027-monitoring-and-topology.md;
- docs/perf/iteration-14.md (Lane W is recorded);
- docs/testing.md;
- app/integration_test/explain_test.go and the e2e Makefile targets;
- dev/perf-release-monitor.sh (`make perf-monitor-release`);
- the iteration 13 close-out (commit a4495c3) for the shape of a close-out PR.

Task: implement PR 8 on a new branch `iteration-14-pr8-closeout` from the latest origin/main.
1. Workload runner in dev/workload/ (Go, run with `make workload ENGINE=…`). It runs a fixed mix of cheap queries plus three planted slow ones per engine: a full scan filtered on a column without an index, a join without a usable index, and a sort that cannot use an index (for Mongo, a COLLSCAN with an in-memory SORT).
   - Engines: Postgres, MySQL, SQL Server and Mongo.
   - Build a table of about 2M rows with generate_series or the mock data generator, so the scans are slow for real.
   - Turn on the Mongo profiler in setup.
   - Stop cleanly on Ctrl-C.
2. Exit e2e (integration_test, macOS job):
   - Postgres: start the workload, open the monitoring tab, read the top 5 slow queries by total time, and assert all three planted queries are listed within 60 s.
   - For each planted query, click Explain and assert the plan marks the culprit node as HOTTEST_NODE and carries the expected finding (FULL_SCAN_LARGE or NO_INDEX_FOR_FILTER, nested loop over a scan, SORT_SPILL).
   - Run the same test on Mongo when the docker DBs are available.
   - Add a core integration test with the same assertions on MySQL and SQL Server.
3. Measurements in docs/perf/iteration-14.md:
   - Explain time for a 50-join Postgres query.
   - Frame times while panning a 500-node plan graph.
   - Sampling round trips and server time per tick per engine, and core CPU at the 2 s and 1 s intervals.
   - The app 10-minute dashboard run against a real core (`make perf-monitor-release`, gate: app RSS peak ≤ baseline + 30 MiB).
   - Time from rs.stepDown() to the new primary in the view.
   - Time from workload start to all planted queries in the top 5.
4. Docs:
   - docs/explain.md and docs/monitoring.md (behaviour, sources, grants, safety);
   - engine notes in docs/engines/ for grants and quirks found in PRs 1 to 5;
   - ADRs 0026 and 0027 set to Accepted, with any changes made during implementation;
   - the ROADMAP It. 14 entry marked done, with a status paragraph and "Known gaps (carry forward)";
   - the plan status set to done.

Done when: core and app builds, lint and tests are green, the exit e2e passes on Postgres (and Mongo if available), the measurements are recorded, and a PR titled "Iteration 14 PR 8: workload, exit test and close-out" is open against main.
```
