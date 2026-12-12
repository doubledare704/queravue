# ADR 0037 — Dashboard model and file format

**Status:** Accepted · 2026-12-12 · Owner sign-off on iteration 17 D1, D3 and D4 (option a). To be implemented in iteration 17 (PR 2, PR 5 to PR 8).

## Context
Iteration 17 adds dashboards: tiles that chart the result of a saved or inline query, laid out on a grid and refreshed on a timer. Dashboards must be shareable and versioned like saved queries (PRD §6.3 "shared saved queries, dashboards"), and the MCP server of iteration 18 must be able to read them. Related: ADR 0011 (workspace files), ADR 0022 (Mongo SQL Mode), ADR 0038 (tile execution), ADR 0039 (rendering), `docs/plans/iteration-17.md`.

## Decision

1. **Where.** A dashboard is a file `<name>.qvdash.json` in a workspace root, beside the saved queries (D1). `WorkspaceService.ListTree` reports it as `FILE_KIND_DASHBOARD`. It is not stored in the app's config directory.
2. **Core owns the schema.** Only core reads and writes dashboard files, through `DashboardService.LoadDashboard` and `SaveDashboard`, which convert between the typed `Dashboard` message and JSON. The app never parses the file itself, so the app and the MCP server see the same validated model.
3. **Content.** `format_version` (1 in iteration 17), `title`, `description`, `refresh` (the dashboard's default interval) and `tiles[]`. A tile has a stable `id` (unique within the file), `title`, `source`, `chart`, `accumulate`, `refresh_override` and `layout{x, y, w, h}` on a 12-column grid.
4. **Sources (D3).** `source.connection` holds a connection id or name, as saved-query headers do. The query is either `saved_query{path}` or `inline{sql}`. A saved query path is relative to the root that holds the dashboard, so a dashboard and its queries move together between machines and Git clones; root ids are local to a machine and are never written. Only SQL is a tile source: SQL files on SQL engines, and SQL Mode text (ADR 0022) on Mongo connections. `.mongo.js` files and Redis connections are refused as `UNSUPPORTED_ENGINE`, because raw shell scripts can write and Redis has no query to chart.
5. **Accumulate (D4).** A tile may set `accumulate.enabled` for a one-row query. The app then appends each refresh's row, stamped with its `executed_at`, to an in-memory ring buffer of `max_points` (default 120, cap 720) and charts the buffer. The buffer lives only while the dashboard tab is open. Nothing about it is written to the file except the setting.
6. **Stable file.** `SaveDashboard` writes JSON with a fixed key order and two-space indentation, ending in a newline, so diffs stay small. Loading never writes. Loading and saving an unchanged dashboard produces the same bytes.
7. **Versions and unknown keys.** A file with a `format_version` above the one core knows opens read-only: `LoadDashboardResponse.read_only` is set and the app shows a banner, and `SaveDashboard` refuses it as `UNSUPPORTED_VERSION`. Keys that core does not know in a file of a known version are kept: on save, core reads the file it is replacing (the same read that checks the hash), carries its unknown keys over at the same level, and writes them after the known keys in their original order.
8. **No credentials.** A dashboard holds connection references, never credentials, hosts or passwords. A reference that does not resolve on this machine leaves the tile in place with the error `CONNECTION_NOT_FOUND`, and saving keeps the reference unchanged.
9. **Conflicts.** Saves use the workspace hash check (`expected_hash`). A file changed on disk since it was loaded is refused as `CONFLICT` with the current hash, and the app offers the same keep-mine or reload choice as for saved queries. `force` writes regardless.
10. **Limits.** At most 64 tiles per dashboard and 256 KiB per file; a tile is at least 2×2 grid cells and at most 12 columns wide. Breaking a limit is `INVALID` with the field named, and `TOO_LARGE` for the file size.
11. **Starters.** `ListStarters` and `CreateFromStarter` write a ready-made dashboard and its saved queries into a root (PostgreSQL activity and MySQL activity in iteration 17). They never overwrite: an existing name gets a numbered suffix.
12. **Column references.** Chart mappings (`x_column`, `y_columns`, `series_column`, `value_column` and the rest) name result columns by label, the `Column.name` the driver reports. A label that occurs more than once in a result is ambiguous, for example `SELECT a.id, b.id FROM a JOIN b ON …`: the tile editor shows such columns but does not let them be mapped, and a saved tile whose result later has two columns with a mapped label shows an error on the tile naming the label and its count with the fix ("`id` appears 2 times in the result; give each an alias, for example `b.id AS b_id`") instead of picking one. Unmapped duplicates are fine, and a table tile shows every column.

## Consequences
- Dashboards travel with the queries they chart, in Git, with readable diffs.
- The MCP server (iteration 18) can list and read dashboards through the same core code.
- Time series from snapshot queries are lost when the tab closes. A persistent "sample metrics" job is a later candidate, hooked into the task runner registry.
- Two people editing the same dashboard in Git can still conflict at merge time; the stable key order keeps such conflicts local to the tiles they touched.
