# Workload runner

Fills a docker database with a 2,000,000-row `events` table and runs a fixed mix of cheap queries plus three planted slow ones, so the monitor tab has something to find and the plan view something to explain.

```bash
make db-up
make workload ENGINE=postgres   # or mysql, mssql, mongo; Ctrl-C stops it
```

Flags (after `go run . --`): `-setup-only` builds the data and resets statistics, `-once` runs each planted query once, `-reset-stats=false` keeps the server's statistics, `-rows N` changes the table size.

## What it plants
`planted.json` holds the statements. The exit tests read the same file, so a change here changes what they look for.

| Name | PostgreSQL / MySQL / SQL Server | Mongo |
|---|---|---|
| `scan` | count over `workload_events` filtered on `payload`, which has no index | `find` on `payload` (COLLSCAN) |
| `join` | `workload_regions` (20 rows) joined to `workload_events` with `user_id < r.id`, which no index serves (a nested loop over a scan) | `$lookup` from `regions` into `events.user_id`, no index |
| `sort` | all rows of `workload_events` ordered by `payload` | `find` sorted by `payload` without a limit (COLLSCAN plus in-memory SORT) |

PostgreSQL and SQL Server use constant-free filters (`current_user`, `SYSTEM_USER`) on purpose: `pg_stat_statements` keeps no sample text and SQL Server parameterises literals, so a literal would leave the app with only `$1` or `@1` to explain.

## Setup
- Tables are rebuilt only when the row count differs, so a second run starts in seconds.
- Statistics are reset at start so the top 5 holds only this run: `pg_stat_statements_reset()`, `TRUNCATE` of the MySQL digest table, `DBCC FREEPROCCACHE` plus a Query Store clear on SQL Server, and a fresh `system.profile` on Mongo.
- Mongo gets `db.setProfilingLevel(1, { slowms: 100 })` on the `workload` database.
- Connections use the same environment variables as the integration tests (`PG_*`, `MYSQL_*` with the root password, `MSSQL_SA_PASSWORD`, `MONGO_*`). SQL Server uses the `queravue` database.
