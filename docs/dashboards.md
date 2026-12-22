# Dashboards

Decisions: [ADR 0037](adr/0037-dashboard-model-and-file-format.md) (model and file), [ADR 0038](adr/0038-tile-execution-safety-and-refresh.md) (tile runs, safety, refresh), [ADR 0039](adr/0039-chart-rendering.md) (charts), [plan](plans/iteration-17.md). Measurements: [Iteration 17](perf/iteration-17.md). Manual UI runs: [run log](perf/iteration-17-ui-run.md).

A dashboard is a grid of tiles. Each tile runs one read query and draws its result as a line, bar, pie, KPI or table. The app shows dashboards when `Hello` reports `dashboards`.

## Using it

- **New dashboard:** sidebar, a workspace folder's menu, the palette ("New dashboard…") or ⌘⌥D. Start empty or from a starter. The PostgreSQL activity and MySQL activity starters write their saved queries and the dashboard file into the workspace, so a working dashboard takes one click.
- **Add a tile:** the toolbar's add button, "Save as tile to dashboard…" from the SQL editor or a saved query's menu, or "Chart this result" in the result grid. "Chart this result" uses the rows already in the result (the first 5,000) and does not run the query again.
- **Tile editor:** pick a saved query (searchable tree) or type inline SQL, run a preview, and pick a chart. The editor suggests a chart from the column kinds: a timestamp and a number give a line; text and a number give a bar; up to 8 categories and one number give a pie; one row of numbers gives a KPI.
- **Layout:** in edit mode, drag a tile to move it and drag its corner to resize. Tiles snap to 12 columns of 80 px rows and push others down rather than overlap; the smallest tile is 2×2. Arrow keys move the selected tile and shift+arrow resizes it. ⌘Z and ⇧⌘Z undo and redo layout edits. View mode hides the handles.
- **Refresh:** the toolbar's interval picker sets the dashboard default; a tile may override it. F5 refreshes every tile now, ⇧F5 turns auto-refresh off or back on.
- **Save:** ⌘S or the toolbar button. Closing a dashboard with unsaved edits asks Save, Discard or Cancel. Removing a tile asks first.
- **Other:** "Show as table" on any chart, and Copy as PNG on a tile (macOS, Windows and Linux; native clipboard code in each runner).
- Dashboard tabs come back after a restart, like other tabs.

## File format

A dashboard is `<name>.qvdash.json` in a workspace root, next to the saved queries it uses, so it is shared and versioned with them. Core reads and writes it; the app never touches the file directly.

```json
{
  "format_version": 1,
  "title": "Orders",
  "description": "",
  "refresh": { "interval_seconds": 5 },
  "tiles": [
    {
      "id": "orders-kpi",
      "title": "Orders",
      "source": {
        "connection": "local-pg",
        "saved_query": { "path": "queries/orders.sql" }
      },
      "chart": { "kpi": { "value_column": "orders", "unit": "", "show_delta": true } },
      "layout": { "x": 0, "y": 0, "w": 3, "h": 2 }
    }
  ]
}
```

- **Source:** `connection` is a connection id or name, as in saved-query headers. The query is `saved_query.path` (editing the saved query changes the tile) or `inline.sql`. No credentials are ever stored. A connection missing on this machine shows "connection not found" and keeps the reference.
- **Chart:** one of `line` (`x_column`, `y_columns`, `series_column`, `area`), `bar` (`category_column`, `value_columns`, `series_column`, `orientation`, `mode`), `pie` (`label_column`, `value_column`, `donut`), `kpi` (`value_column`, `unit`, `show_delta`, `show_sparkline`, `thresholds`) or `table` (`columns`).
- **Optional per tile:** `accumulate` (`enabled`, `max_points`) and `refresh_override` (`interval_seconds`).
- **Stable on disk:** keys are written in a fixed order with two-space indentation, so diffs stay small. Opening a dashboard never rewrites the file. Unknown keys of a known version survive a save. A newer `format_version` opens read-only with a banner.
- **Conflicts:** a save checks the file's hash. If the file changed on disk, the app offers keep mine or reload, as for saved queries.
- **Limits:** 64 tiles and 256 KiB per file.

## What a tile may run

- **Reads only.** A tile runs exactly one statement, and it must be a read. Writes hidden in a CTE, `SELECT … INTO`, `FOR UPDATE`, `CALL`/`EXEC`, `COPY` and multiple statements are refused as "a tile runs only a read statement". A query the classifier cannot prove is a read is refused, never confirmed.
- **The database enforces it too.** Each run sits inside the engine's read-only context: `BEGIN READ ONLY` on PostgreSQL and CockroachDB, `START TRANSACTION READ ONLY` on the MySQL family, `query_only` on SQLite, `readonly = 1` on ClickHouse. A function that writes therefore fails even when the text looks like a `SELECT`. The engine table is in ADR 0038 §3.
- **Sources:** SQL on SQL engines and SQL Mode on MongoDB. Raw `.mongo.js` scripts and Redis cannot feed a tile.
- **Bounds:** at most 5,000 rows and 2 MiB per run; past either, the tile shows "showing the first 5,000". Aggregate in SQL. Timeout 30 s (10 s on production).
- **Privacy:** core logs the tile id, row count and duration, never SQL or values. Tile runs are not written to query history.

## Refresh rules

- Intervals: off, 5 s, 10 s, 30 s, 1 min, 5 min.
- A dashboard queries only while its tab is visible and the window has focus. A hidden tab, an unfocused window or a closed dashboard runs nothing, and closing cancels any statement in flight.
- One run in flight per tile; a tick that finds the last run still going is skipped and the tile is marked late.
- Runs on the same connection are serial, over one session per connection per dashboard. At most 4 sessions run at once. A dashboard's sessions close 30 s after its tab closes.
- A failing tile keeps its last good data, dimmed, with the error. It waits 2× longer after each failure, up to 5 min. The other tiles keep their pace.
- **Accumulate:** a one-row query can append each refresh to an in-memory series (120 points by default, up to 720) for a sparkline or line. The series is lost when the dashboard closes.

## Production connections

- A tile on a connection flagged production runs reads with no confirmation prompt, because the guard and the engine context mean it cannot change data.
- Where the engine has no read-only context it can enforce, a production tile runs only on a verified read-only account (SQL Server, Oracle) and otherwise fails with "read-only unavailable"; DuckDB production tiles are refused.
- A dashboard with a production tile refreshes at most every 15 s and shows a "Production · 15s min" badge. Setting or clearing the flag applies at once to an open dashboard.
- The same SQL run from the editor still asks for confirmation as before (ADR 0013).

## Known gaps

- **False "core lost" restart.** Once in the manual runs, the app declared a healthy core lost and restarted it after the UI stalled for about 2.5 min, which dropped open sessions. PR 192 made the watchdog re-check the core before giving up; the root cause is still unknown. A draft of the exit test also hit a "core lost" once, 1 s after launch (see the perf log).
- **Serial runs per connection.** A slow tile delays every other tile on the same connection (by design, to protect the database). Put slow queries on their own connection or a longer interval.
- **Not checked by hand yet:** ⌘⌥D (New dashboard), ⌘↵ in the editor, the light theme (the app follows the macOS appearance), and the chart screen-reader labels. Computer use cannot send those keys reliably or see Flutter's accessibility tree; widget tests cover the labels.
- No query parameters, dashboard time range, alerts or history kept across restarts.
