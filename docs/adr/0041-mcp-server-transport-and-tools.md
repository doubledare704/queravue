# ADR 0041 — MCP server: transport and tools

**Status:** Accepted · 2026-12-16 · Proposed 2026-12-15 with owner sign-off on iteration 18 D1 and D7 (option a); §1 and §5 updated with the spike S1 result (#200). Implemented in iteration 18: tools PR 2 (#206), transport and bridge PR 3 (#207), `execute` PR 4 (#211), app PR 7 (#203) and PR 9 (#212), exit tests PR 10a (#213), measurements PR 10b (#214). User guide: `docs/mcp.md`; internals: `docs/mcp-bridge.md`.

## Context
AI clients such as Claude Code and Cursor should be able to list connections, read schemas and run read-only queries through Queravue, under the same safety rules as dashboard tiles (ADR 0038). Clients start MCP servers as a stdio child process. Core already runs as a long-lived background agent with a descriptor and a token file (ADR 0028, 0029). Related: ADR 0022, 0026, 0028, 0029, 0033, 0038, 0042.

## Decision

1. **Transport (D1).** The MCP server runs inside core (the agent or an app-spawned core). `queravued mcp` is a stdio bridge with no policy: it finds the agent through `agent.json` (starting it with `agent start --mode=process` if none runs), authenticates with the token file and pipes JSON-RPC frames over the gRPC bidi stream `McpService.Session`. One bridge process is one MCP session. The client name comes from the per-request `_meta["io.modelcontextprotocol/clientInfo"]`, falling back to `initialize.clientInfo` for clients on protocol 2025-06-18; clients on the sessionless protocol 2026-07-28 (e.g. Claude Code 2.1.346) send no `initialize`. It is shown in approvals and audit. The bridge survives an agent restart: it reattaches, fails the in-flight call and keeps the stdio session. Clients configure one command, e.g. `claude mcp add queravue -- <path>/queravued mcp`. Loopback HTTP is a later addition if a client needs it.
2. **Tools.** `list_connections`, `describe_schema` (pages of 100 tables, filtered by name pattern), `run_query`, `explain_query` (estimate only) and `execute` (advertised only when at least one connection is `READ_WRITE`, ADR 0042). Input schemas are strict JSON Schema; errors are MCP tool errors with a kind and a hint.
3. **`run_query` reuses the tile path.** Guard, engine read-only context or verified read-only account, bounds and cancel, as in ADR 0038. Bounds: 200 rows by default, 1,000 max, 256 KiB per reply, cells cut to 4 KiB, 30 s timeout; a client may ask for less, never more. DuckDB and engines with neither a read-only context nor a verified account are refused as in ADR 0038. Mongo (D7) accepts SQL Mode text and a native `find` or `aggregate` with a stage allowlist (no `$out`, `$merge`, `$function`, `$accumulator`, `$where`, at any nesting). Redis is out of v1.
4. **Audit.** Every call is written to `mcp-audit.ndjson` (rotating, `agent.OpenRotatingFile`): time, client, tool, connection id, classification, outcome, rows, duration, statement fingerprint. No statement text and no values. The statement text goes to query history with source `mcp` and the client name, which already stores query text locally.
5. **Library.** The official MCP Go SDK, `github.com/modelcontextprotocol/go-sdk` v1.9.1 (Apache-2.0, with parts not yet relicensed under MIT). Spike S1 ran it over the gRPC bidi stream through `mcp.IOTransport`; a custom `mcp.Connection` carrying one JSON-RPC message per gRPC message also works. It serves both protocol versions of §1. The SDK recovers no panics, so core wraps every method in its own recover middleware (`AddReceivingMiddleware`, AGENTS.md rule 6). Findings: `docs/perf/iteration-18.md`.

## Consequences
- Policy, protocol and audit live in one process; the bridge stays trivial and stateless.
- `queravued mcp` depends on a running core; it starts the agent in process mode when none runs.
- The MCP server allocates no heap until a client connects, but the SDK is linked into every `queravued`, so idle memory grew (see "As built").
- The SDK sits behind one package so client and spec churn stays contained.

## As built (2026-12-16)
- **Idle memory re-baselined (owner decision, 2026-12-16).** Same-day release builds, before = `637ecfa`, after = `b1ddee7` (`docs/perf/iteration-18.md`): app plus core idle 202.5 to 210.8 MiB (+8.3; core 39.8 to 46.7, app +1.1); idle agent 35.5 to 43.5 MiB (+8.0), plain core 35.7 to 43.0. The causes are `anthropic-sdk-go` (ADR 0040; +5.4 MiB RSS, +16 MiB binary) and this SDK (+2.3 MiB RSS, +1.9 MiB binary). Package init heap grew only 0.35 MiB, so lazy construction does not help: the cost is the larger binary. **The idle budgets are now 43.5 MiB for the agent and 210.8 MiB for app plus core**, replacing 35 MiB (ADR 0028) and the iteration 17 figure; the PRD's 150 MB idle target stays unmet.
- **One idle MCP client** costs the agent +1.4 to +1.6 MiB (budget +5). Each client also starts a `queravued mcp` bridge, a separate process of about 40 MiB RSS.
- **`run_query`** adds p50 8.1 ms and p95 10.0 to 10.5 ms through the bridge (budget 10 ms, at the limit) and allocates 4.9 MiB per call against a 2 MiB budget, about 3.7 MiB server side (the SDK's output validation, response marshalling and row decoding). Not changed; it is churn, not retained memory.
- **`describe_schema`** on 500 tables: first page p50 116 ms (budget 300 ms).
- **Mongo** has no engine-enforced read-only context: safety rests on `find` or `aggregate` only and the stage allowlist.
