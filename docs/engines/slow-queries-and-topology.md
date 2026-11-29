# Slow queries and topology (Iteration 14, PR 5)

Decisions are in ADR 0027. This page records what each engine reads and how it maps onto the contract.

## Slow query sources
| Engine | Source (kind) | Fingerprint | Text and sample | Unavailable / permission |
|---|---|---|---|---|
| PostgreSQL | `pg_stat_statements` (STATEMENT_SUMMARY) | `queryid` | `text` is the normalised statement; no sample | missing view: `CREATE EXTENSION pg_stat_statements;`; not preloaded: `shared_preload_libraries` hint; hidden text: `pg_read_all_stats` |
| PostgreSQL | `pg_stat_activity` over 1 s (RUNNING) | `query_id` when computed | `text` and `sample` are the running statement | `pg_read_all_stats` |
| MySQL, MariaDB | `performance_schema` digest summary (STATEMENT_SUMMARY) | `DIGEST` | `DIGEST_TEXT`; sample from `QUERY_SAMPLE_TEXT` where the column exists | `performance_schema=OFF` or table missing: UNAVAILABLE; no `SELECT`: PERMISSION |
| SQL Server | `sys.dm_exec_query_stats` and Query Store (STATEMENT_SUMMARY) | `query_hash` | statement text is both `text` and `sample`; `details.source` says which source | Query Store off: `ALTER DATABASE CURRENT SET QUERY_STORE = ON;`; no `VIEW SERVER STATE`: PERMISSION |
| MongoDB | `system.profile` per database (PROFILER) | `queryHash`, else `planCacheShapeHash`, else `queryShapeHash`, else a hash of op and namespace | `text` is `<op> <ns>`; `sample` is the command of the slowest entry as relaxed extended JSON | all profilers at level 0: `db.setProfilingLevel(1, { slowms: 100 })` |
| MongoDB | `$currentOp` over 1 s (RUNNING) | `opid` | same shape as the profiler | `clusterMonitor (inprog)` |
| Redis, Valkey | `SLOWLOG GET` (SLOWLOG) | one row per entry: the entry id, prefixed by the node address on a cluster | arguments joined by spaces | `slowlog-log-slower-than` below 0: `CONFIG SET slowlog-log-slower-than 10000`; no ACL: `+slowlog\|get` |

A request reads every requested source and fails only when none could be read; the error then joins the reasons. Sorting, the limit (default 50, at most 500) and the database filter are applied in `MonitorService`. Rows with no database are kept when a database filter is set.

TiDB and CockroachDB do not declare `CapSlowQueries` or `CapTopology`.

## Topology
| Engine | Kind | Source |
|---|---|---|
| MongoDB replica set | REPLICA_SET | `hello`, `replSetGetStatus`, `replSetGetConfig`; roles ARBITER, PRIMARY, DELAYED (`secondaryDelaySecs` > 0), HIDDEN, SECONDARY; lag is the primary's optime minus the member's |
| MongoDB mongos | SHARDED | `listShards`, `config.mongos`, config server set from `getCmdLineOpts`, `balancerStatus`, chunk counts per shard and namespace from `config.chunks` (at most 50 collections, 20 detail rows per shard). Shard members have no role: mongos does not report it |
| MongoDB single server | STANDALONE | `hello` without `setName` |
| Redis Cluster | REDIS_CLUSTER | `CLUSTER SHARDS`, else `CLUSTER NODES`; slot ranges in the group details |
| Redis Sentinel | SENTINEL | `SENTINEL master`, `replicas`, `sentinels` through the first reachable sentinel |
| Redis, Valkey | PRIMARY_REPLICA or STANDALONE | `INFO replication` |
| PostgreSQL | PRIMARY_REPLICA or STANDALONE | `pg_stat_replication` on a primary, `pg_stat_wal_receiver` on a standby |
| MySQL, MariaDB | PRIMARY_REPLICA or STANDALONE | `SHOW REPLICAS` (`SHOW SLAVE HOSTS`) and `SHOW REPLICA STATUS` (`SHOW SLAVE STATUS`); tested on captured output only |
| SQL Server | STANDALONE | server name and version |

`read_preference` is the connection's setting. A missing grant on a topology source is returned as an error, not a partial topology.
