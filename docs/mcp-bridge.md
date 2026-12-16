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

## Write approvals (`execute`)

`execute` exists on `READ_WRITE` connections only (ADR 0042). `READ`, `OFF` and production connections are refused before anything is queued.

1. Core checks the access, connects once to learn the dialect, requires exactly one statement, and classifies it (`read`, `write`, `ddl`). With no `WatchApprovals` stream attached it fails at once with `NO_APPROVER`.
2. The statement joins an in-memory queue (at most 20 pending) and every watcher receives it with client name, connection, full statement, classification and `expires_at`. A watcher that attaches later first receives everything still pending. A desktop notification names the client and connection but never the statement; at most one per 10 s.
3. The call blocks until `DecideApproval` (first decision wins; the other gets `applied = false`), 120 s (`TIMEOUT`, refused), the client cancelling (`CANCELLED` event), or revocation: every 2 s core re-reads the connection, and lowering `mcp_access` below `READ_WRITE` or flagging it production resolves the approval as `REVOKED`. The policy is checked once more after an approval, so a revoke racing a click still wins.
4. An approved statement runs on a fresh connection with the plain executor (the read-only executor `READ` uses is not used) and replies with `rows_affected`; returned rows are discarded.

### App side

`features/mcp/application/approvals_controller.dart` attaches `WatchApprovals` while Hello lists `mcp` and keeps the queue at app level, so it survives tab switches. When the stream ends (core drops a slow watcher with `Aborted`) the queue is cleared and the stream re-attaches with backoff; the fresh snapshot rebuilds the queue. A request resolved elsewhere stays in the dialog as a notice until dismissed. `applied = false` shows "someone else decided first". One dialog shows the head of the queue; Escape denies; shortcuts `mcp.approve`, `mcp.deny` work only while the dialog is open, and `mcp.approvals.show` reopens it after "Decide later". The audit tab pages `ListAudit` with its token.

Audit and history record every outcome like the read tools; the audit line holds only the statement fingerprint. Approvals die with core, and there is no "allow always".
