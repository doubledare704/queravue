# ADR 0042 — MCP access policy and write approval

**Status:** Accepted · 2026-12-16 · Proposed 2026-12-15 with owner sign-off on iteration 18 D2 and D3 (option a). Implemented in iteration 18: guard move PR 1a (#198), `mcp_access` and policy PR 1b (#202), settings PR 7 (#203), approvals and `execute` PR 4 (#211), approval dialog and audit tab PR 9 (#212), exit tests PR 10a (#213). User guide: `docs/mcp.md`.

## Context
Serving databases to AI clients must be opt-in per connection, must never touch production and must never write without a person approving the exact statement. Rows returned to a client can carry prompt injection, so the client itself cannot be the one asking for approval. Related: ADR 0013, 0032, 0038, 0041.

## Decision

1. **Per-connection access (D2).** New connection field `mcp_access`: `OFF` (default, the zero value `MCP_ACCESS_UNSPECIFIED`), `READ`, `READ_WRITE` (each write approved). It is stored in the connection config and holds no secret. Production overrides it: a production connection is never listed and every call naming it is refused with `PRODUCTION_REFUSED`, whatever the stored value, including a hand-edited config. Core enforces; the UI only reflects (the toggle is disabled on production with its reason).
2. **Write approval (D3).** `execute` on a `READ_WRITE` connection takes one statement per call, classifies it and queues it as a pending approval sent to the app on `McpService.WatchApprovals`; the app answers with `DecideApproval`. The dialog, and a desktop notification through `internal/notify` when the window is unfocused, shows the client name, connection, full statement and its classification. Timeout is 120 s and means refused. No approver attached means `NO_APPROVER`. There is no "allow always" in v1. Approvals live in memory only and die with core. MCP elicitation is not used: the client being approved would be the one showing the prompt.
3. **Live policy.** A change of `mcp_access` or the production flag takes effect on the next call, including in open sessions.
4. **Revoking.** Setting `OFF` on a connection ends its in-flight MCP calls, pending approvals included.

## Consequences
- The exit criterion "prod-flagged connections are refused" holds by construction in core, not by UI state.
- Writes need the app running; a headless agent can only serve reads.
- `READ` on production is a 1.x question (plan Q1), not a v1 option.

## As built (2026-12-16)
- Revocation is polled: every 2 s core re-reads the connection and resolves a waiting approval as `REVOKED`, and the policy is checked again after a decision, so a revoke racing a click wins (`docs/mcp-bridge.md`).
- At most 20 approvals wait at once; a late watcher first receives everything still pending. `NO_APPROVER` fails at once when no `WatchApprovals` stream is attached.
- The exit test (`make test-e2e-mcp`) covers `PRODUCTION_REFUSED` with a hand-edited config, `NOT_READ_ONLY` on `run_query`, and approve, deny, timeout and no approver on `execute`. The manual Claude Code and Cursor run is not recorded yet.
