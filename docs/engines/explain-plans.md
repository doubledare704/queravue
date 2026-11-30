# Explain plans

Design: ADR 0026. Code: `core/internal/explain` (engine-neutral), `core/internal/api/explain_service.go`, and `explain*.go` in `core/internal/engine/{postgres,sqlite,mysql,mssql,mongo,duckdb,clickhouse,oracle}`.

## Detail keys findings rely on
Explainers put these on `PlanNode.Details`; every other key is engine-specific and only shown.

| Key | Meaning | Used by |
|---|---|---|
| `schema` | schema of `Object` | stats and index lookups |
| `schema_unknown` | the schema could not be determined | skips stats and index lookups |
| `filter` | filter text of a scan | display |
| `filter_columns` | comma-separated columns the filter mentions (`explain.FilterColumns`, `FilterColumnsBracketed` for SQL Server, `MongoFilterColumns` for Mongo) | `NO_INDEX_FOR_FILTER` |
| `spilled_to_disk` | `true` or `false` for a sort | `SORT_SPILL` |

## Derived figures
- Self time is the node's total times its loops, minus its children's totals, never below zero. The share is the self time over the tree's summed self time.
- A tree without actual times is shared out by self cost (total cost minus children's) instead.
- A sort's row count for `SORT_SPILL` is per execution, not multiplied by loops.
- Misestimate factor is actual rows over estimated rows per loop, with both floored at one row. A node that never ran (zero loops) has none.
- A table row count of zero or less from `TableStats` counts as unknown, and `FULL_SCAN_LARGE` falls back to the scan's own estimate.

## PostgreSQL
- Estimate: `EXPLAIN (FORMAT JSON, VERBOSE)`. Analyze: `EXPLAIN (ANALYZE, VERBOSE, BUFFERS, FORMAT JSON)`. VERBOSE is added to ANALYZE so that scans carry their schema; without it PostgreSQL omits `Schema` and lookups would fall back to `public`.
- Analyze always runs in a transaction that is rolled back. Writes add a warning saying so. If the session already has an open transaction, analyse is refused (`UNSUPPORTED`) so the rollback cannot discard the user's changes; estimates are unaffected.
- Buffer counters become the `io` string (`shared hit 128; temp read 83 written 93`). Every other JSON key stays as a detail (key is the lowercased, underscored name).
- `Explain` runs in the session's database; another database in the target is `UNSUPPORTED`.

## CockroachDB
- Text trees from `EXPLAIN (VERBOSE)` and `EXPLAIN ANALYZE`, best effort. Unknown operators become `OTHER`; attributes the parser does not know stay as details.
- CockroachDB reports each operator's own execution time. The parser turns it into a node total (own time plus children) so the shared derivation gives the same self time back. A scan without `execution time` uses its `KV time`.
- A filter node passes its `filter` and `filter_columns` to the scan below it.
- Plans print bare table names. The explainer resolves the schema only when exactly one user schema holds that name. Otherwise the node gets `schema_unknown`, and findings skip its stats and index lookups (a scan can still be flagged from its own estimate).

## SQLite
- `EXPLAIN QUERY PLAN`, estimate only. Rows with `parent` ids become a tree under a synthetic `QUERY PLAN` root.
- A `PRAGMA` is refused, because SQLite applies it while preparing the statement, so even `EXPLAIN QUERY PLAN` would change the connection.
- There are no row estimates and no filter text, so `FULL_SCAN_LARGE` needs `sqlite_stat1` (run `ANALYZE`), and `NO_INDEX_FOR_FILTER` never fires.
- SQLite prints a query alias where one is used (`SCAN o`), so stats lookups on an aliased scan fail and its findings are dropped.

## MySQL family
Code: `core/internal/engine/mysql/explain*.go`. Details per server in [mysql.md](mysql.md#explain-plans).
- MySQL 8.4 uses the version 2 JSON format (`explain_json_format_version = 2`) for both `EXPLAIN FORMAT=JSON` and `EXPLAIN ANALYZE FORMAT=JSON`; the session variable is put back afterwards. A server that rejects the variable falls back to `EXPLAIN FORMAT=TREE` and the `EXPLAIN ANALYZE` text tree, read through `explain.BuildTree` (best effort).
- MariaDB 11.4 uses `EXPLAIN FORMAT=JSON` and `ANALYZE FORMAT=JSON`; TiDB 8.5 uses `FORMAT='tidb_json'` with and without `ANALYZE`.
- ANALYZE of a write runs in `START TRANSACTION` … `ROLLBACK`. It is refused (`UNSUPPORTED`) when the session has an open transaction or autocommit is off, because `START TRANSACTION` would commit it, and when a table the statement names is not InnoDB.

## SQL Server
Code: `core/internal/engine/mssql/explain*.go`. Details in [mssql.md](mssql.md#explain-plans).
- Estimate: `SET SHOWPLAN_XML ON`. Analyze: `SET STATISTICS XML ON`. Both run on the session's connection and are always turned off again, also after an error or a cancel.
- ANALYZE of a write runs in `BEGIN TRANSACTION` … `ROLLBACK`, and is refused when `@@TRANCOUNT` is above zero.

## MongoDB
Code: `core/internal/engine/mongo/explain*.go`. Details in [mongodb.md](mongodb.md#explain-plans) and [documentdb.md](documentdb.md#explain).

## DuckDB
Code: `core/internal/engine/duckdb/explain*.go`. `Explain` needs the `duckdb` build tag; the JSON parser does not, so its goldens run in every build.
- Estimate: `EXPLAIN (FORMAT JSON)`. Analyze: `EXPLAIN ANALYZE (FORMAT JSON)`. Both run on the work connection, so they see the session's settings.
- Analyze always runs in `BEGIN TRANSACTION` … `ROLLBACK`; writes add the rolled-back warning. It is refused (`UNSUPPORTED`) when the session has an open transaction. The check compares two `current_transaction_id()` reads (equal inside a transaction), because a failed `BEGIN` would abort the user's transaction.
- DuckDB reports each operator's own time in seconds. The parser turns it into a node total (own time plus children), as for CockroachDB. `RESULT_COLLECTOR`, `EXECUTE` and `EXPLAIN_ANALYZE` wrappers are dropped.
- DuckDB 2.x names an operator by `type` and drops the `operator_` prefix of 1.x (`operator_timing`, `operator_cardinality`); the parser reads both. Planning time is `planner` plus `physical_planner`, and execution time is `query.total_time` (1.x: `latency`).
- `Estimated Cardinality` is the estimate; there is no cost, so estimate-mode plans have no hottest node. `Table` (`catalog.schema.table`) gives the object and schema; `Filters` gives `filter` and `filter_columns`. DuckDB has no stats or index lookups here, so `FULL_SCAN_LARGE` uses the scan's own estimate and `NO_INDEX_FOR_FILTER` never fires.
- DuckDB 2.0 plans a primary-key point lookup on these test tables as a filtered `SEQ_SCAN`; an `Index Scan` type maps to `INDEX_SCAN` when it appears.

## ClickHouse
Code: `core/internal/engine/clickhouse/explain*.go`. Estimate only: ClickHouse cannot roll back a write, so Analyze is not offered.
- `EXPLAIN json = 1, indexes = 1`. ClickHouse accepts only `SELECT` there; anything else is a server error.
- The plan has no rows or costs. A second, best-effort `EXPLAIN ESTIMATE` gives the rows each table read will touch (after index pruning), and they go on the read node when exactly one node reads that table. Without costs or times, there is no hottest node.
- `ReadFromMergeTree` becomes a scan of the table in its `Description` (`database.table`, the database goes in `schema`). It becomes `INDEX_SCAN` when an index selects fewer granules than it started with; the first such index names it. Each index adds a detail with its condition and the parts and granules kept.
- `Node Id` is kept as the node id. There is no filter text without `actions = 1`, so `NO_INDEX_FOR_FILTER` never fires.

## Oracle
Code: `core/internal/engine/oracle/explain*.go`. Estimate only.
- `EXPLAIN PLAN SET STATEMENT_ID = 'QV…' FOR …` with a random hex id, then the tree is read from `PLAN_TABLE` (latest `plan_id` for that id) and the Raw tab shows `DBMS_XPLAN.DISPLAY('PLAN_TABLE', id, 'ALL')`.
- The statement's `PLAN_TABLE` rows are deleted afterwards, also after an error or a cancel. Both run on the session's connection, inside its transaction when one is open, so the user's `COMMIT` or `ROLLBACK` is unaffected.
- `TABLE ACCESS … ROWID` is a lookup; an `INDEX` step under it is an index scan, any other `INDEX` step is index-only. `object_owner` is the `schema` for stats and index lookups, `filter_predicates` give `filter_columns`, `access_predicates`, bytes, CPU and I/O cost and the estimated time are details. Cost and cardinality are the estimates.

## Safety summary
`ESTIMATE` never runs the statement. `ANALYZE` of a write needs `confirmed` on every connection, any `ANALYZE` on a production connection needs it, and DDL is never analysed. Only analysed statements enter the query history, as the user wrote them.

## Goldens
Captured native plans live in each package's `testdata/explain/` (`*.plan.json` or `*.plan.txt`) next to the parsed tree (`*.golden.json`). Files are named after the server major version (`pg17_`, `crdb25_`, `my84_`, `maria114_`, `tidb85_`, `mssql16_`, `mongo80_`, `duckdb2_`, `ch263_`, `ora23_`). Oracle's capture is the `PLAN_TABLE` rows as JSON, not the `DBMS_XPLAN` text.

```bash
cd core && go test ./internal/engine/postgres -run TestExplainGoldens
cd core && go test -tags integration ./internal/engine/postgres -run TestIntegrationCaptureExplainGoldens -update
cd core && go test ./internal/engine/sqlite -run TestExplainGoldens -update
```

The second command needs `make db-up` and rewrites the captures from the docker databases. Review the diff before committing.

The MySQL family, SQL Server and Mongo packages use the same `-update` flow (`TestIntegrationCaptureExplainGoldens`). The Mongo captures include the sharded cluster, so run `make db-mongo-sharded-up` first.

DuckDB, ClickHouse and Oracle capture from their own tests:

```bash
cd core && CGO_ENABLED=1 go test -tags duckdb ./internal/engine/duckdb -run TestCaptureExplainPlans -args -update
cd core && go test -tags integration ./internal/engine/clickhouse -run TestIntegrationExplainEstimates -args -update
cd core && go test -tags integration ./internal/engine/oracle -run TestIntegrationExplainEstimates -args -update
```
