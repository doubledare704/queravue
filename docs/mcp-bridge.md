# MCP bridge: `queravued mcp`

MCP clients (Claude Code, Cursor) start `queravued mcp` as a stdio server. It carries each JSON-RPC line to the background agent over `McpService.Session` (ADR 0041, plan D1). Nothing but JSON-RPC goes to stdout; logs go to stderr.

```
claude mcp add queravue -- queravued mcp
```

Flags: `--state-dir`, `--config-dir`, `--secrets` (as for `agent`; tests use them).

- **Agent discovery:** before each connect it runs `agent start --mode=process`, which does nothing when an agent already runs and starts a detached one otherwise. It then reads `agent.json` and `agent.token` from the run dir. If the app owns the core (child mode), the bridge fails with that reason.
- **Agent restart:** when the stream breaks (for example `kill -9`), requests in flight get a JSON-RPC error `-32603`. The next frame redials, starting an agent if needed. The bridge remembers the client's `initialize` and `notifications/initialized` and replays them on the new session, so legacy clients keep working; clients on protocol 2026-07-28 send none and need no replay.
- **Client name:** read in core from request `_meta`, else `initialize.clientInfo`, so it survives the bridge unchanged.
- **Audit:** core appends one NDJSON line per tool call to `mcp-audit.ndjson` in the config dir, rotating (3 files of 4 MiB). `ListAudit` reads them newest first, optionally per connection. A page token counts entries from the oldest retained one, so appends do not shift it; after a rotation it fails with `FAILED_PRECONDITION` and paging restarts.
- **Hello:** reports the `mcp` capability.
