# Iteration 17 — UI test plan with computer use

**Status:** Draft · 2026-12-13 · Covers what is on `main` at 36d77d0 (S1, PRs 0 to 7).

An agent drives the macOS app with computer use (`mcp__computer-use__app_*`), with shell checks against docker for what the screen cannot show. This is a manual pass. It does not replace `flutter test` or the PR 9 e2e test.

## Blocker: the dashboard UI cannot be reached from the app yet
PRs 3 to 7 built `app/lib/features/dashboard/` (charts, tile editor, grid, refresh scheduler), but no file outside that folder imports it. No sidebar entry, palette action, tab type or `.qvdash.json` handler exists. All of those are PR 8. Until PR 8 lands:
- Phase 1 below runs today. It covers regression and the parts of core that are visible in the app.
- Phase 2 needs PR 8. It is the full dashboard pass.

To test PRs 3 to 7 before PR 8, add a throwaway harness on a branch that is never merged: a `lib/dev/dashboard_harness.dart` entry run with `flutter run -d macos -t`, which opens `DashboardGridCanvas` for one file. Recommendation: build PR 8 first. The harness would duplicate what PR 8 wires up.

## Setup (both phases)
1. Start the databases and seed them:
   ```bash
   docker compose -f dev/docker-compose.yml up -d postgres mysql
   ```
   Postgres is `127.0.0.1:5432`, user, password and database `queravue`, with `pg_stat_statements` on.
2. Build and run the app in profile mode so the frame numbers mean something:
   ```bash
   cd app && flutter run -d macos --profile
   ```
3. Create a workspace root at a scratch folder, `$QV_TEST_ROOT`, outside the repo. Delete it after the run.
4. Computer use:
   - Ask with `request_access` for the Queravue app only. It gets tier "full".
   - Terminal and IDE are tier "click", so do every shell step with Bash, not by typing in a terminal.
   - Prefer `app_ax_find` over pixel reads. Tile text summaries and Semantics labels are the assertions.
5. Evidence:
   - Each step has an id such as `P2-REF-3`. For each step, save a screenshot to the session scratchpad and write a pass, fail or blocked line in `docs/perf/iteration-17-ui-run.md`. Include the build sha.
   - A fail needs the expected result, the actual result and a screenshot path.

Shell helpers used below:
```bash
psql() { docker compose -f dev/docker-compose.yml exec -T postgres psql -U queravue -d queravue -Atc "$1"; }
tile_calls() { psql "select coalesce(sum(calls),0) from pg_stat_statements where query ilike '%$1%'"; }
```

## Phase 1 — runnable on main today
| Id | Step | Expect |
|---|---|---|
| P1-1 | Launch the app. Open Settings → About, or the core status | The core reports protocol 17 and the app starts without error banners |
| P1-2 | Create PostgreSQL, MySQL and SQLite (`dev/demo.sqlite`) connections and run `select 1` in each editor | Results show. PR 1 changed the read-only paths in the MySQL and SQLite engines, so plain execute must still work |
| P1-3 | On MySQL, run `start transaction; select 1;` and leave it open. Then run another statement | Normal editor behaviour, with no "transaction open" refusal. That refusal is only for tiles |
| P1-4 | Copy a starter file into `$QV_TEST_ROOT`: `cp core/internal/dashboard/testdata/full.qvdash.json "$QV_TEST_ROOT"/`. Open the saved-query tree | The tree does not crash or hang. Record whether the file shows, is hidden or shows as unknown. PR 8 decides how it should look, so this is only noted |
| P1-5 | Open the Monitor tab on Postgres. Switch theme light → dark → light | Sparklines still draw. The app theme change does not break the charts' palette source |
| P1-6 | Open a result grid with 5,000+ rows and scroll | No regression against It. 16 |

## Phase 2 — after PR 8 (full dashboard pass)
Order matters: each group builds on the dashboard from the previous one.

### Create and save (PR 2, 5, 8)
| Id | Step | Expect |
|---|---|---|
| P2-NEW-1 | Sidebar → New dashboard. Also try the palette action and its shortcut | An empty dashboard tab opens. Each entry point works |
| P2-NEW-2 | Create from the "PostgreSQL activity" starter on the Postgres connection | Saved `.sql` queries and a `.qvdash.json` appear in the tree. Tiles run and draw within a few seconds |
| P2-NEW-3 | Create the same starter again | The new files get a numbered suffix. The first set is unchanged (compare with `shasum` before and after) |
| P2-NEW-4 | Save. Close the tab. Note `shasum` of the file. Reopen it | Same layout. The hash is unchanged by opening |
| P2-NEW-5 | Edit the file outside the app (change the title with sed), then save in the app | The conflict choice appears. "Keep mine" overwrites; "Reload" shows the outside edit |
| P2-NEW-6 | Set `"format_version": 99` in a copy and open it | Read-only banner. Save is disabled or refused |
| P2-NEW-7 | Add an unknown key `"x_future": 1` at the top level. Open, change the title, save | `x_future` is still in the file, after the known keys |

### Tile editor (PR 5)
| Id | Step | Expect |
|---|---|---|
| P2-ED-1 | Add tile → saved query picker → search by name | The tree filters, and picking one fills the source |
| P2-ED-2 | Inline SQL: `select now() as t, (random()*100)::int as v from generate_series(1,50)`. Run the preview | Preview shows rows. The suggestion is line (timestamp + number) |
| P2-ED-3 | `select 'a' as k, 3 as v union all select 'b', 5`, then `select 42 as v`, then 5 categories + 1 number | Suggestions are bar, KPI and pie, matching the table in the plan |
| P2-ED-4 | `select 1 as v, 2 as v` mapped to y | A clear error naming the duplicate label `v` (ADR 0037 §12), no crash |
| P2-ED-5 | The accumulate toggle on a multi-row query, then on a one-row query | Available only for the one-row query. The editor says history is lost on close |
| P2-ED-6 | Cancel a slow preview (`select pg_sleep(20)`) | Cancel returns within 1 s. `select count(*) from pg_stat_activity where query like '%pg_sleep(20)%' and state='active'` returns 0 |

### Charts (PR 3, 4)
Build one tile of each type: line, line+area, bar vertical, horizontal, grouped, stacked, pie, donut, KPI with unit, delta and thresholds, and table.
| Id | Step | Expect |
|---|---|---|
| P2-CH-1 | Hover each line and bar chart and move along the x axis | The tooltip follows and shows true values, not downsampled ones. Repeat on a 10,000-point line (`generate_series(1,10000)`) |
| P2-CH-2 | Line with nulls: `select g, case when g%10=0 then null else g end from generate_series(1,100) g` | Gaps in the line, never drops to zero |
| P2-CH-3 | Switch theme light ↔ dark | All tiles recolour. No tile re-runs its query: `tile_calls` stays the same |
| P2-CH-4 | "Show as table" on each chart | Same numbers as the chart. Toggling back restores the chart |
| P2-CH-5 | Empty result, all-null result, and failing SQL (`select 1/0`) | Distinct empty, null and error states. The error text is readable and does not include row data |
| P2-CH-6 | Over 5,000 rows (`generate_series(1,6000)`) | The tile says it shows the first 5,000 |
| P2-CH-7 | `app_ax_find` on each tile | The Semantics label has title, latest, min, max and row count, and says when the result is truncated |

### Layout (PR 6)
| Id | Step | Expect |
|---|---|---|
| P2-LY-1 | Drag a tile onto another | It snaps to the 12-column grid. The other tile is pushed down, with no overlap |
| P2-LY-2 | Resize from the corner below 2×2, and past the right edge | Clamped to 2×2 minimum and to 12 columns |
| P2-LY-3 | Select a tile: arrow keys move it; shift+arrow resizes it | Same rules as drag |
| P2-LY-4 | Undo and redo several layout edits | Each step reverts in order. Redo replays them |
| P2-LY-5 | Leave edit mode | Handles are hidden and tiles cannot be dragged |
| P2-LY-6 | Save, restart the app, reopen | Positions are identical |

### Refresh and safety (PR 7, ADR 0038)
| Id | Step | Expect |
|---|---|---|
| P2-REF-1 | Set refresh to 5 s. Insert rows from the shell into the table a tile reads | Each affected tile's text summary changes within 10 s |
| P2-REF-2 | Switch to another tab for 30 s. Read `tile_calls` before and after | No new calls while hidden. Refresh resumes on return |
| P2-REF-3 | Focus another app (Finder) for 30 s | Same: zero calls while the window is unfocused |
| P2-REF-4 | Close the dashboard while a `pg_sleep(8)` tile runs | `pg_stat_activity` shows the statement gone within 1 s |
| P2-REF-5 | One tile with `select 1/0` at 5 s refresh | It backs off (gaps grow 5, 10, 20 s… in `pg_stat_statements` timing or tile status). Other tiles keep refreshing. The last good data stays, dimmed |
| P2-REF-6 | A `pg_sleep(7)` tile at 5 s | It skips the overlapping tick and marks itself "late"; there is never more than one active statement per tile |
| P2-REF-7 | KPI tile with accumulate on a one-row query, 5 s for 2 min | The sparkline grows to about 24 points. Close and reopen → empty again |
| P2-REF-8 | Mark the connection production. Reopen | A production badge shows. The refresh picker offers nothing under 15 s |
| P2-REF-9 | On production: a tile with `delete from orders` and a tile with `with d as (delete from orders returning *) select * from d` | Both are refused with "not read-only". No confirmation prompt. `select count(*) from orders` is unchanged |
| P2-REF-10 | On production: a normal read tile | It runs with no prompt |

### Extras (PR 8)
| Id | Step | Expect |
|---|---|---|
| P2-EX-1 | In a result grid, "Chart this result" | The editor opens prefilled. There is no re-run (`tile_calls` and the query count are the same) |
| P2-EX-2 | "Save as tile to dashboard…" from the SQL editor and from the saved-query context menu | The editor is prefilled with that source |
| P2-EX-3 | Copy a tile as PNG and paste it into Preview (File → New from Clipboard) | An image of the tile appears |

## Outside computer use
These need numbers, not eyes. Take them with the existing scripts during PR 9:
- the 12-tile, 10-minute RSS, heap and goroutine run;
- p95 frame time while four tiles refresh;
- `RunTile` overhead;
- the time to open 12 tiles;
- idle memory against main.

## Exit
- Phase 1 green: main is safe to keep building on.
- Phase 2 green: the PR 9 exit test has a manual twin. File every fail as an issue linked to the PR that owns it (see the PR column above).
