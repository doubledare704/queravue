# ADR 0026 — Explain plans

**Status:** Accepted · 2026-11-30 (proposed 2026-11-29)

## Context
Iteration 14 adds an explain-plan visualizer for PostgreSQL, MySQL, SQL Server and MongoDB, and its exit criterion is that the slowest queries of a test workload can be found and explained in the app. Every engine reports plans in its own format (JSON, XML, text trees, Mongo explain documents), and the UI must render all of them without checking an engine id. Running a statement to get actual figures executes it, so this needs safety rules. Related: ADR 0003 (capabilities), ADR 0006 (sessions and cancel), ADR 0009 §8 (production confirmation), ADR 0012 (index usage and table stats), ADR 0017 (diagram canvas), ADR 0021 and 0022 (generated MQL).

## Decision

### 1. Capability and modes
`CapExplain = "explain"` with `engine.Explainer{ ExplainOptions(); Explain(ctx, ExplainRequest) (Plan, error) }`, as PRD §8 names it. A request holds a target, which is SQL text or a Mongo command (`find`, `aggregate`, `count`, `distinct`, `update`, `delete`), and a mode:
- `ESTIMATE`: the planner's plan. Nothing runs. Every explainer supports it.
- `ANALYZE`: the statement runs, and the plan carries actual rows and times.

Core reports the supported modes per session in `GetExplainOptions`, so the UI never checks an engine id.

### 2. One normalised plan tree
The UI has one renderer for every engine.
- `PlanNode` has:
  - an id;
  - an `operation`, which is a normalised category: `SCAN`, `INDEX_SCAN`, `INDEX_ONLY_SCAN`, `LOOKUP`, `JOIN`, `SORT`, `AGGREGATE`, `FILTER`, `LIMIT`, `MATERIALIZE`, `UNION`, `EXCHANGE`, `WRITE` or `OTHER`;
  - a `label`, the engine's own operator name, such as `Hash Join` or `IXSCAN`;
  - the table, collection and index it touches;
  - estimated rows and cost;
  - actual rows, loops and time when analysed;
  - an optional I/O figure;
  - engine-specific figures as `StatEntry` rows (ADR 0012 §3);
  - its children.
- `Plan` has:
  - the root and the planning and execution times;
  - the rejected plans (Mongo) and per-shard subtrees (sharded Mongo);
  - warnings and findings;
  - the native plan as the server sent it (`raw`, with its format), for a raw tab and for copying.
- Core derives these figures, so the UI does not: self time per node (the total minus the children, times the loops), the share of the total time, and the misestimate factor (actual rows divided by estimated rows).
- Parsers keep unknown fields as `StatEntry` rows and map unknown operators to `OTHER`. A new server version degrades the plan instead of failing it.

### 3. Findings are computed in core
A `PlanFinding` points at a node and has a kind and a short message:

| Kind | When |
|---|---|
| `HOTTEST_NODE` | the node with the largest self time, or the largest cost when only estimated |
| `FULL_SCAN_LARGE` | a scan over a table whose stats estimate more than 10,000 rows |
| `MISESTIMATE` | a misestimate factor of at least 10 either way |
| `SORT_SPILL` | a sort that spilled to disk, or an in-memory sort over many rows |
| `NO_INDEX_FOR_FILTER` | a scan with a filter on columns that no index of the table leads with, checked with `ListIndexes` |

Findings are hints. The UI never rewrites a query. The iteration 14 exit test asserts on them, so the app and the tests share one definition of "the culprit".

### 4. Sources per engine
Each engine package parses its own format into the shared tree, and each parser has golden tests on captured plans in `testdata/explain/`.

| Engine | Estimate | Analyze | Notes |
|---|---|---|---|
| PostgreSQL | `EXPLAIN (FORMAT JSON, VERBOSE)` | `EXPLAIN (ANALYZE, VERBOSE, BUFFERS, FORMAT JSON)` | `GENERIC_PLAN` (PG 16+) for normalised text with `$n` placeholders |
| CockroachDB | `EXPLAIN (VERBOSE)` | `EXPLAIN ANALYZE` | text tree; best effort |
| MySQL | `EXPLAIN FORMAT=JSON` | `EXPLAIN ANALYZE` | tree text, or JSON where `explain_json_format_version=2` allows it |
| MariaDB | `EXPLAIN FORMAT=JSON` | `ANALYZE FORMAT=JSON` | its own JSON shape |
| TiDB | `EXPLAIN FORMAT='tidb_json'` | `EXPLAIN ANALYZE` | |
| SQL Server | `SET SHOWPLAN_XML ON` | `SET STATISTICS XML ON` | the `SET` applies to the connection, so explain holds the statement slot |
| MongoDB | `explain` with `queryPlanner` | `executionStats`, `allPlansExecution` | winning and rejected plans, aggregation stages, `shards` on mongos |
| DocumentDB, Cosmos DB | as MongoDB where accepted | as MongoDB where accepted | rejection becomes `UNSUPPORTED` (ADR 0012 §3) |
| SQLite | `EXPLAIN QUERY PLAN` | — | |
| DuckDB, ClickHouse, Oracle | `EXPLAIN (FORMAT JSON)`; `EXPLAIN json = 1, indexes = 1` plus `EXPLAIN ESTIMATE` for rows; `EXPLAIN PLAN` read from `PLAN_TABLE`, with `DBMS_XPLAN` as the raw text | DuckDB `EXPLAIN ANALYZE (FORMAT JSON)` | not gated in iteration 14; built after close-out in PR 3 |

### 5. Safety
`ESTIMATE` never runs the statement. `ANALYZE` does, so:
- A read-only statement, classified by `sqlsplit` or by the Mongo command name, runs as it is.
- A write statement needs `confirmed=true` on every connection. On engines with transactional DML (PostgreSQL, CockroachDB, SQL Server, MySQL with InnoDB), core runs it in a transaction that is always rolled back and adds a warning saying so. On engines without transactional DML, analysing a write returns `UNSUPPORTED`.
- DDL is never analysed.
- MongoDB `explain` with `executionStats` on `update` and `delete` does not write, so it needs no confirmation.
- On a connection flagged production, `ANALYZE` of any statement needs `confirmed=true`, because it puts real load on the server.
- Analyse runs on the user's session through `Session.Begin` (ADR 0006). The existing `Cancel` stops it, and it is recorded in the query history like any other statement.

### 6. Contract
`ExplainService` in `explain.proto`:
- `GetExplainOptions(session)` returns the supported modes and whether writes can be analysed.
- `Explain(session, target, mode, confirmed)` returns a `Plan` or an in-band `ExplainError` (CONFIRMATION_REQUIRED, UNSUPPORTED, INVALID, SERVER, CANCELED, TIMEOUT).

Both calls are unary, and cancelling the call cancels the context. A 500-node plan is tens of KiB, so plans do not stream. An unknown session is `NOT_FOUND`, and a session without `explain` gets `FAILED_PRECONDITION`.

## Deviations from the proposal
What shipped in iteration 14 differs from the text above in these ways. Behaviour is in [Explain plans](../explain.md) and [engines/explain-plans.md](../engines/explain-plans.md).
- **DuckDB, ClickHouse and Oracle explainers came after close-out (§4).** The stretch PR 3 landed after iteration 14 closed. ClickHouse also runs `EXPLAIN ESTIMATE` for row counts, and Oracle builds the tree from `PLAN_TABLE` rather than parsing `DBMS_XPLAN` text.
- **No `*.plan.json` save or open.** The plan can be copied from the Raw tab, but a plan cannot be saved to the workspace or compared with another yet.
- **Normalised slow-query text opens the editor, not a generic plan.** `GetExplainOptions` has no flag for `GENERIC_PLAN`, so a slow-query row with only `$n` or `?` placeholders (PostgreSQL `pg_stat_statements`) opens the SQL editor with a notice. Rows that carry a sample, or text without placeholders, open the plan view. A flag needs a contract change.
- **The sort finding has a number.** `SORT_SPILL` also fires for an in-memory sort of more than 100,000 rows (§3).
- **Estimate-mode `HOTTEST_NODE` follows each node's own cost.** Self cost is the node's total cost minus its children's (`ownFigure`). On PostgreSQL the hottest node of an estimated sort is the node above the sort, because the planner attributes the larger own cost to it. On SQL Server an analysed sort has `Parallelism (Gather Streams)` as the hottest node, with `SORT_SPILL` on the sort below it. The exit test asserts the node operation per engine and records these cases.
- **No finding for an unindexed Mongo `$lookup`.** The inner scan is the hottest node, but `NO_INDEX_FOR_FILTER` looks at the filter of a scan, and a `$lookup` has none.
- **MySQL `EXPLAIN ANALYZE` uses JSON v2 on 8.4 (§4)**, with the tree text as the fallback, as PR 2 planned.

## Consequences
- New `ExplainService` and capability `explain`; protocol version 14, shared with ADR 0027.
- Plan formats change between server versions. Goldens are kept per tested version, and the raw tab always shows the original.
- Text-format plans (CockroachDB, the MySQL `EXPLAIN ANALYZE` tree) are best effort.
- Analysing a write takes real locks until the rollback. The confirmation says so.
