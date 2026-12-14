# ADR 0038 — Tile execution, safety and refresh

**Status:** Implemented · 2026-12-14 · Accepted 2026-12-12 with owner sign-off on iteration 17 D3 and D5 (option a). Built in iteration 17 (PR 1, PR 7; exit test and budgets in PR 9).

## Context
A dashboard runs many small queries on a timer, often against databases the user does not want to disturb, including connections flagged production. Unlike the result grid (ADR 0006) a tile wants one small bounded result, not a spool. Related: ADR 0006, 0008, 0013, 0022, 0027, 0031, 0033, 0037.

## Decision

1. **One unary call.** `DashboardService.RunTile` runs one tile's query on an open session and returns `ChartData{columns, rows, truncated, row_count_seen, elapsed_ms, executed_at}` in a single reply. No spool, no cursor and no transaction is left open after it returns. Cancelling the call cancels the statement.
2. **Read-only guard.** The query must be exactly one statement, classified as a read by the shared classifier for the session's dialect (`tasks.ClassifyScript` over `sqlsplit`; PR 1 moves it to a neutral package if a second caller needs it). Writes hidden in a CTE (`WITH ... INSERT/UPDATE/DELETE`), `SELECT ... INTO`, `SELECT ... FOR UPDATE`, `CALL`, `EXEC`, `COPY`, `EXPLAIN ANALYZE` of a write and multi-statement text are refused as `NOT_READ_ONLY`. When classification fails the query is refused, never confirmed. Mongo tiles go through SQL Mode, which only produces reads (ADR 0022).
3. **The engine enforces read-only where it can; the classifier is not proof.** A single `SELECT` can call a function that writes or acts (`pg_terminate_backend`, a PL/pgSQL function that inserts, `GET_LOCK`, an Oracle function with an autonomous transaction), so passing §2 never counts as proof that data cannot change. Each tile runs inside the strongest read-only context its engine offers:

   | Engine | Enforced context | Production tiles |
   |---|---|---|
   | PostgreSQL, CockroachDB | `BEGIN READ ONLY` | run |
   | MySQL, MariaDB, TiDB | `START TRANSACTION READ ONLY` | run |
   | SQLite | `PRAGMA query_only = ON` for the run | run |
   | ClickHouse | query setting `readonly = 1` | run |
   | Mongo family (SQL Mode) | core builds `find` or `aggregate` itself and never emits `$out`, `$merge`, `$function`, `$accumulator` or `$where` | run |
   | Oracle | `SET TRANSACTION READ ONLY` (autonomous transactions escape it) | only with a verified read-only account |
   | SQL Server | none (`ApplicationIntent=ReadOnly` only routes to a replica) | only with a verified read-only account |
   | DuckDB | none per statement (read-only is chosen when the file is opened) | refused |

   A **verified read-only account** is one whose effective permissions core reads when the session opens and finds to be reads only: `fn_my_permissions` on SQL Server (nothing beyond `CONNECT`, `SELECT`, `VIEW …` and `SHOWPLAN`), `SESSION_PRIVS` and `SESSION_ROLES` on Oracle (nothing beyond `CREATE SESSION`, `SELECT …` and `READ …` privileges, and no `EXECUTE` grant outside `SYS`). A check that fails or cannot run counts as not verified. On top of the context, the classifier refuses a per-dialect list of built-in functions with effects outside the data, which a read-only transaction does not stop (PostgreSQL: `pg_terminate_backend`, `pg_cancel_backend`, `pg_reload_conf`, `pg_rotate_logfile`, `pg_switch_wal`, the `pg_advisory_*` locks, `dblink*`, `lo_import`, `lo_export`, `pg_logical_emit_message`, `set_config`; MySQL family: `GET_LOCK`, `RELEASE_LOCK`, `RELEASE_ALL_LOCKS`, `SLEEP`, `BENCHMARK`). PR 1 keeps both the context table and the deny lists in code next to the dialects, and its integration tests must show a write failing inside each engine's context; an engine where the write goes through moves to the account-check row.
4. **Bounds.** At most 5,000 rows and 2 MiB of cell data per reply, counted while scanning with `sqlutil.RowBatcher`. On either cap core stops reading, cancels the statement, sets `truncated` and reports how many rows it saw. A request may ask for fewer rows, never more. The default timeout is 30 s, 10 s on production; a request may lower it to 1 s, never raise it. A timeout is reported as `TIMEOUT` in-band.
5. **Production (D5).** On a connection flagged production a tile runs without asking for confirmation only when §3 says it runs there: inside an engine-enforced read-only context, or on a verified read-only account. Everywhere else it fails closed with `READ_ONLY_UNAVAILABLE` and a hint to connect with an account that can only read; there is no "confirm and run" path for tiles, and anything the classifier cannot prove a read is refused with `NOT_READ_ONLY` as before. Core caps the timeout at 10 s. The app enforces a refresh floor of 15 s for any dashboard that has a production tile and shows a production badge on the dashboard and on each such tile. ADR 0013 §5 confirmation still applies to the same SQL run from the editor.
6. **Concurrency.** One run in flight per tile. Within a dashboard, runs on the same connection are serial (one session per distinct connection, opened when the dashboard opens and closed 30 s after its tab closes), and at most 4 sessions run at once across the app. A refresh tick that finds the tile's previous run still going skips the tick and marks the tile "late".
7. **Refresh lives in the app.** The timer belongs to the dashboard controller and exists only while the tab is visible and the window has focus. Hiding the tab, blurring the window or closing the dashboard cancels the timer and any run in flight, so a hidden dashboard sends zero queries. A failing tile keeps its last good data dimmed with the error and backs off 2× per failure up to 5 minutes; other tiles are not affected. Intervals: off, 5 s, 10 s, 30 s, 1 min, 5 min; per-dashboard default, per-tile override; manual refresh is always possible. Core runs nothing on its own: without the app, no tile refreshes. A persistent sampling job is a later candidate.
8. **Privacy.** Core logs the tile id (sent as `RunTileRequest.tile_id`), row count, truncation and duration. It never logs SQL text, parameters or cell values; a canary test checks this as in ADR 0033.

## Implementation notes (PR 1)
- Engines that enforce a context implement `engine.ReadOnlyExecutor` (PostgreSQL and CockroachDB, MySQL family, SQLite, ClickHouse, Oracle); SQL Server and Oracle implement `engine.ReadOnlyAccountVerifier`. The policy, the deny list and the guard are in `core/internal/dashboard/tilerun`. The guard calls `explain.ClassifySQL` directly, so `tasks.ClassifyScript` stays where it is.
- CockroachDB commits an open transaction and runs DDL outside it unless `autocommit_before_ddl` is off, so its read-only context also sets `SET LOCAL autocommit_before_ddl = false`.
- MySQL and MariaDB run DDL in a read-only transaction after an implicit commit. A stored function cannot commit, so a statement the guard accepts cannot reach DDL; the guard is what stops a DDL tile there.
- `START TRANSACTION` on MySQL commits a transaction the session already has open, and the driver cannot tell. Every engine with a transaction context therefore refuses to start it inside an open transaction: PostgreSQL by the driver's transaction status, Oracle by its own state, MariaDB by `@@in_transaction`, TiDB by `@@tidb_current_ts`, and MySQL by a savepoint probe (a savepoint outside a transaction ends with its statement), which needs no `PROCESS` privilege. Tiles should still use a session of their own (§6). SQLite keeps `query_only` on when the session had already set it.
- `RunTile` reads the connection profile once and fails with `CONNECTION_NOT_FOUND` when it is gone, so a profile deleted under an open session cannot drop the production policy.
- T-SQL needs no terminator between statements, so on SQL Server the guard also refuses a top-level statement word, or a top-level `SELECT` not joined by a set operator, after the first `SELECT`. `INTO` is refused at any depth on every dialect.
- SQL Server account verification counts schemas and objects owned by the user or a non-fixed role it belongs to. Oracle counts grants to `PUBLIC` on schemas that Oracle does not maintain (a default install grants `PUBLIC` writes on `SYSTEM` and `XDB`).
- Mongo tiles read top-level field names literally, infer columns from the rows they keep, and stop reading at 256 columns or 262,144 cells, so sparse documents cannot widen a reply past the caps.
- The account check runs on every production run, not only when the session opens, so a grant added later is caught on the next refresh.
- MySQL `/*! ... */` comments, which the server executes, are refused in a tile.

## Consequences
- A dashboard on production can be left open safely: reads only, enforced by the engine or by the account's permissions, bounded, rate-limited and visible.
- The guard is the most important test suite of the iteration: a large adversarial matrix per dialect (writes inside CTEs, subqueries, comments and string literals, engine-specific forms, deny-listed functions), and per engine an integration test that a `SELECT` calling a user function that writes fails inside the enforced context, plus the account check on SQL Server and Oracle with a reader and a writer account.
- On non-production connections, SQL Server and DuckDB tiles rely on the classifier and deny list alone, as other unattended runs on those connections do (ADR 0031); the tile editor's help says so. On production they need a read-only account (SQL Server) or are refused (DuckDB).
- D5 as signed off said classifier-read-only queries run on production without confirmation; this ADR tightens it after review to engine- or account-enforced reads only.
- Tile queries are not recorded in query history, so a 5 s refresh does not flood it.
