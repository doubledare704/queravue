# Explain plans

Behaviour of the plan view and `ExplainService` (Iteration 14, ADR 0026). Engine formats and goldens are in [engines/explain-plans.md](engines/explain-plans.md).

## What it does
- **Estimate** asks the planner for its plan; nothing runs. It is always available.
- **Analyze** runs the statement and adds actual rows, loops and time per node. `GetExplainOptions` says which modes a session supports, so the app never checks an engine id.
- Every engine's native plan is parsed into one tree (`PlanNode`): normalised operation, the engine's own label, object and index, estimated and actual figures, an I/O figure and extra `StatEntry` rows. Mongo adds rejected plans and per-shard subtrees; the native plan stays available in the Raw tab.
- Core derives self time, share of the total and the misestimate factor, so the app only draws.

## Findings
Core marks nodes with hints. They are never rewrites.

| Finding | Meaning |
|---|---|
| `HOTTEST_NODE` | Largest self time when analysed, otherwise largest cost |
| `FULL_SCAN_LARGE` | Scan of a table or collection with more than 10,000 rows |
| `NO_INDEX_FOR_FILTER` | A scan filters on columns that no index of the table leads with (checked against `ListIndexes`) |
| `MISESTIMATE` | Actual and estimated rows differ by a factor of 10 or more |
| `SORT_SPILL` | A sort spilled to disk or sorted more than 100,000 rows in memory |

## Where to start it
Explain (`F7`) and Explain analyze (`Shift+F7`) in the SQL editor, the Mongo shell (one literal `find` or `aggregate` call), the document filter bar, the pipeline builder, SQL mode for Mongo (the generated MQL), the query history, and the **Explain** button on a slow-query row in the monitor tab. All of them open a plan tab with its own session, so the editor's session stays free. Cancel appears after 300 ms and calls `QueryService.Cancel`.

A slow-query row whose text has only placeholders (`$1`, `?`) and no sample opens the SQL editor with a notice instead, because the app cannot know whether core accepts a generic plan. Rows that carry a sample (MySQL, SQL Server, Mongo) or a placeholder-free text open the plan view directly.

## Safety
- Estimate never runs the statement.
- Analyze of a read runs as is. Analyze of a write needs `confirmed` on every connection and runs inside a transaction that is always rolled back (Postgres, CockroachDB, SQL Server, MySQL family on InnoDB). Engines without that, and any DDL, refuse with `UNSUPPORTED`.
- On a connection flagged production, any Analyze needs `confirmed`, because it puts real load on the server.
- Mongo `explain` with `executionStats` on `update` and `delete` does not write.
- Analyzed statements enter the query history as the user wrote them. Query text is shown, never logged.

## Reading a plan
- **Tree** shows rows with cost and time bars; **Graph** reuses the diagram canvas (pan, zoom, SVG and PNG export). A finding in the list selects its node.
- The details pane shows loops, rows (estimated and actual), I/O and the engine's own figures such as the filter or sort key.
- Estimate mode has no time, so `HOTTEST_NODE` follows each node's own cost (its cost minus its children's) there, and a parent such as a Gather Merge can win on the cost the planner gives it. Analyze the statement to see where the time went; the exit test asserts on analysed plans for that reason.

## Plan files
- **Save plan…** (palette, or `Cmd/Ctrl+S` in a plan tab) writes the shown plan to a `*.plan.json` workspace file. The default path is `plans/<statement>.plan.json` in the first workspace root; folders are created as needed, and an existing file is replaced only after a confirmation.
- **Open plan…** (`Cmd/Ctrl+F7`) lists the `*.plan.json` files in each root's `plans/` folder and accepts any other workspace path. Clicking a `*.plan.json` in the workspace tree opens it too.
- **Compare with another plan…** (button in the plan viewer, saves an unsaved plan first) and **Compare plans…** (palette, asks for both files) show two saved plans side by side. Nodes match by operator name, table and index; children match by that key, so a reordered join still lines up; unmatched subtrees are whole added or removed blocks; cost, rows and time deltas show on matched nodes that report the figure in both plans. Plan files now record the connection's engine id and plans of different engines are refused; older files without one fall back to a family guess (MongoDB, SQL Server, text-format SQL, other SQL). Scans of one table are told apart by their `alias`; siblings that still share a key are paired in order without deltas. Rows and time are per-loop figures times loops, and a loops delta is shown. Only the winning plan is compared. Esc closes the view; arrows, PageUp/PageDown, Home and End scroll.
- An opened file shows in a read-only plan tab that reuses the plan view. It opens no session, runs nothing and offers no Estimate, Analyze or Cancel. Opening the same file again focuses its tab. Plan tabs live in a connection's tab bar, so the file borrows the selected connection (or the first one) as its host. Plan tabs are not restored after a restart.
- The file is JSON: `format` (`queravue.plan`), `version` (1), `mode` (the `ExplainMode` name), `target` (the `ExplainTarget`) and `plan` (the `Plan`), both in the protobuf JSON mapping. No credentials or connection details are stored; the query text is.
- A file that is not JSON, has another `format`, a different `version`, an unknown mode, or a missing or malformed plan is refused with a message naming the file. Unknown fields inside `target` and `plan` are ignored, so additive contract changes keep old files readable.
- Side-by-side compare of two plans is not built yet (iteration 16).

## Known limits
See "Known gaps" in the ROADMAP entry for iteration 14. In short: plans cannot be compared side by side yet. ClickHouse and Oracle offer estimates only, and DuckDB and ClickHouse plans have no costs, so their estimates show no hottest node.
