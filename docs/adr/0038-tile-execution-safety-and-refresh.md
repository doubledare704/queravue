# ADR 0038 — Tile execution, safety and refresh

**Status:** Accepted · 2026-12-12 · Owner sign-off on iteration 17 D3 and D5 (option a). To be implemented in iteration 17 (PR 1, PR 7).

## Context
A dashboard runs many small queries on a timer, often against databases the user does not want to disturb, including connections flagged production. Unlike the result grid (ADR 0006) a tile wants one small bounded result, not a spool. Related: ADR 0006, 0008, 0013, 0022, 0027, 0031, 0033, 0037.

## Decision

1. **One unary call.** `DashboardService.RunTile` runs one tile's query on an open session and returns `ChartData{columns, rows, truncated, row_count_seen, elapsed_ms, executed_at}` in a single reply. No spool, no cursor and no transaction is left open after it returns. Cancelling the call cancels the statement.
2. **Read-only guard.** The query must be exactly one statement, classified as a read by the shared classifier for the session's dialect (`tasks.ClassifyScript` over `sqlsplit`; PR 1 moves it to a neutral package if a second caller needs it). Writes hidden in a CTE (`WITH ... INSERT/UPDATE/DELETE`), `SELECT ... INTO`, `SELECT ... FOR UPDATE`, `CALL`, `EXEC`, `COPY`, `EXPLAIN ANALYZE` of a write and multi-statement text are refused as `NOT_READ_ONLY`. When classification fails the query is refused, never confirmed. Mongo tiles go through SQL Mode, which only produces reads (ADR 0022).
3. **Read-only transactions where the engine has them.** On top of the classifier the statement runs as `BEGIN READ ONLY` on PostgreSQL and CockroachDB, `START TRANSACTION READ ONLY` on MySQL and MariaDB, and with `PRAGMA query_only` on SQLite. SQL Server, Oracle, ClickHouse and DuckDB rely on the classifier alone (SQL Server's `ApplicationIntent=ReadOnly` only routes to a replica and does not forbid writes).
4. **Bounds.** At most 5,000 rows and 2 MiB of cell data per reply, counted while scanning with `sqlutil.RowBatcher`. On either cap core stops reading, cancels the statement, sets `truncated` and reports how many rows it saw. A request may ask for fewer rows, never more. The default timeout is 30 s, 10 s on production; a request may lower it to 1 s, never raise it. A timeout is reported as `TIMEOUT` in-band.
5. **Production (D5).** On a connection flagged production a tile runs without asking for confirmation, because the guard has already proved it cannot change data. Core caps its timeout at 10 s. The app enforces a refresh floor of 15 s for any dashboard that has a production tile and shows a production badge on the dashboard and on each such tile. Anything the guard cannot prove read-only is refused with `NOT_READ_ONLY`; there is no "confirm and run" path for tiles. ADR 0013 §5 confirmation still applies to the same SQL run from the editor.
6. **Concurrency.** One run in flight per tile. Within a dashboard, runs on the same connection are serial (one session per distinct connection, opened when the dashboard opens and closed 30 s after its tab closes), and at most 4 sessions run at once across the app. A refresh tick that finds the tile's previous run still going skips the tick and marks the tile "late".
7. **Refresh lives in the app.** The timer belongs to the dashboard controller and exists only while the tab is visible and the window has focus. Hiding the tab, blurring the window or closing the dashboard cancels the timer and any run in flight, so a hidden dashboard sends zero queries. A failing tile keeps its last good data dimmed with the error and backs off 2× per failure up to 5 minutes; other tiles are not affected. Intervals: off, 5 s, 10 s, 30 s, 1 min, 5 min; per-dashboard default, per-tile override; manual refresh is always possible. Core runs nothing on its own: without the app, no tile refreshes. A persistent sampling job is a later candidate.
8. **Privacy.** Core logs the tile id, row count, truncation and duration. It never logs SQL text, parameters or cell values; a canary test checks this as in ADR 0033.

## Consequences
- A dashboard on production can be left open safely: reads only, bounded, rate-limited and visible.
- The guard is the most important test suite of the iteration: a large adversarial matrix per dialect (writes inside CTEs, subqueries, comments and string literals, engine-specific forms).
- Engines without read-only transactions rely on the classifier alone; this is stated in the tile editor's help for those engines.
- Tile queries are not recorded in query history, so a 5 s refresh does not flood it.
