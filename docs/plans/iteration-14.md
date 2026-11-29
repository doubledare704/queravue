# Iteration 14 plan — Profiler, monitoring, clusters

**Status:** In progress · 2026-11-29 · Protocol version 14 · Iteration 13 is done (PRs #81 to #93); PR 0 (ADRs 0026 and 0027, contract) in review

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
| 5 | W | Slow-query listers (`pg_stat_statements`, digest summary, `dm_exec_query_stats`, profiler, `SLOWLOG`) with source availability; topology for Mongo replica set and sharded cluster, Redis Cluster and Sentinel, Postgres and MySQL replication; dev fixtures (below) | integration on each fixture; a step-down test sees the new primary; unavailable sources report how to enable them |
| 6 | A | Plan view: tree with cost and time bars, a graph mode on the diagram canvas, node details, findings highlighted, raw tab, estimate vs analyse toggle with confirmation; entry points from the SQL editor, Mongo shell and filter bar, pipeline builder, SQL mode for Mongo (explain the generated MQL), history and slow queries; palette entries and shortcuts | widget tests and goldens for the tree, graph and details; e2e explain on SQLite and Postgres |
| 7 | A | Monitoring tab: metric tiles and sparklines by group (`CustomPainter`, no chart dependency), activity list with cancel, slow-queries table with source banners and "Explain"; topology view (members by group, roles, lag, current member, polling) | widget tests and goldens; 10-minute open dashboard with flat app memory |
| 8 | — | Workload runner in `dev/workload/` with planted slow queries; e2e "find and explain the slowest queries" on Postgres and Mongo; integration version on MySQL and SQL Server; docs (`docs/explain.md`, `docs/monitoring.md`, engine notes for grants and quirks), `docs/perf/iteration-14.md`, ROADMAP status and known gaps, ADR status | exit criteria above recorded and green |

Order: PR 1 and PR 4 start as soon as PR 0 merges. PR 2 follows PR 1's tree helpers. PR 5 follows PR 4's monitor connection. PR 6 and PR 7 start on fakes and finish against PR 1/2 and PR 4/5. PR 8 needs PR 2, 5, 6 and 7.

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

## Batch prompts
Written after PR 0 merges, as in iteration 13, with jobs X1 (PR 1), W1 (PR 4), A1 (PR 6) and A2 (PR 7) in batch 1, and PR 2, PR 5 and PR 8 in batch 2.
