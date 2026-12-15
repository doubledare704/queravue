# ADR 0041 — MCP server: transport and tools

**Status:** Proposed · 2026-12-15 · Owner sign-off on iteration 18 D1 and D7 (option a). §1 and §5 updated with the spike S1 result. To be implemented in iteration 18 (PR 2, PR 3).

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
- The MCP server allocates nothing until a client connects, so idle agent memory does not grow.
- The SDK sits behind one package so client and spec churn stays contained.
