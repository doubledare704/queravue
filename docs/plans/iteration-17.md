# Iteration 17 plan — Charts & dashboards

**Status:** Done, one budget failed · 2026-12-14 · Protocol version 17 · ADRs 0037 to 0039 (implemented). Owner signed off D1 to D5 on 2026-12-12, all as recommended (option a). S1 and PRs 0 to 9 done, plus the UI-run fixes in PRs 190, 192 and 193 ([run log](../perf/iteration-17-ui-run.md)). Exit test `make test-e2e-dashboard`; measurements in [docs/perf/iteration-17.md](../perf/iteration-17.md); user guide [docs/dashboards.md](../dashboards.md); known gaps in the ROADMAP entry for iteration 17.

## Goal (from ROADMAP)
- Charts from saved queries (line, bar, pie, table, KPI); dashboard grid layout; auto-refresh.
- **Done when:** a monitoring dashboard can be built without code.

The exit criterion as a test (PR 9, details under "Exit test"):
- Against docker PostgreSQL the app, driven only through its UI, builds a dashboard of five tiles (line, bar, pie, KPI, table) from saved queries, with auto-refresh at 5 s, and saves it.
- A side connection inserts rows. Every tile shows the new numbers within two refresh intervals.
- The app is restarted: the dashboard reopens identical (same layout, same data), and the file on disk is unchanged by opening it.
- A tile on a connection flagged production refuses a query that can write, and the dashboard never prompts for confirmation to read.

Added exit criteria:
- Refresh is safe: hidden tab, closed dashboard or unfocused window means zero queries; one in-flight query per tile; closing cancels in flight; a failing tile backs off and does not block the others.
- Tile queries are read-only by construction (see ADR 0038), never row-unbounded, never leak row data into logs.
- Budgets hold (see "Budgets").

## What the code says today (it shapes the plan)
- **It. 16 (compare and sync) is done** (2026-12-09, PRs #129 to #163, follow-ups to #172; see `iteration-16.md`). Gap plan follow-ups landed on 2026-12-12: CI on every PR, push to main and nightly (#173, #174), WAL held by a stopped sync (#175), orphan slot drop (#177), per-job lag limit (#176). Charts do not depend on it.
- No charting exists. The only painters are `features/monitor/presentation/sparkline_painter.dart` (163 lines) and the ER canvas in `features/diagram`. `app/pubspec.yaml` has no chart package.
- Saved queries are plain files in workspace roots, owned by core (`WorkspaceService`, ADR 0011): `.sql` and `.mongo.js`, header keys `title`, `description`, `connection`, `tags`, atomic writes, hash conflict check, fsnotify `Watch`. A dashboard file fits this model unchanged and stays Git-friendly.
- `QueryService.Execute` streams batches into a spool for the grid (ADR 0006); `FetchRows` pages it. A tile does not want a spool: it wants a small bounded result in one reply. Rows and `Value` are already in `query.proto`.
- `tasks.ClassifyScript(dialect, text)` (`core/internal/tasks/production.go`) already classifies statements as read, write or DDL through `sqlsplit`. The tile guard reuses it rather than a second classifier (AGENTS.md "Shared primitives"). It may have to move to a neutral package; PR 1 decides.
- `internal/monitor` and the monitor tab already poll on an interval with a per-source budget (ADR 0027). Tile refresh follows the same rules (visibility, backoff).
- Redis has no SQL; Mongo has SQL Mode (ADR 0022), which is `SELECT`-only by construction. Raw `.mongo.js` can write, so it is not a tile source in v1 (D3).
- Idle app memory is already over budget (It. 12 gap). Charts must not worsen it: nothing is created until a dashboard opens.
- Protocol is 16 and the last ADR is 0036, so this plan takes protocol 17 and ADRs 0037 to 0039.

Carry-forward gaps this iteration meets:
| Gap | What it means here |
|---|---|
| Metric history across restarts "belongs to the task manager" (ADR 0027 §4, It. 15) | **Not built.** Tiles can accumulate samples in memory for the session (D4). A persistent "sample metrics" job kind stays a later candidate; the runner registry is the hook. |
| App idle memory over budget (It. 12) | Not fixed, not worsened: dashboard state exists only while a dashboard tab is open. |
| No cancel RPC for transfers (It. 13) | Not relevant: `RunTile` is unary and cancelled with its call. |

## Owner decisions
Signed off by the owner on 2026-12-12: D1 to D5 as recommended below.

| # | Decision | Recommendation |
|---|---|---|
| D0 | Order of It. 16 and It. 17 | Resolved: It. 16 landed first, so protocol 17 and ADRs 0037 to 0039 stand. |
| D1 | Where dashboards live | Workspace files `*.qvdash.json` beside the saved queries (shared and versioned with them, PRD §6.3 "shared saved queries, dashboards"), not in the config dir. Core validates and writes them through a typed `DashboardService`, so the MCP server (It. 18) can read them. ADR 0037. |
| D2 | Chart rendering | Own `CustomPainter` charts on shared scale/axis/legend primitives, no new dependency (AGENTS.md "Don't add dependencies without a reason"; memory budget; the sparkline and diagram painters set the precedent). Spike S1 builds line and bar first and compares against `fl_chart` (MIT) on 5,000 points and hover. If S1 says own painters cost more than they save, ADR 0039 switches to `fl_chart`. |
| D3 | Tile data sources | SQL queries on SQL engines, and SQL Mode on Mongo (read-only by construction). Raw `.mongo.js` and Redis are out of v1. A tile references a saved query by (root, path) so editing the query updates the tile; an inline SQL tile is allowed for one-offs. |
| D4 | Time series for monitoring | A tile may be set to **accumulate**: each refresh of a one-row query appends a timestamped point to an in-memory ring buffer (default 120 points, cap 720), lost on close. Without it a "monitoring" line chart is impossible from snapshot queries like `pg_stat_activity`. Persistence is out of scope. |
| D5 | Production connections | Read-only tile queries run **without** confirmation (they cannot change data), with a refresh floor of 15 s, a 10 s query timeout and a visible production badge on the dashboard. Anything the classifier cannot prove read-only is refused, not confirmed. ADR 0038. |

Product defaults I chose; say if you disagree:
- Grid: 12 columns, row height 80 px, tiles snap, no overlap (push down). Minimum tile 2×2.
- Refresh: off, 5 s, 10 s, 30 s, 1 m, 5 m. Per-dashboard default, per-tile override. Floor 5 s (15 s on production). Manual refresh always available.
- Result cap per tile: 5,000 rows and 2 MiB; the tile shows "showing first 5,000" when truncated. Aggregate in SQL.
- Chart types v1: line (with area option), bar (horizontal, stacked and grouped options), pie (donut option), KPI (value, unit, delta against previous refresh, optional sparkline, thresholds), table (virtualized, 500 visible rows).
- Query parameters, a dashboard time-range variable and alerts are **not** in this iteration.

## What we build on
| Need | Existing piece | ADR |
|---|---|---|
| Files owned by core, atomic write, conflict check, watch | `internal/workspace`, `WorkspaceService` | 0011 |
| Run a query on an open session, cancel, timeout | `session`, `QueryService` internals | 0006 |
| Statement classification | `sqlsplit`, `tasks.ClassifyScript` | 0008, 0031 |
| Mongo SQL Mode translation | `internal/mongosql` | 0022 |
| Cells and columns on the wire | `Value`, `Column`, `ValueKind` in `query.proto` | 0004 |
| Capabilities gate UI features | `Hello.capabilities` | 0003 |
| Interval polling, visibility pause, backoff | `features/monitor` | 0027 |
| Painter precedent | `sparkline_painter.dart`, `diagram_painter.dart` | 0017 |
| Virtualized table | `features/grid` | 0004 |
| Tabs, sidebar mode, palette actions, shortcuts | `features/workspace`, `command_palette`, `shared/actions` | 0016 |

## Decisions to record (PR 0)

### ADR 0037 — Dashboard model and file format
1. A dashboard is `<name>.qvdash.json` in a workspace root. Workspace lists it as kind `DASHBOARD` (new enum value, additive).
2. Content: `format_version`, `title`, `description`, `refresh` (default interval), and `tiles[]`. A tile has a stable `id`, `title`, `source` (`connection` id or name as in saved-query headers, plus `saved_query{path}` or `inline{sql}`), `chart` (type, column mappings, options), `accumulate`, `refresh_override` and `layout{x,y,w,h}`.
3. Core owns the schema: `LoadDashboard` and `SaveDashboard` convert typed messages to JSON with fixed key order and two-space indentation, so diffs are small and opening never rewrites the file. Unknown future `format_version` opens read-only with a banner; unknown keys of a known version are preserved on save.
4. Credentials never appear. A connection that does not exist on this machine shows the tile as "connection not found" and keeps the reference.
5. Saves use the workspace hash check; a conflict surfaces the same keep-mine/reload choice as saved queries.
6. Limits: 64 tiles per dashboard, 256 KiB file.

### ADR 0038 — Tile execution, safety and refresh
1. `RunTile` is unary and returns `ChartData{columns, rows, truncated, row_count_seen, elapsed_ms, executed_at}`; no spool, no cursor left open.
2. **Read-only guard.** Exactly one statement; classified `read` by the shared classifier for that dialect; `WITH ... INSERT/UPDATE/DELETE`, `SELECT ... INTO`, `CALL`/`EXEC`, `COPY`, multi-statement text are refused as `NOT_READ_ONLY`. Where the engine supports it the statement also runs in a read-only transaction (PostgreSQL, MySQL family, SQLite `query_only`, SQL Server `ApplicationIntent` is not enough, so classifier only there). Classification failure means refusal.
3. **Bounds.** Row cap 5,000 and byte cap 2 MiB, enforced while scanning with `sqlutil.RowBatcher` semantics (stop reading, cancel the statement, report `truncated`). Default timeout 30 s (10 s on production), per request override down to 1 s.
4. **Concurrency.** One in-flight run per tile; across a dashboard, runs are serial per connection session and capped at 4 concurrent sessions in total. A refresh tick that finds the previous run still going skips and counts a "late" mark on the tile.
5. **Refresh runs in the app, not in core.** The timer lives in the dashboard controller and exists only while the tab is visible and the window focused; closing, hiding or blurring cancels in-flight calls. Failure backs off 2× up to 5 min and shows the last good data dimmed with the error. This is deliberately not the agent: no UI means no refresh until a later "sample metrics" job exists.
6. **Privacy.** Core logs tile id, row count and duration, never SQL parameters or values (canary test as in ADR 0033).
7. **Session reuse.** A dashboard opens at most one session per distinct connection (not per tile), closed with the tab after a grace of 30 s.

### ADR 0039 — Chart rendering
1. Painters share `ChartScale` (linear, time, band), `AxisTicks` (nice numbers, time ticks in the viewer's zone), `Legend`, `Tooltip` and `Palette` (colour-blind-safe, theme-aware). Each tile is its own `RepaintBoundary`; a refresh repaints only that tile.
2. Display downsampling: lines with more points than 2× the pixel width are reduced with LTTB in a pure function (table-tested); the data itself is untouched, so hover shows true values.
3. Number and time formatting through one `ChartFormat` (units, thousands, SI, durations); null gaps break lines.
4. Accessibility: every tile has a text summary (title, latest value, min and max) for screen readers and the table view toggle ("Show as table") is available on every chart.
5. Decision gate: spike S1 result in the ADR; `fl_chart` is the documented fallback.

## The app (PRs 3 to 8)
- **`features/dashboard/`** (feature-first, Riverpod notifiers, no codegen, ADR 0002): `domain` (`Dashboard`, `Tile`, `ChartSpec`, `ChartData`), `data` (gRPC repository, in-memory fake), `application` (`DashboardController` with edit, layout and refresh state; `TileRunner`; `RefreshScheduler` over an injectable clock), `presentation` (grid canvas, tile frame, chart painters, tile editor, dashboard toolbar).
- **Tile editor:** pick a saved query (tree picker with search) or write inline SQL; run once and preview; pick chart type; map columns (x, y, series) with suggestions from `ValueKind` (timestamp plus number → line, text plus number → bar, one row of numbers → KPI, ≤ 8 categories plus one number → pie); options per type; accumulate toggle for one-row queries.
- **Layout editor:** drag to move, drag the corner to resize, snap to 12 columns, push-down collision, keyboard move and resize (arrow keys, with shift to resize), undo and redo for layout edits. View mode hides the handles.
- **Entry points:** "Chart this result" in the result grid toolbar (builds a tile from the spooled result's first 5,000 rows, no re-run), "Save as tile to dashboard…" from the SQL editor and saved query tree context menu, "New dashboard" in the sidebar and palette, "Refresh dashboard" and "Toggle auto-refresh" palette actions with shortcuts.
- **Extras (PR 8):** copy a tile as PNG; two starter dashboards (PostgreSQL activity, MySQL activity) that write their saved queries and dashboard file into the workspace, so the exit criterion is reachable in a minute. Mongo and SQL Server starters are open (Q3).
- Capability gate: the Dashboards entry appears only when core reports `dashboards`; tiles for engines without `execute` say "not supported".

## Contract (PR 0)
Additive, protocol version 17, `proto/queravue/v1/dashboard.proto` (new) plus one enum value in `workspace.proto`:
- `DashboardService`: `LoadDashboard(root_id, path)`, `SaveDashboard(dashboard, expected_hash, force)`, `RunTile(session_id, source, limit_rows, timeout_ms)`, `ListStarters()`, `CreateFromStarter(starter_id, connection_id, root_id)`.
- Messages: `Dashboard`, `Tile`, `TileSource`, `ChartSpec` (with a `oneof` per chart type), `Layout`, `RefreshPolicy`, `ChartData`, `DashboardError{kind, message, hint}` with kinds `NOT_READ_ONLY`, `TOO_LARGE`, `CONFLICT`, `UNSUPPORTED_ENGINE`, `CONNECTION_NOT_FOUND`, `UNSUPPORTED_VERSION`, `INVALID`.
- `WorkspaceService.ListTree` reports `.qvdash.json` as `FILE_KIND_DASHBOARD`; capability name `dashboards` in `Hello`.
- Contract first (AGENTS.md rule 2): `buf lint` and `buf breaking` clean; generated code committed; no field numbers reused.

## Dependencies
None planned. S1 may add `fl_chart` only if it wins (a reason in the PR description, MIT licence). Go: standard library only.

## Budgets
- Dashboard of 12 tiles (5 line, 3 bar, 2 KPI, 1 pie, 1 table) at 5 s refresh for 10 minutes: app RSS at most +30 MiB over the same app with no dashboard; core RSS at most +10 MiB; no growth trend after minute 2 (goroutines and heap sampled).
- Frame time: a refresh of one tile repaints only that tile; p95 frame under 16 ms on Apple Silicon while four tiles refresh.
- `RunTile` overhead on top of the statement: under 10 ms and under 2 MiB peak for a 5,000-row reply.
- Open a dashboard of 12 tiles to all tiles drawn: under 1 s after the queries return.
- Idle app and core memory with no dashboard open: unchanged against main (check with the It. 12 sampling method).

## PRs and lanes
S1 and PR 0 first. Then lanes run in parallel: **C** (core), **A** (app). PR 9 closes.

| PR | Lane | Scope | Done when |
|---|---|---|---|
| S1 | A | Spike, findings only (`dev/spikes/charts/`): own line and bar painters with tooltip against `fl_chart` on 5,000 points, hover, theme switch, memory | `docs/perf/iteration-17.md` has the numbers; ADR 0039 records the choice· **Done:** S1 supports D2 on the UI thread: on 5,000 points own painters hover at 0.43 to 0.50 ms UI p90 against 3.7 ms (`fl_chart` line) and 103 ms (`fl_chart` bar), and a 5,000-bar chart opens with 11 MiB against 319 MiB; Linux profile build with software raster, where own bar hover is already at 16.7 ms raster p90, so the 16 ms frame budget stays open until the Apple Silicon run (`dev/spikes/charts/tool/run_all.sh`) |
| 0 | — | ADRs 0037 to 0039, `dashboard.proto`, workspace enum, Go interfaces and stubs, protocol version 17 | owner signed off D1 to D5; `buf lint` and `buf breaking` clean; generated code committed; Hello reports 17 and `dashboards`· **Done:** ADRs 0037 to 0039 in `docs/adr/`; `dashboard.proto` and `FILE_KIND_DASHBOARD = 3`; `DashboardError` also has `NOT_FOUND`, `TIMEOUT` and `QUERY_FAILED` and carries `current_hash` for conflicts, plus `READ_ONLY_UNAVAILABLE`; `RunTileRequest` carries `tile_id` for core's log; stubs answer `Unimplemented`; limits in `core/internal/dashboard/limits.go`; Hello reports 17, and `dashboards` is defined but reported only once PR 1 and PR 2 implement the service (as in It. 16); `ListTree` reports `.qvdash.json` files from PR 2; tile runs are not written to query history (ADR 0038); after review ADR 0038 §3 and §5 tighten D5: production tiles run only inside an engine-enforced read-only context or on a verified read-only account and otherwise fail closed (SQL Server and Oracle need the account check, DuckDB is refused), and ADR 0037 §12 handles duplicate column labels |
| 1 | C | `internal/dashboard/tilerun`: read-only guard (shared classifier moved to a neutral package if needed), read-only transactions per engine, row and byte caps, timeout, cancel; `RunTile` | guard matrix table test (CTE writes, `SELECT INTO`, `CALL`, multi-statement, comments hiding keywords); caps and cancel tests; `-race`; Postgres, MySQL, SQLite, SQL Server and Mongo SQL Mode integration· **Done:** `tilerun` guard, policy, caps and Mongo SQL Mode; `engine.ReadOnlyExecutor` on PostgreSQL, CockroachDB, MySQL, MariaDB, SQLite, ClickHouse and Oracle, each with an integration test that a writing function or statement fails inside the context; `engine.ReadOnlyAccountVerifier` on SQL Server and Oracle, tested with reader and writer accounts; `RunTile` with saved-query resolution and a log canary test. Findings in ADR 0038 "Implementation notes": CockroachDB needs `autocommit_before_ddl` off, MySQL DDL escapes a read-only transaction (only reachable past the guard), MySQL tiles need a dedicated session |
| 2 | C | `internal/dashboard` model, JSON codec with stable ordering and unknown-key preservation, `LoadDashboard` and `SaveDashboard` through `workspace`, conflict handling, starters | golden files; round trip is byte-stable; future version opens read-only; conflict test; 64-tile and 256 KiB limits; fuzz on the decoder | **Done:** `internal/dashboard` holds a hand-written ordered-JSON codec (bounded parser, fixed key order), validation, `Store` over `workspace` and the two starters; `workspace` gained `WriteWith` (read, merge and write under one lock, so unknown keys come from the same read that checks the hash), `WriteCheck.MustNotExist` and `KindDashboard`; `ListTree` reports `FILE_KIND_DASHBOARD`; Hello reports `dashboards`; a save with no `expected_hash` over an existing file is a `CONFLICT`, not a silent overwrite; details in ADR 0037 "Implementation notes (PR 2)" |
| 3 | A | Chart foundation: `ChartScale`, ticks, `ChartFormat`, `Palette`, `Legend`, `Tooltip`, LTTB; line and bar painters | golden tests (light and dark); LTTB and tick tables; 5,000-point hover stays under 16 ms · **Done** — line and bar painters, 16 goldens and 10,000-point coverage. On M4 Pro the worst hover frame took 4.18 ms for lines and 4.08 ms for bars across [800 frames](../perf/iteration-17.md#pr-3-production-line-and-bar-painters-2026-12-13). |
| 4 | A | Pie, KPI and table tiles; "show as table" toggle; text summaries; null, empty and error states | goldens for every state; screen-reader labels tested · **Done** (#186) — pie, donut, KPI and table tiles with the "Show as table" toggle, text summaries and distinct null, empty and error states, each with light and dark goldens |
| 5 | A | `features/dashboard` repository, controller, tile editor with column mapping, suggestions and preview | widget tests on the fake repository; suggestion table test · **Done** (#187) — gRPC and in-memory repositories, `DashboardController` (load, save, conflict, read-only) and the tile editor with saved-query picker, column mapping, suggestions and preview |
| 6 | A | Grid canvas and layout editor: drag, resize, snap, collision, keyboard, undo and redo | pure layout engine table-tested (including random-sequence property test: no overlap, in bounds); widget tests · **Done** (#188) — 12-column canvas with drag, corner resize, push-down collision, arrow-key move and resize, and layout undo and redo over a property-tested `LayoutEngine` |
| 7 | A | `RefreshScheduler`, visibility and focus pause, in-flight cancel, backoff, accumulate buffers, production badge and floor | fake-clock tests for every rule; zero-query-when-hidden test; ring buffer cap test · **Done** (#189) — `RefreshScheduler` with visibility and focus pause, in-flight cancel, serial runs per connection, backoff, accumulate ring buffers and the production badge and 15 s floor |
| 8 | A | Entry points (Chart this result, save as tile, sidebar, palette, shortcuts), tab and `.qvdash.json` tree support, starters, copy as PNG | widget tests; entry points prefill the editor; starters create working files · **Done** — dashboard tab (refresh follows tab visibility and window focus, stops on close), `.qvdash.json` opens from the tree, New dashboard (sidebar, folder menu, palette, ⌘⌥D) with starters, Chart this result from the spool, Save as tile from the editor and the tree, F5 and ⇧F5, copy tile as PNG (macOS pasteboard channel), all gated on `dashboards` |
| 9 | — | Exit e2e, perf runs, docs (`docs/dashboards.md`), ROADMAP status and known gaps, ADR status, plan status | exit criteria recorded and green · **Done** — `make test-e2e-dashboard` passes locally and runs in the CI "Shell + workspace" job; every budget has a number in [`docs/perf/iteration-17.md`](../perf/iteration-17.md#pr-9-budgets-2026-12-14). All pass except the app RSS peak of the 10-minute run: +49.0 MiB in the first minute against +30 MiB, settling at most +18.8 MiB from minute 2 with no trend. Recorded, not optimized; it waits on an owner decision |

Order: S1 runs while PR 0 is drafted (PR 0's ADR 0039 waits on it). After PR 0: PR 1, PR 2, PR 3 start together. PR 4 and PR 5 follow PR 3 (PR 5 also needs the PR 0 stubs and builds on a fake). PR 6 follows PR 5; PR 7 follows PR 5. PR 8 needs 2, 5, 6. PR 9 needs everything. PR 1 and PR 2 may touch `workspace` listing only through PR 0's enum.

## Testing
- **Guard:** the read-only matrix per dialect is the most important suite in the iteration: every write form we can name inside CTEs, subqueries, comments and string literals, plus engine-specific (`SELECT ... FOR UPDATE`, `EXPLAIN ANALYZE` of a write, Postgres `COPY (...) TO PROGRAM`).
- **Core:** caps and truncation, timeout, cancel mid-scan with the statement actually stopped, no leaked goroutines, canary test for logs, Mongo SQL Mode tile.
- **File format:** goldens, byte-stable round trip, unknown keys, future version, hostile JSON (deep nesting, huge numbers), path safety through workspace.
- **App:** goldens per chart type and state in both themes; layout engine property test; scheduler with a fake clock; widget tests with the in-memory repository; a 10,000-point and a 5,000-row table scroll test.
- **Integration (docker):** each SQL engine runs one tile; production-flagged connection test.

## Exit test (PR 9)
`make test-e2e-dashboard`:
1. Start docker Postgres with a seeded `orders` table and a sample workload; create the connection through the app.
2. Through the UI only: New dashboard, add five tiles from the starter saved queries and one hand-picked saved query, set refresh to 5 s, save.
3. Insert rows from a side connection; assert each tile's displayed numbers change within 10 s (read from the tile text summaries).
4. Restart the app; assert same layout, same data, and an unchanged file hash after open.
5. Flag the connection production, try a tile with `DELETE ...`: refused with `NOT_READ_ONLY`, no row removed, no prompt; refresh floor is 15 s.
6. Hide the tab for 30 s: the Postgres `pg_stat_statements` or log count shows zero tile queries.

## Measurements for `docs/perf/iteration-17.md`
S1 comparison; the 12-tile 10-minute run (app and core RSS, goroutines, heap, frame p95); `RunTile` overhead; open time; idle memory against main.

## Risks
- **Read-only guard bypass.** A writing statement slips past the classifier. Mitigation: read-only transaction where the engine has one, a large adversarial matrix, refuse on doubt, and tile queries come from files the user can already run.
- **Refresh load on production.** Many tiles hammer a database. Mitigation: floor, serial per connection, 4 session cap, timeout, late-mark skipping, backoff.
- **Own painters cost more than planned.** Axis ticks, time scales and hover are where charts libraries earn their keep. Mitigation: S1 gate before committing to D2; `fl_chart` fallback.
- **Layout editor complexity.** Drag, resize and collision have many edge cases. Mitigation: a pure, property-tested layout engine kept apart from widgets.
- **Snapshot queries make poor time series.** Without persistence, accumulating tiles lose history on close. Accepted for v1 and said in the tile editor.
- **Memory.** Many tiles holding 5,000 rows each. Mitigation: caps, one `ChartData` per tile released on close, the budget gate above.

## Open questions
- Q1. Should a tile on production run at all without a per-dashboard opt-in? The plan allows it (D5); the alternative is a first-open prompt "this dashboard runs queries on a production connection every N s".
- Q2. Is a dashboard time-range variable (`$__from`, `$__to`) wanted in 1.0? It touches query rewriting per dialect, so it is excluded here.
- Q3. Starters beyond PostgreSQL and MySQL: SQL Server and Mongo (via SQL Mode on `system` collections is not possible; Mongo needs the monitor's own data). Recommend none for now.
- Q4. Should the monitor tab's metrics be pinnable as tiles? It would need a metric source type besides queries; recommend a follow-up after It. 18.
