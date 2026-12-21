# Iteration 19 — screen-reader smoke run

**Status: not run yet.** No screen reader was used while making the changes; the
"Observed" columns are for the owner. Automated coverage is described in
[accessibility](../accessibility.md).

Use a release or profile build with one SQL, one MongoDB and one Redis
connection. One pass per platform, mouse untouched. Write `ok` or what was heard.

- macOS: VoiceOver (Cmd+F5), macOS build.
- Windows: Narrator (Win+Ctrl+Enter), Windows build.
- Linux: Orca (`orca`), Linux build on GNOME.

| # | Screen and action | Expected | Observed: VoiceOver | Observed: Narrator | Observed: Orca |
|---|---|---|---|---|---|
| 1 | Connections: Tab through the sidebar | Folder and connection names; "Actions" on menu buttons | | | |
| 2 | Cmd/Ctrl+N, fill the form, Esc | Dialog and field labels read; focus returns | | | |
| 3 | Editor: type, run, Ctrl+Tab | "SQL editor" read; focus leaves the editor | | | |
| 4 | Results grid: arrow keys | Cell values or column names read | | | |
| 5 | Schema tree: Tab, Enter, Shift+F10 | Object names read; menu opens | | | |
| 6 | Users and roles: pick a user | Principal name and grants read | | | |
| 7 | Dashboard: move across tiles | Tile titles read; values reachable | | | |
| 8 | Mongo documents: table view, Up/Down, Enter | "Documents table" read; editor opens | | | |
| 9 | Key-value: select a key | Key name, type and TTL read | | | |
| 10 | History: search, pick an entry, Esc | Statements read; focus returns | | | |
| 11 | Tasks: select a job, toggle it | Job name; "Enable <job>" switch state | | | |
| 12 | MCP approval request arrives | Dialog read; Deny focused; Esc denies | | | |
| 13 | Settings: providers and MCP tabs | Tab names and switches read | | | |
| 14 | Assistant panel: ask and reject | Prompt field and buttons read | | | |
| 15 | Command palette: type, arrows, Enter | Entries and shortcuts read | | | |
