# MCP server

Decisions: [ADR 0041](adr/0041-mcp-server-transport-and-tools.md) (transport and tools), [ADR 0042](adr/0042-mcp-access-policy-and-write-approval.md) (access policy and write approval), [plan](plans/iteration-18.md). Bridge and approval internals: [mcp-bridge.md](mcp-bridge.md). Measurements: [Iteration 18](perf/iteration-18.md). The in-app assistant is separate: [assistant.md](assistant.md).

AI clients such as Claude Code and Cursor can list your connections, read schemas and run read queries through Queravue, under the same read-only rules as dashboard tiles. Core runs the server; `queravued mcp` is a stdio bridge with no policy of its own. The app shows the MCP settings when `Hello` reports `mcp`.

## Set up

1. In the app, open **Assistant and MCP settings** (⌘,) and set **MCP access** on each connection you want to serve. The default is `OFF`.
2. Register the bridge with your client. **MCP setup** in the same dialog shows both snippets with the real binary path.

Claude Code:

```bash
claude mcp add queravue -- queravued mcp
```

Cursor, in `~/.cursor/mcp.json`:

```json
{
  "mcpServers": {
    "queravue": {
      "command": "queravued",
      "args": ["mcp"]
    }
  }
}
```

Use the full path to `queravued` when it is not on the client's `PATH`. The bridge finds the background agent, starting it in process mode when none runs, so reads work with the app closed. If the app owns the core instead, the bridge reports that.

## Access per connection

| `mcp_access` | Listed | `run_query`, `describe_schema`, `explain_query` | `execute` |
|---|---|---|---|
| `OFF` (default) | no | `ACCESS_DENIED` | `ACCESS_DENIED` |
| `READ` | yes | yes | `ACCESS_DENIED` |
| `READ_WRITE` | yes | yes | yes, after a person approves |

**Production is never served.** A production-flagged connection is not listed and every call naming it fails with `PRODUCTION_REFUSED`, whatever the stored value, including a config file edited by hand. Core enforces this; the app only disables the toggle and says why. A change of access or of the production flag applies on the next call, in open sessions too, and setting `OFF` ends the connection's in-flight calls.

## Tools

Errors are MCP tool errors with a `kind` and a hint.

| Tool | Does | Bounds |
|---|---|---|
| `list_connections` | id, name, engine, access level of what you may use | none |
| `describe_schema` | tables or collections with columns, keys, indexes; filter by `schema` and `pattern` | 100 tables a page; `next_cursor` goes back as `cursor` |
| `run_query` | one read statement; on MongoDB SQL Mode text or a `find` or `aggregate` | 200 rows by default, 1,000 at most; reply 256 KiB; cells cut to 4 KiB; 30 s timeout. A client may ask for less, never more. |
| `explain_query` | the engine's estimated plan of one read query; it does not run | cut to fit the reply |
| `execute` | one statement that changes data or schema | listed only while some connection is `READ_WRITE`; waits up to 120 s for approval |

`run_query` reuses the dashboard tile path: exactly one statement classified as a read, an engine read-only context or a verified read-only account, and the bounds above. A write is refused with `NOT_READ_ONLY`. Engines with neither a read-only context nor a verified account (DuckDB, for one) are refused with `READ_ONLY_UNAVAILABLE`. On MongoDB the pipeline allowlist refuses `$out`, `$merge`, `$function`, `$accumulator` and `$where` at any nesting. Redis is not served.

Other error kinds: `CONNECTION_NOT_FOUND`, `QUERY_FAILED`, `INVALID_ARGUMENTS`, `TIMEOUT`.

## Write approvals

`execute` needs the Queravue app. Each call queues the exact statement and the app shows a dialog with the client name, connection, full statement and its classification (`write` or `ddl`); a desktop notification names the client and connection, never the statement, when the window is unfocused. Rows a client reads can carry prompt injection, so the client never approves its own write.

- **Approve** (⌘⌥Y) runs it on a fresh connection and replies with `rows_affected`. **Deny** (⌘⌥K or Escape) refuses it with `DENIED`. **Show pending** (⌘⌥L) reopens the dialog after "Decide later".
- **120 s** without an answer refuses with `TIMEOUT`.
- **`NO_APPROVER`:** no app is attached to `WatchApprovals`, so the call fails at once. Writes need the app running; a headless agent only serves reads.
- **`REVOKED`:** lowering access below `READ_WRITE` or flagging the connection production while a request waits resolves it as refused, and the policy is checked once more after a click, so a revoke racing an approval wins.
- No "allow always". Approvals live in memory and die with core.

## Audit and history

Every call, refused or not, appends one line to `mcp-audit.ndjson` in the config dir (3 files of 4 MiB, rotating): time, client name, tool, connection id, classification, outcome, rows, duration and a statement fingerprint. No statement text and no values. The **MCP audit** tab pages `ListAudit` newest first, optionally per connection. The statement text goes to query history with source `mcp` and the client name, as local history already stores query text.

## Known limits

- Stdio only. Loopback HTTP is not offered.
- Each client gets its own `queravued mcp` process, about 40 MiB RSS apart from the agent; an idle client costs the agent about 1.5 MiB.
- Mongo has no engine-enforced read-only context. Safety rests on `find` or `aggregate` only plus the stage allowlist.
- No saved queries or dashboards over MCP.
- The manual run with real Claude Code and Cursor is recorded in `perf/iteration-18-mcp-run.md` once someone does it; until then only the Go-client exit test (`make test-e2e-mcp`) covers the client side. Claude Code 2.1.346 handshook with the spike in S1.
