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
