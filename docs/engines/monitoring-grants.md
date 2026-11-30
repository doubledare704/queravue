# Monitoring and explain: grants and quirks

What a user needs to see metrics, activity, slow queries and topology, and what was found while building them (Iteration 14). A missing grant is a `PERMISSION` error that names the grant; a source that is off is `UNAVAILABLE` with the command to fix it. The dev databases get these grants from `dev/seed/`.

| Engine | Needs | Notes |
|---|---|---|
| PostgreSQL | `pg_read_all_stats` for other sessions' statements and `pg_stat_statements`; the extension in `shared_preload_libraries` and `CREATE EXTENSION pg_stat_statements` | `pg_stat_statements` keeps normalised text only (`$1`), no sample. Explain of such a row opens the editor. The dev compose file preloads the extension and sets `pg_stat_statements.track=all`. |
| MySQL | `PROCESS` (without it `SHOW PROCESSLIST` silently shows only the user's own threads), `SELECT` on `performance_schema`, `REPLICATION CLIENT` for replica status | Digest rows carry `QUERY_SAMPLE_TEXT`, so Explain works on literals. The dev `queravue` user lacks `REPLICATION CLIENT`, so MySQL topology is tested on captured output only. |
| MariaDB | as MySQL | The dev image runs with `performance_schema=OFF`: the digest source reports `UNAVAILABLE`. |
| TiDB, CockroachDB | metrics and explain only | Neither declares `slow_queries` or `topology`. CockroachDB's compatibility views returned no rows on 25.4, so its monitoring is not declared either. |
| SQL Server | `VIEW SERVER STATE`; `SHOWPLAN` for explain; Query Store on for its source (`ALTER DATABASE CURRENT SET QUERY_STORE = ON`) | SQL Server auto-parameterises simple statements, so a literal comes back as `@1` and the text cannot be explained. Use a non-constant expression or a prepared form when planting queries. `dm_exec_query_stats` and Query Store list the same statement twice, once per source (`details.source` tells them apart). The plan cache and Query Store keep history across runs: clear both before measuring (`DBCC FREEPROCCACHE`, `ALTER DATABASE … SET QUERY_STORE CLEAR`). In an analysed sort the hottest node is the `Parallelism (Gather Streams)` above the sort, not the sort. |
| MongoDB | `clusterMonitor` (`serverStatus`, `replSetGetStatus`, `inprog`), `listDatabases`, `dbAdmin` to read the profiler level | The profiler is per database and off by default; the source offers `db.setProfilingLevel(1, { slowms: 100 })`. Through a router the profiler is unavailable and the hint says to connect to a shard member. An unindexed `$lookup` gets `HOTTEST_NODE` on its inner scan but no `NO_INDEX_FOR_FILTER`. |
| Redis, Valkey | ACL `+info`, `+client|list`, `+slowlog|get`, `+cluster|shards` | `SLOWLOG` needs `slowlog-log-slower-than` of 0 or more. On a cluster every master is read. |

## Dev fixtures
`make db-postgres-replica-up`, `make db-mongo-rs3-up`, `make db-mongo-sharded-up` and `make db-redis-cluster-up` start the replication and cluster fixtures. The slow-query workload is `make workload ENGINE=…` ([monitoring.md](../monitoring.md#try-it-with-a-workload)).
