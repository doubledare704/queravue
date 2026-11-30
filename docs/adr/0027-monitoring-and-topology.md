# ADR 0027 — Server monitoring, slow queries and cluster topology

**Status:** Accepted · 2026-11-30 (proposed 2026-11-29)

## Context
Iteration 14 adds a server monitoring dashboard (connections, throughput, slow queries, cache hit ratio) and a topology view for replica sets and sharded clusters. Sources differ by engine. Many of them need grants or extensions that managed servers often leave off. Monitoring must not wait behind a long user query, and it must stay within the PRD memory budgets while a dashboard is open for a long time. Related: ADR 0003 (capabilities), ADR 0006 (sessions), ADR 0012 §3 (`StatEntry`, unknown is unset), ADR 0018 (shared SSH tunnel), ADR 0020 (Redis topology), ADR 0026 (explain).

## Decision

### 1. Four interfaces instead of one large `Monitor`
- `CapMonitor = "monitor"`: `engine.Monitor{ MetricCatalog(); SampleMetrics(ctx); ListActivity(ctx, includeIdle) }`.
- `CapSlowQueries = "slow_queries"`: `engine.SlowQueryLister{ SlowQuerySources(ctx); ListSlowQueries(ctx, req) }`.
- `CapTopology = "topology"`: `engine.TopologyInspector{ Topology(ctx) }`.
- Engines that can stop a running query also implement `engine.ActivityKiller{ CancelActivity(ctx, id, terminate) }`. It has no capability name of its own; the API layer checks for it with `engine.As`, as it does for `IndexWriter` (ADR 0012 §1).

### 2. Monitoring has its own connection
Statements on a session run one at a time (ADR 0006), and a pgx or SQL Server connection that is serving another request answers "conn busy".
- Each session with an open watch gets one extra `Conn`, opened from the session's saved configuration through the same `Opener`. It shares the session's SSH tunnel (ADR 0018).
- Activity reads and cancellation use that connection while a watch is open. They open a short-lived dedicated connection when called on their own. The metric catalog is static metadata and can be read without a server round trip.
- Where the engine supports an application name, the connection is named `queravue-monitor`, and `ListActivity` hides it.
- It closes when the last watch on the session ends or the session closes. It never runs user statements.
- SQLite and DuckDB do not declare these capabilities.

### 3. Metric model
- `MetricDescriptor` has:
  - a stable key and a label;
  - a unit: `COUNT`, `PER_SECOND`, `BYTES`, `PERCENT`, `MILLISECONDS` or `SECONDS`;
  - a kind: `GAUGE`, or `COUNTER`, which core turns into a rate;
  - a group: `CONNECTIONS`, `THROUGHPUT`, `CACHE`, `MEMORY`, `REPLICATION`, `STORAGE`, `LOCKS` or `OTHER`.
- Keys are shared across engines where the meaning matches: `connections.active`, `connections.open`, `connections.max`, `throughput.queries_per_sec`, `throughput.commits_per_sec`, `throughput.ops_per_sec`, `cache.hit_ratio`, `memory.used_bytes`, `replication.lag_seconds`.
- Any other metric uses an engine-prefixed key and is rendered from its descriptor. The UI lays metrics out by group and unit, never by engine.
- Core computes rates over the last interval. A counter reset, such as a server restart, shows as a gap, never as a negative rate. Unknown values are unset, never zero.

### 4. Watching
- `WatchMetrics` is a server stream. Core samples every interval: 2 s by default, never less than 1 s.
- The first watch sets the interval for the shared sampler. Later watches receive the effective interval in their backfill.
- Each source is read in one round trip where the server allows it (`serverStatus`, `INFO`, or one `SELECT` over the statistics views).
- Core keeps a 15-minute ring buffer per watched session. The first message of a watch is a backfill, so a newly opened dashboard fills its charts at once. The UI keeps only the visible window.
- Nothing is persisted. History across restarts belongs to the task manager (iteration 15) and to dashboards (iteration 17).
- Closing the stream stops sampling.
- A failed sample is reported in-band, and sampling goes on with backoff. A partial sample reports the values that were read before the error event. A lost connection or tunnel ends the watch with `NETWORK`.

### 5. Sources per engine

| Engine | Metrics | Activity | Slow queries | Topology |
|---|---|---|---|---|
| PostgreSQL | `pg_stat_database`, `pg_stat_activity`, `pg_stat_io` (17) or `pg_stat_bgwriter`; hit ratio from `blks_hit` / `blks_read` | `pg_stat_activity` | `pg_stat_statements`, plus long-running `pg_stat_activity` rows | `pg_stat_replication` on a primary, `pg_stat_wal_receiver` on a replica |
| CockroachDB | subset of `crdb_internal.node_metrics` | `SHOW CLUSTER STATEMENTS` | `crdb_internal.statement_statistics` | `crdb_internal.gossip_nodes` (later) |
| MySQL, MariaDB, TiDB | `SHOW GLOBAL STATUS` | `performance_schema.processlist` or `SHOW PROCESSLIST` | `performance_schema.events_statements_summary_by_digest` | `SHOW REPLICAS`, `SHOW REPLICA STATUS` |
| SQL Server | `sys.dm_os_performance_counters` | `sys.dm_exec_requests`, `sys.dm_exec_sessions` | `sys.dm_exec_query_stats` with `sys.dm_exec_sql_text`; Query Store when enabled | Availability Groups are out of scope |
| MongoDB | `serverStatus` | `$currentOp` | the database profiler (`system.profile`), plus long-running `$currentOp` entries | `hello`, `replSetGetStatus`, `replSetGetConfig`; on mongos also `listShards`, `config.mongos`, `balancerStatus`, capped chunk counts |
| Redis, Valkey | `INFO` | `CLIENT LIST` | `SLOWLOG GET` | `INFO replication`, `CLUSTER SHARDS` or `CLUSTER NODES`, Sentinel `masters` and `replicas` |
| ClickHouse, Oracle | `system.metrics`, `system.events`; `v$sysstat` | `system.processes`; `v$session` | `system.query_log`; `v$sql` | — |

A source that exists but is off, such as a missing `pg_stat_statements` or a profiler at level 0, reports `UNAVAILABLE` with the setting that turns it on. A source the user may not read reports `PERMISSION` with the grant it needs, such as `pg_read_all_stats`, `clusterMonitor`, `PROCESS` or `VIEW SERVER STATE`. The rest of the dashboard keeps working.

### 6. Slow query model
A `SlowQuery` has:
- a fingerprint, the normalised text and, when the source keeps one, a sample text;
- calls, total, mean and maximum time, and rows;
- the database and the user;
- when it was first and last seen;
- its source: `STATEMENT_SUMMARY`, `PROFILER`, `SLOWLOG` or `RUNNING`.

Lists are sorted by total time by default and capped at 50 rows by default, 500 at most. Query text can contain literal row data, so it is shown to the user and never logged.

### 7. Write actions
- Cancelling or terminating another session's query always needs `confirmed=true`. This covers `pg_cancel_backend` and `pg_terminate_backend`, `KILL QUERY` and `KILL`, `KILL <spid>`, and `killOp`.
- Turning a source on (the MongoDB profiler at level 1, or creating `pg_stat_statements`) changes the server. The UI shows the exact command. On a connection not flagged production, it can also run that command, with `confirmed=true`. On a production connection it only shows the command.
- Resetting statistics is out of scope.

### 8. Topology model
- `Topology` has a kind (`STANDALONE`, `REPLICA_SET`, `SHARDED`, `PRIMARY_REPLICA`, `REDIS_CLUSTER`, `SENTINEL`) and groups. A group is a replica set, a shard, the config servers, the routers or a Redis shard, and it holds members.
- A member has:
  - an address, a role (`PRIMARY`, `SECONDARY`, `ARBITER`, `HIDDEN`, `DELAYED`, `ROUTER`, `CONFIG`, `REPLICA`, `SENTINEL`) and a state;
  - health and lag in seconds;
  - its sync source, priority and votes;
  - its version and uptime where known;
  - extra figures as `StatEntry` rows;
  - `is_current`, set for the member the session talks to.
- The read preference comes from the connection settings (`read_preference` on MongoDB). Changing it is a connection edit, not a topology action.
- The UI polls `GetTopology` every 5 s while the view is open. Topologies are small and failovers are rare, so no stream is needed.

### 9. Contract
`MonitorService` in `monitor.proto`:
- `ListMetrics` and `WatchMetrics` (a server stream);
- `ListActivity` and `CancelActivity`;
- `GetSlowQuerySources` and `ListSlowQueries`;
- `GetTopology`.

Failures are in-band `MonitorError`s: CONFIRMATION_REQUIRED, UNSUPPORTED, UNAVAILABLE, PERMISSION, NETWORK, TIMEOUT, CANCELED, SERVER. An unknown session is `NOT_FOUND`. A session without the capability a call needs gets `FAILED_PRECONDITION`.

## Deviations from the proposal
What shipped in iteration 14 differs from the text above in these ways. Behaviour is in [Monitoring](../monitoring.md); grants and quirks are in [engines/monitoring-grants.md](../engines/monitoring-grants.md).
- **TiDB and CockroachDB declare no `slow_queries` or `topology` (§5).** CockroachDB declares no monitoring at all: its compatibility views returned no rows on 25.4. ClickHouse and Oracle are not covered (they were stretch).
- **SQL Server topology is `STANDALONE`.** Availability Groups stay out of scope, as proposed.
- **MySQL topology is tested on captured output only.** The dev `queravue` user lacks `REPLICATION CLIENT`, so the integration test skips.
- **Mongo profiler through a router is unavailable (§5).** The source says to connect to a shard member.
- **Mongo slow queries have a sample, not normalised text.** `text` is `<op> <ns>` and `sample` is the slowest entry's command, so Explain from a profiler row always has something to run.
- **SQL Server lists a statement once per source.** `sys.dm_exec_query_stats` and Query Store both report it; `details.source` tells them apart.
- **Topology is polled every 5 s by the app, as proposed (§9).** After `rs.stepDown()` the view shows the new primary on the first poll after the election; see [perf/iteration-14.md](../perf/iteration-14.md).

## Consequences
- New `MonitorService` and capabilities `monitor`, `slow_queries` and `topology`; protocol version 14, shared with ADR 0026.
- A watch costs one extra server connection per session. On small servers or transaction-mode poolers that connection can fail. The watch reports it, and the session is unaffected.
- Server load is bounded: one round trip per source per tick, a 1 s floor, and sampling only while a watch is open.
- Metric meanings differ in detail between engines, even under shared keys. Descriptors carry the label, and the UI does not compare engines.
