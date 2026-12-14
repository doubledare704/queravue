# Iteration 17 — UI run log

Plan: [`../plans/iteration-17-ui-testing.md`](../plans/iteration-17-ui-testing.md).

## Phase 1 · 2026-12-13 · main 36d77d0
Setup:
- Profile build on Apple Silicon, macOS in dark appearance.
- Isolated state: `QUERAVUE_CONFIG_DIR` set to a scratch folder, `QUERAVUE_SECRETS=memory`, `QUERAVUE_WORKSPACE` set to a scratch root, `QUERAVUE_AGENT=off`.
- Docker `postgres` (17.11) and `mysql` (8.4.13).
- Driven with computer use. Flutter text fields ignore background (AX) typing, so form steps need full-screen control.

| Id | Result | Notes |
|---|---|---|
| P1-1 | Pass | The core log reports `protocol: 17`. The status bar shows "Core connected v0.1". No dashboard entry exists in any menu, as expected before PR 8 |
| P1-2 | Pass, with a bug found | PostgreSQL: connection test and query OK. MySQL: test and query OK. SQLite: OK on `demo.sqlite` (3.54.1, `books` = 7), but see bug 1 |
| P1-3 | Pass | MySQL `start transaction; select 1; select version()…` ran all three. The next `select 2` ran normally, with no "transaction open" refusal in the editor |
| P1-4 | Pass (noted) | `full.qvdash.json` is listed in the Workspace tree, dimmed. Double-click does nothing, and there is no crash. The file is byte-identical afterwards. PR 8 owns opening it |
| P1-5 | Partial | The monitor tab connects and its sparklines draw in dark. The app theme follows the macOS appearance (`app.dart` has no in-app switch), so light was not checked: that needs a change to a system setting |
| P1-6 | Pass | 20,000 rows in 34 ms. Scrolled to the end and jumped to row 20,000 with no visible stall. Frame times were not measured |

### Bugs
1. **The app turns grey (build exception) when an absolute path is typed into the SQLite "Database file" field.** Not from iteration 17: the code dates from `7a60df9`.
   - Repro: New connection → SQLite → type `/` into "Database file".
   - Cause: `ConnectionFormController.defaultName` (`app/lib/features/connections/application/connection_form_controller.dart:285`) calls `.last` on the path parts. For `/` the list of parts is empty, so `.last` throws `Bad state: No element`. The whole window is replaced by the error widget, and the app has to be restarted.
   - Workaround: type the path without the leading `/`, then add it.
   - **Fixed** in #190: `defaultName` falls back to the engine name, and a unit test covers `/`.
   - Retested in the app on main 2a4ba7d. Typing `/` keeps the dialog up, and the full path tests OK (SQLite 3.54.1). Saving with no name gives "demo.sqlite".
2. **Minor, not a bug in the app.** When typing into the editor, the `cmd+Return` key event from computer use inserted a newline instead of running the query. The Run button works. Check by hand that `⌘↵` runs a statement before blaming the shortcut.

## Phase 2 · 2026-12-13 · main 214e1bd (PRs 0–8)
The setup was the same as Phase 1, with only docker `postgres`. The data was a scratch table, `qv_ui_orders` (300 rows, then 350), dropped afterwards. The query counts come from `pg_stat_statements`.

| Id | Result | Notes |
|---|---|---|
| P2-NEW-1 | Partial | The palette "New dashboard…" works. The ⌘⌥D shortcut did nothing under computer-use key events, so check it by hand. Refresh dashboard (F5) is listed in the palette |
| P2-NEW-2 | Pass | "PostgreSQL activity" wrote 4 `.sql` files plus the `.qvdash.json`, and all 4 tiles (2 KPI, donut, table) drew within 6 s |
| P2-NEW-3 | Pass | The second create made `postgresql-activity-2*`, and the first set is byte-identical (`shasum -c`) |
| P2-NEW-4 | Pass | Closing and reopening, and also restarting the app, left the file hash unchanged. Dashboard tabs are not restored after a restart (known PR 8 gap) |
| P2-NEW-5 | Pass | After an edit outside the app, ⌘S shows "File changed on disk". Reload shows the outside title. Overwrite writes the app's version (title from the app, interval 10 s) |
| P2-NEW-6 | Pass | `format_version: 99` opens with the banner "newer file format, opened read-only". Save and the interval picker are disabled, and ⌘S leaves the file unchanged |
| P2-NEW-7 | Pass | `"x_future": 1` is still the last key after a save |
| P2-ED-1 | Pass | Search "cache" filters to both starter queries. Picking one fills the title, and the preview suggests a KPI |
| P2-ED-2 | Pass | A timestamp plus a number suggests a line. The area option works |
| P2-ED-3 | Pass | Text plus 2 numbers suggests a bar chart (horizontal and stacked both work). 5 categories plus 1 number suggests a pie (with a donut option). One row suggests a KPI |
| P2-ED-4 | Pass | `select 1 as v, 2 as v`: "`v` appears 2 times in the result; give each an alias" |
| P2-ED-5 | Fail (low) | Accumulate can be switched on for a 5-row query. At run time it silently takes the first row (`accumulate_buffer.dart:77`). The note says one-row only, but nothing stops it |
| P2-ED-6 | Pass | Cancelling a `pg_sleep(20)` preview stops the statement: 0 active in `pg_stat_activity` right after. The old preview result stays on screen |
| P2-CH-1 | Pass | Hover follows the line and shows true values. The tooltip shows the raw double (`88.86229387864073`), not formatted |
| P2-CH-2 | Pass | Null runs break the line |
| P2-CH-3 | Not run | The app follows the macOS appearance |
| P2-CH-4 | Pass | "Show as table" shows NULL cells and "Showing first 5,000 rows (truncated)". Toggling back restores the chart |
| P2-CH-5 | Pass | Distinct states: "No rows", "Query failed · division by zero" (a red card), and the tile error card |
| P2-CH-6 | Pass, wording nit | "Showing first 5,000" appears. The preview header says "showing first 5000 of 5001" for a 6,000-row query; core counts only one row past the cap, so "of 5001" reads as the real total |
| P2-CH-7 | Blocked | Flutter only builds its accessibility tree when an assistive technology is on, so computer use sees only the window buttons. Widget tests cover the labels |
| P2-LY-1 | Pass | Drag snaps to columns. Dropping onto another tile pushes it down, with no overlap |
| P2-LY-2 | Pass | Resize clamps to 2×2 and to the right edge |
| P2-LY-3 | Pass | Arrow keys move and shift+arrow resizes the selected tile |
| P2-LY-4 | Partial | The toolbar Undo and Redo buttons step through edits correctly. **⌘Z and ⇧⌘Z do nothing**: no key binding exists for layout undo |
| P2-LY-5 | Pass | View mode hides the handles and undo, and dragging does nothing |
| P2-LY-6 | Pass | After restarting the app, the layout and the file hash are identical |
| P2-REF-1 | Pass | 50 inserted rows showed on every affected tile within 7 s at 5 s refresh. The KPI delta and the accumulate sparkline updated |
| P2-REF-2 | Pass (second run) | With the tab hidden for 35 s, 0 ui-test queries ran, and the visible starter tab ran each query once (30 s). The first attempt was invalid: see bug 3 |
| P2-REF-3 | Pass | With Finder in front for 30 s, 0 queries ran. Refresh resumed after refocus (11 in 12 s) |
| P2-REF-4 | Pass | Closing the tab during `pg_sleep(7)` left 0 active statements within about 3 s |
| P2-REF-5 | Pass | The failing tile ran at +10 s, +20 s and +40 s while the other tiles kept their 5 s pace |
| P2-REF-6 | Pass | At most 1 active `pg_sleep(7)` statement at any time. Because runs are serial per connection, the slow tile also slowed every other tile to about 1 run per 12 s |
| P2-REF-7 | Partial | The sparkline grows, and the history resets on reopen. The 120-point cap was not observed |
| P2-REF-8 | Partial | After reopening, the badge reads "Production · 15s min" and the tiles run every 15 s. **A dashboard already open when the flag is set keeps the 5 s refresh and shows no badge.** The picker still shows the saved "5 s" and lists it, while hiding "10 s" |
| P2-REF-9 | Pass | `delete …` and `with d as (delete … returning *) select …` are both refused with "a tile runs only a read statement…", with no prompt. The row count is unchanged (350) |
| P2-REF-10 | Pass | Read tiles on the production connection ran with no prompt |
| P2-EX-1 | Pass | "Chart this result" opens the editor prefilled, with a pie suggestion and the preview from the spool. `pg_stat_statements` calls stayed at 1 (no re-run). "Add tile to dashboard" lists the open dashboards plus "New dashboard…" |
| P2-EX-2 | Pass | The saved-query menu "Save as tile to dashboard…" prefills the title, connection and path. The dialog title says "Edit tile" for a new tile |
| P2-EX-3 | Pass | "Copied as PNG". The clipboard holds a 724×228 PNG of the tile, including its edit-mode header buttons and resize grip |

### Bugs and gaps (Phase 2)
3. **High: the core was declared lost and restarted while it was healthy.** Unreproduced.
   - Neither the app nor the core logged anything from 18:48:32 to 18:51:12. The next line is `core lost: no heartbeat for 0:00:03`, and a new core pid starts.
   - This started right after switching from the 5 s ui-test tab to a starter tab that had been hidden for minutes.
   - The pattern fits the UI isolate stalling for about 2.5 min. The heartbeat check then fired late, judged the core dead and replaced it.
   - Result: open sessions were lost (`RunTile` NotFound). With in-memory secrets every tile then failed authentication; with the keychain only the sessions would be lost.
   - A second identical tab switch did not stall.
   - Next step: run in profile with the DevTools timeline, and log when the heartbeat timer itself was late.
   - **Hardened** in #192: when the watchdog fires later than one heartbeat interval past its deadline, the UI isolate stalled, so the supervisor logs `core watchdog fired <lag> late; re-probing the core` and calls `Hello` before it declares the core lost. A unit test covers the late timer, with a live and with a hung core. Root cause still unknown: the tab-switch path (scheduler resume, accumulate buffers) has no unbounded work, so look for the lag line in the next run.
4. **Medium: setting the production flag does not reach an open dashboard.** It keeps its interval, below the 15 s floor, and shows no badge until it is reopened.
   - **Fixed** in #192: the scheduler re-reads its connections whenever they change, so the badge and the 15 s floor apply at once. The picker shows the floor instead of a lower saved value.
5. **Medium: ⌘S sometimes does not save.** This happened after a tile was added through "Chart this result" from a query tab: ⌘S did nothing several times, even after clicking the canvas. The toolbar Save worked, and ⌘S worked again after the interval menu was used.
   - Cause: tabs live in an `IndexedStack`, so the hidden query tab's editor kept focus and swallowed ⌘S.
   - **Fixed** in #192: a dashboard tab takes focus when it is shown or clicked. A widget test repeats the "Chart this result" path.
6. **Low: no keyboard shortcut for layout undo and redo.** AGENTS.md says every main action has a shortcut.
   - **Fixed** in #192: ⌘Z and ⇧⌘Z in edit mode, scoped to the dashboard tab so text fields keep their own undo, plus palette entries "Undo/Redo layout change".
7. **Low: accumulate is allowed on multi-row queries** and silently uses the first row.
   - **Fixed** in #192: the toggle turns on only after a one-row preview, save is blocked otherwise, and at run time a multi-row result is a tile error instead of the first row.
8. **Nits:**
   - The tooltip shows the raw double.
   - The "of 5001" truncation wording.
   - The tile editor is titled "Edit tile" for new tiles.
   - "Horizontal" wraps in the bar options.
   - The sidebar "Workspace" header wraps to "Works pace".
   - The copied PNG includes the edit controls.
   - A cancelled preview leaves the old result on screen.
   - Removing a tile has no confirmation (undo exists).
   - **Fixed** in #192, all but the last: tooltips round values (`88.86`), the preview says "showing the first 5000; more rows were cut", a prefilled tile is titled "New tile", the bar options wrap as whole buttons, the "Workspace" header stays on one line, Copy as PNG captures only the chart, and Cancel clears the preview. Tile removal still has no confirmation.

## Phase 3 · retest after PR 192 · 2026-12-13 · main 9658618
Profile build, isolated state (`QUERAVUE_SECRETS=memory`, scratch config and workspace), docker `postgres` only. The data was a scratch table, `qv_ui_orders` (300 rows), dropped afterwards. The counts come from `pg_stat_statements` and from the core's `tile run` log lines.

| Id | Result | Notes |
|---|---|---|
| Bug 4 | Pass | With a 5 s dashboard open, Edit → Production showed the badge "Production · 15s min" at once, and the picker read 15 s. Each tile ran 4 times in 60 s. Turning the flag off again restored "5 s" with no reopen, and the badge went away |
| Bug 5 | **Fail (partial)** | After "Chart this result" → "Add tile to dashboard", ⌘S did **not** change the file (`shasum` identical) on 2 of 2 tries, pressed 2 times in a row, and also not after clicking the dashboard tab label. Clicking an empty spot of the canvas and then pressing ⌘S saved. See new bug N1 |
| Bug 6 | Pass | ⌘Z and ⇧⌘Z undo and redo an arrow-key tile move in edit mode. In the tile editor, ⌘Z in the title field undid text only (the layout did not change). The palette lists "Undo layout change · ⌘Z in a dashboard in edit mode". Not checked: the "Redo layout change" palette entry |
| Bug 7 | Pass | A 5-row preview leaves the accumulate toggle disabled. A 1-row preview enables it |
| Nit: tooltip rounds | Pass | `random()*100` shows `r: 31.73`. A `numeric(8,2)` column was already short, so only the double case proves it |
| Nit: truncation text | Pass | `generate_series(1,6000)`: "5000 rows (showing the first 5000; more rows were cut)". No "of 5001" |
| Nit: prefilled title | Pass | "Chart this result" opens a dialog titled "New tile" |
| Nit: wrapping | Pass, note | "Horizontal" stays on one line. The "Workspace" header does not wrap, but at the default sidebar width the Workspace panel header shows "Wor…" (clipped) |
| Nit: Copy as PNG | Pass | The clipboard PNG (753×193) holds only the KPI chart area. It still includes the small show-as-table icon, with no edit buttons or resize grip |
| Nit: Cancel clears preview | Pass | Cancelling a running `pg_sleep(20)` preview empties the preview pane. `pg_stat_activity` shows 0 active |
| Bug 3 | No repro | About 16 minutes of use (22:24 to 22:41) on a 5 s dashboard. That included tab switches between the dashboard, two starter dashboards and a query tab, and spells of 3 to 4 min with the dashboard hidden and one of about 3 min on a starter tab. `core lost`: 0. `core watchdog fired`: 0 lines. The core pid did not change. This is a weak negative, since the Phase 2 stall was seen only once |
| Reg: starter create | Pass | "PostgreSQL activity" wrote 4 `.sql` files and the `.qvdash.json`. All 4 tiles drew |
| Reg: starter twice | Pass | The second create wrote `postgresql-activity-2*`. `shasum -c` on the first set is all OK |
| Reg: hidden tab pause | Pass | With the tab hidden for about 40 s there were no tile runs (22:20:53 → 22:21:37). Refresh resumed on return |
| Reg: window unfocused | Pass | After ⌘H (hide) for about 35 s there were no runs (22:21:52 → 22:22:28). Refresh resumed after reopening. Finder was not granted, so hiding the app was used to lose focus |
| Reg: close cancels `pg_sleep` | Pass | A `pg_sleep(40)` tile was active (1). After closing the tab it was 0 within 1 s |
| Reg: failing-tile backoff | Pass | After the production flag was cleared, a `1/0` tile ran at gaps of about 20 s, then 40 s, while the other tiles stayed at 5 s |
| Reg: production refuses `delete` | Pass | `delete from qv_ui_orders where false` is refused in the tile editor preview: "a tile runs only a read statement…". Run as a saved tile with the data-changing CTE form: not re-run in this phase (covered in P2-REF-9) |
| Reg: layout survives restart | Pass | After killing and relaunching the app, the opened `t3` shows the same positions and the hash is unchanged. The tiles then showed auth errors, as expected: secrets were in memory only |

### New bugs and gaps (Phase 3)
N1. **Medium: ⌘S still does nothing in a dashboard tab that was reached from "Add tile to dashboard".** This is the PR 192 fix for bug 5, and it did not hold in the real app.
   - Repro:
     1. Open a dashboard in edit mode, and a query tab on the same connection.
     2. In the query tab, run a query and press "Chart this result", then "Save tile" → pick the dashboard. The tile appears in the dashboard.
     3. Press ⌘S, twice if you like. `shasum` of the `.qvdash.json` stays the same, and the title keeps its unsaved state.
     4. Click an empty spot on the dashboard canvas and press ⌘S. The file now changes.
   - Expected: ⌘S saves in step 3. Clicking the dashboard tab label does not help either.
   - Not ruled out: computer-use key events missing the right focus node. The same key after a canvas click does work, and ⌘Z worked straight after clicking a tile, so the shortcut itself is fine. Retry by hand before fixing.
N2. **Low: closing a dashboard tab with unsaved edits asks nothing.** A tile added to an unsaved dashboard was dropped on close (the `slow` tile never reached the file). Same for the unsaved interval change made before it.

### Fixes after Phase 3 (uncommitted, same checkout)
Checked in a rebuilt profile app unless noted.
- **N1 (⌘S):** the dashboard tab now re-asks for focus on the next two frames after it is shown. Chart this result → add tile → ⌘S saved without a canvas click: **Pass**.
- **N2:** closing a dashboard with unsaved changes asks Save, Discard or Cancel (close button, tab menu, ⌘W). The dialog appeared in the app: **Pass**. Clean dashboards close without asking (also checked in the app: no prompt).
- **Tile removal** asks for confirmation. In the app: Cancel keeps the tile, Remove removes it.
- **Workspace header:** the panel title is gone (the sidebar toggle already says "Workspace"), so nothing is clipped. Checked in the app.
- **Copy as PNG:** the show-as-table icon is hidden while the tile is captured. The clipboard PNG (753×193) holds only the value, and the icon is back on screen afterwards. Checked in the app.
- **Dashboard tabs after restart:** saved in `.queravue/layout.json` and reloaded. The tab was back after a relaunch: **Pass**.
- **Still open:** bug 3 root cause (not reproducible), serial runs per connection (by design), and the shortcuts ⌘⌥D and ⌘↵, the theme switch and chart accessibility labels, which computer use can't verify.
- `flutter analyze` is clean. `flutter test`: only the 4 explain golden tests fail, by 2 to 10 pixels, in views this change does not touch.
