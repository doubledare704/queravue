# Explain plans: PostgreSQL, CockroachDB, SQLite

Design: ADR 0026. Code: `core/internal/explain` (engine-neutral), `core/internal/api/explain_service.go`, and `explain*.go` in `core/internal/engine/{postgres,sqlite}`.

## Detail keys findings rely on
Explainers put these on `PlanNode.Details`; every other key is engine-specific and only shown.

| Key | Meaning | Used by |
|---|---|---|
| `schema` | schema of `Object` | stats and index lookups |
| `schema_unknown` | the schema could not be determined | skips stats and index lookups |
| `filter` | filter text of a scan | display |
| `filter_columns` | comma-separated columns the filter mentions (`explain.FilterColumns`) | `NO_INDEX_FOR_FILTER` |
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

## Safety summary
`ESTIMATE` never runs the statement. `ANALYZE` of a write needs `confirmed` on every connection, any `ANALYZE` on a production connection needs it, and DDL is never analysed. Only analysed statements enter the query history, as the user wrote them.

## Goldens
Captured native plans live in each package's `testdata/explain/` (`*.plan.json` or `*.plan.txt`) next to the parsed tree (`*.golden.json`). Files are named after the server major version (`pg17_`, `crdb25_`).

```bash
cd core && go test ./internal/engine/postgres -run TestExplainGoldens
cd core && go test -tags integration ./internal/engine/postgres -run TestIntegrationCaptureExplainGoldens -update
cd core && go test ./internal/engine/sqlite -run TestExplainGoldens -update
```

The second command needs `make db-up` and rewrites the captures from the docker databases. Review the diff before committing.
