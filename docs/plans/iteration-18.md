# Iteration 18 plan — AI assistant + MCP server

**Status:** Done · 2026-12-16 · Protocol version 18 · ADRs 0040 to 0042 (accepted). Owner signed off D1 to D7 on 2026-12-15, all as recommended (option a). S1, PR 0 to PR 10 done; the manual Claude Code and Cursor run is open (ROADMAP, known gaps). Idle budgets re-baselined 2026-12-16.

## Goal (from ROADMAP)
- Providers: Anthropic and OpenAI-compatible APIs plus Ollama; keys stored in the keychain.
- NL → SQL/MQL with schema context, explain/optimize a query, fix an error.
- MCP server in core: list connections, describe schema, run read-only queries; per-connection opt-in; write access needs explicit approval.
- **Done when:** Claude Code / Cursor can query a dev DB via Queravue's MCP server, and prod-flagged connections are refused.

The exit criterion as a test (PR 10, details under "Exit test"):
- An MCP client, started the way Claude Code and Cursor start it (`queravued mcp` over stdio), lists only opted-in connections, describes a docker PostgreSQL schema and runs a read query against it.
- A production-flagged connection is never listed, and every tool call that names it is refused with `PRODUCTION_REFUSED`, even when its config file was edited by hand to opt it in.
- A write through `run_query` is refused with `NOT_READ_ONLY`. A write through `execute` on a read-write connection runs only after a person approves it in the app; deny and timeout both refuse.
- A real Claude Code and a real Cursor session do the same by hand once, recorded in a run log (as `iteration-17-ui-run.md`).

Added exit criteria:
- The assistant never runs anything: generated SQL lands in the editor or a diff, and running it goes through the normal editor path (production confirmation included).
- What leaves the machine is exactly what D5 allows: a canary test proves row values, passwords, hosts and user names never reach a provider request body, the MCP audit log or core logs.
- Budgets hold (see "Budgets").

## What the code says today (it shapes the plan)
- **It. 17 is done** (2026-12-14, protocol 17, ADRs 0037 to 0039). The last ADR is 0039, so this plan takes protocol 18 and ADRs 0040 to 0042.
- **The read-only machinery already exists** and is the core of the MCP safety story: `tilerun.Guard` (single statement, classified read by `explain.ClassifySQL`, denied functions, T-SQL second-statement check), `engine.ReadOnlyExecutor` (PostgreSQL, CockroachDB, MySQL, MariaDB, SQLite, ClickHouse, Oracle), `engine.ReadOnlyAccountVerifier` (SQL Server, Oracle), bounds and truncation in `tilerun.RunSQL`, Mongo SQL Mode in `tilerun.RunMongoSQL`. It lives under `internal/dashboard/tilerun`; MCP needs it too, so PR 1 moves the guard and policy to a neutral `internal/readonly` (AGENTS.md "Shared primitives").
- **`internal/mcp` does not exist yet** (planned in AGENTS.md's layout). No MCP or LLM dependency in `core/go.mod`.
- **The background agent exists** (It. 15, ADRs 0028 and 0029): `run/agent.json` descriptor, token file, `queravued agent start --mode=process`, one instance per user. An MCP bridge can attach to it the same way the app does.
- **Production is a connection flag** (`connections.Connection.Production`, `connections.proto` field 7, whose comment already promises "read-only MCP"). `api/helpers.go` has `isProduction`.
- **Schema context is cached already:** `completion.Manager` holds the SQL catalog and `completion.MongoCatalog` the sampled Mongo fields (It. 8); `DiagramService.GetSchemaGraph` loads 500 tables in 27 ms p95 on PostgreSQL (It. 9). The assistant's context builder and MCP `describe_schema` read these instead of introspecting again.
- **Explain exists** (It. 14): `ExplainService.Explain` with findings and a hottest node. "Explain/optimize with AI" sends that plan, not a fresh `EXPLAIN ANALYZE`.
- **History has no source field** (`HistoryEntry` fields 1 to 7). MCP queries should show in history, which needs an additive `source` field.
- **Secrets:** `internal/secrets.Store` with `WithDeadline` for the agent. Provider keys go there under their own refs.
- **Core already makes outbound HTTP** for webhooks and Slack (`internal/notify`), with redaction (`internal/redact`) and a canary test. The provider client follows the same rules.

Carry-forward gaps this iteration meets:
| Gap | What it means here |
|---|---|
| Idle agent RSS 36.5 MiB against 35 MiB (It. 15) | Not fixed, not worsened: the MCP server allocates nothing until a client connects (budget below). |
| App idle memory over budget (It. 12) | The assistant panel and its providers exist only once opened. |
| Dashboards were made core-typed "so the MCP server can read them" (ADR 0037) | Not in v1 tools; Q2. |
| False "core lost" restart (It. 17) | The bridge must survive an agent restart the way the app supervisor does: reattach, fail the in-flight call, keep the stdio session. |

## Owner decisions
Signed off by the owner on 2026-12-15: D1 to D7 as recommended (option a in each row).

| # | Decision | Recommendation |
|---|---|---|
| D1 | Where the MCP server runs and how clients reach it | (a) The MCP server runs **inside core** (agent or app-spawned core). `queravued mcp` is a dumb stdio bridge: it finds the agent through `agent.json` (starting it with `agent start --mode=process` if none runs), authenticates with the token file, and pipes JSON-RPC frames over a gRPC bidi stream `McpService.Session`. Policy, protocol and audit live in one place. Clients configure one command: `claude mcp add queravue -- <path>/queravued mcp`. (b) Loopback streamable HTTP: needs a port and a token in each client's config; a later addition if a client needs it. ADR 0041. |
| D2 | Per-connection access | (a) New connection field `mcp_access`: `OFF` (default), `READ`, `READ_WRITE` (each write approved). Stored in the connection config (no secret). Production connections are never served: the toggle is disabled in the UI and core refuses them regardless of the stored value. (b) Allow `READ` on production with an extra confirmation: contradicts the exit criterion, so a 1.x question. ADR 0042. |
| D3 | Write approval | (a) Approved **in the Queravue app**, per call: a dialog (and a desktop notification through `internal/notify` when the window is unfocused) shows the client name, connection, full statement and its classification; 120 s timeout means refused; no "allow always" in v1. No app attached means refused with `NO_APPROVER`. MCP elicitation is not used: the client being approved would be the one showing the prompt. ADR 0042. |
| D4 | Providers | (a) Calls run in **core** (it owns network I/O and the keychain; keys never cross to the app). Anthropic through the official `anthropic-sdk-go` (default model `claude-opus-5-5`, effort set explicitly, streaming, adaptive thinking left to the model's default, `fallbacks: "default"` for refusals, the schema block marked for prompt caching); OpenAI-compatible chat completions through the standard library (OpenAI, OpenRouter, LM Studio, vLLM); Ollama as a preset of the OpenAI-compatible provider at `http://localhost:11434/v1`, models listed from `/api/tags`. Model pickers list the provider's own models endpoint. ADR 0040. |
| D5 | What leaves the machine | (a) Schema metadata (names, types, keys, indexes, comments), the query text, the error text and the plan tree. Never row values, connection strings, hosts, ports or user names. "Show what will be sent" before the first send per provider; Ollama on localhost is marked local. Production connections: assistant off until enabled per connection. Sample rows are out of v1. ADR 0040. |
| D6 | Assistant scope | (a) Single-shot requests with retrieved context (no agentic tool loop): NL → SQL/MQL, explain, optimize, fix error. Output is a structured `{sql, explanation}` reply inserted as a diff the user accepts. A tool loop (model asks for more tables) is a later candidate. |
| D7 | MCP Mongo and Redis | (a) Mongo: `run_query` accepts SQL Mode text and a native `find` or `aggregate` with a stage allowlist (no `$out`, `$merge`, `$function`, `$accumulator`, `$where`). Redis: out of v1 (no read-only boundary we can prove beyond a command allowlist). |

Product defaults I chose; say if you disagree:
- MCP bounds: 200 rows by default, 1,000 max, 256 KiB per reply, cells cut to 4 KiB, 30 s timeout; a client may ask for less, never more.
- `describe_schema` pages at 100 tables per call and filters by name pattern, so a 500-table schema never fills a context window in one reply.
- Assistant schema context: at most ~8k tokens of schema per request, chosen by name match with the prompt, tables referenced in the editor, their foreign-key neighbours, then recently used tables.
- Shortcuts: "Ask AI" in the editor, "Fix with AI" on the error banner, "Explain with AI" on the plan view, all palette actions; key bindings picked against the existing registry in PR 8.
- MCP queries appear in query history with source `mcp` and the client name.

## What we build on
| Need | Existing piece | ADR |
|---|---|---|
| Read-only guard, read-only contexts, bounds | `tilerun.Guard`, `engine.ReadOnlyExecutor`, `engine.ReadOnlyAccountVerifier`, `tilerun.RunSQL` | 0038 |
| Mongo read path | `tilerun.RunMongoSQL`, `internal/mongosql` | 0022, 0038 |
| Long-lived core, descriptor, token | `internal/agent`, `agent start --mode=process` | 0028, 0029 |
| Schema context | `completion.Manager`, `completion.MongoCatalog`, `DiagramService.GetSchemaGraph` | 0015, 0017 |
| Plans and findings | `internal/explain`, `ExplainService` | 0026 |
| Secrets with a deadline | `internal/secrets`, `secrets.WithDeadline` | 0029 |
| Outbound HTTP, redaction, canary | `internal/notify`, `internal/redact` | 0032, 0033 |
| Rotating log file | `agent.OpenRotatingFile` | 0033 |
| Query history | `internal/history`, `api.recordHistory` | — |
| Capability gating | `Hello.capabilities` | 0003 |
| Desktop notification | `internal/notify` desktop channel | 0032 |

## Decisions to record (PR 0)

### ADR 0040 — AI assistant: providers and data boundary
1. `internal/assistant` owns providers behind one `Provider` interface (`Models`, `Generate` streaming deltas, `Test`). Providers: `anthropic` (official Go SDK), `openai_compatible` (standard library, SSE parsing), with Ollama as a preset.
2. Provider config (id, kind, base URL, model, effort or temperature where the API takes it) lives in the config dir; the API key in the keychain under `assistant/<provider-id>`. A provider without a key (Ollama) stores none.
3. Requests are built by a context builder from cached catalogs only; it never runs a query on a database. The reply is structured (`sql`, `explanation`, optional `notes`); the app never executes it.
4. The data boundary of D5, enforced in the builder by construction (it is fed metadata types, not rows) and proven by a canary test.
5. No network call happens until a provider is configured; there is no telemetry and no default provider.
6. Cancel cancels the HTTP request. Refusals and provider errors map to typed `AssistantError` kinds (`AUTH`, `RATE_LIMITED`, `REFUSED`, `CONTEXT_TOO_LARGE`, `UNREACHABLE`, `INVALID_REPLY`).

### ADR 0041 — MCP server: transport and tools
1. Transport of D1. The bridge holds no policy; one bridge process is one MCP session; the client name comes from the per-request `_meta` clientInfo, falling back to `initialize.clientInfo` (S1: Claude Code on protocol 2026-07-28 sends no `initialize`), and is shown in approvals and audit.
2. Tools: `list_connections`, `describe_schema`, `run_query`, `explain_query` (estimate only), `execute` (only advertised when at least one connection is `READ_WRITE`). Schemas are strict JSON Schema; errors are MCP tool errors with a kind and a hint.
3. `run_query` reuses the tile path: guard, engine read-only context or verified read-only account, bounds, cancel. DuckDB and engines without either are refused as in ADR 0038.
4. Every call is audited in `mcp-audit.ndjson` (rotating): time, client, tool, connection id, classification, outcome, rows, duration, statement fingerprint. No statement text and no values; the text goes to query history, which already stores query text locally.
5. Library: the official MCP Go SDK (v1.9.1, Apache-2.0/MIT), confirmed by S1 over `mcp.IOTransport`; core adds its own recover middleware.

### ADR 0042 — MCP access policy and write approval
1. `mcp_access` per connection (D2), default `OFF`. Production overrides it: never listed, always `PRODUCTION_REFUSED`. Core enforces; the UI only reflects.
2. `execute` on `READ_WRITE`: one statement per call, classified, queued as a pending approval, sent to the app on `McpService.WatchApprovals`; the app answers with `DecideApproval`. Timeout 120 s. No approver attached means `NO_APPROVER`. Approvals are in memory only and die with core.
3. A change of `mcp_access` or the production flag takes effect on the next call, including in open sessions.
4. Revoking: `OFF` on a connection ends its in-flight MCP calls.

## The app (PRs 7 to 9)
- **`features/assistant/`** (feature-first, Riverpod notifiers, ADR 0002): providers settings, assistant panel in the editor (prompt, streamed reply, diff to accept or reject), entry points from the error banner and the plan view, "Show what will be sent" sheet, cancel.
- **`features/mcp/`**: per-connection access in the connection editor (disabled on production with a reason), an MCP settings page with copyable setup for Claude Code and Cursor (exact command with the real binary path), the audit list, and the approval dialog.
- Capability gates: the assistant appears when core reports `assistant`, MCP settings when it reports `mcp`.

## Contract (PR 0)
Additive, protocol version 18:
- `assistant.proto` (new): `AssistantService` with `ListProviders`, `SaveProvider`, `DeleteProvider`, `TestProvider`, `ListModels`, `PreviewContext`, `Generate` (server stream: `delta`, `final{sql, explanation, notes}`, `usage`, `error`).
- `mcp.proto` (new): `McpService` with `Session` (bidi stream of JSON-RPC frames), `WatchApprovals` (server stream), `DecideApproval`, `ListAudit`.
- `connections.proto`: `McpAccess mcp_access` (new enum, new field number).
- `history.proto`: `string source` and `string client_name` on `HistoryEntry`.
- Capabilities `assistant` and `mcp` in `Hello`, reported only once their services are implemented (as in It. 16 and 17).
- Contract first (AGENTS.md rule 2): `buf lint` and `buf breaking` clean; generated code committed.

## Dependencies
- `github.com/anthropics/anthropic-sdk-go` (MIT, v1.84.0, added in PR 5; the spike read +4.9 MiB, the release core grew +5.4 MiB RSS and +16 MiB binary, see `docs/perf/iteration-18.md`): the official SDK for the Anthropic provider (streaming, structured output, refusal fallbacks, typed errors).
- The official MCP Go SDK (`github.com/modelcontextprotocol/go-sdk`, v1.9.1, Apache-2.0 with older parts MIT): confirmed by S1; added in PR 3.
- No Dart dependency planned.

## Budgets
- Idle app and core memory with the assistant never opened and no MCP client: unchanged against main (It. 12 sampling method).
- Idle agent with no MCP client: unchanged against main; with one connected idle client: at most +5 MiB RSS and no extra wake-ups.
- `run_query` overhead on top of the statement: under 10 ms and 2 MiB for a 1,000-row reply.
- `describe_schema` first page on a 500-table PostgreSQL schema: under 300 ms warm.
- Context builder on a 500-table schema: under 50 ms, schema section within its token budget.
- Assistant panel streaming a 2,000-token reply: frame p95 under 16 ms; app RSS at most +15 MiB while the panel is open.
- Time to first token is the provider's; measured and reported, not a gate.

## PRs and lanes
S1 and PR 0 first. Then lanes run in parallel: **C** (core), **A** (app). PR 10 closes.

| PR | Lane | Scope | Done when |
|---|---|---|---|
| S1 | C | Spike, findings only (`dev/spikes/mcp/`): MCP Go SDK over a gRPC-piped transport, handshake with real Claude Code and Cursor; `anthropic-sdk-go` streaming with structured output and cancel; Ollama's OpenAI-compatible endpoint with a structured reply | findings in `docs/perf/iteration-18.md`; ADR 0041 §5 records the library choice· **Done:** the official MCP Go SDK v1.9.1 (Apache-2.0, older parts MIT, about 0.5 MiB) serves over a gRPC bidi stream and handshakes with real Claude Code 2.1.346 through a stdio bridge (in-process round trip p50 0.8 ms). Claude Code speaks protocol 2026-07-28 and sends no `initialize`: its client name `claude-code` comes from each request's `_meta` clientInfo, and ADR 0041 §1 reads it there. The SDK recovers no panics, so core adds a recover middleware. `anthropic-sdk-go` v1.84.0 (MIT, +4.9 MiB) passes structured output, cancel, refusal and typed errors against a replayed stream (no live key). Ollama returns schema JSON, but thinking models stream reasoning for 30 s first unless `reasoning_effort: "none"` is sent. Cursor was not installed, so not run |
| 0 | — | ADRs 0040 to 0042, `assistant.proto`, `mcp.proto`, connection and history fields, Go stubs, protocol 18 | owner signed off D1 to D7; `buf lint` and `buf breaking` clean; generated code committed; Hello reports 18· **Done:** ADRs 0040 to 0042 in `docs/adr/` (Proposed; ADR 0041 §1 and §5 updated with the S1 result); `assistant.proto` (`AssistantService`, `AssistantRequest` reuses explain's `Plan`, extra error kinds `PROVIDER_NOT_FOUND` and `INVALID`, provider kind `OLLAMA` as the preset) and `mcp.proto` (`McpService`; `Session` frames are `SessionRequest`/`SessionResponse` holding raw JSON-RPC bytes per buf lint; `WatchApprovals` sends pending approvals on attach and a `resolved` event per outcome; `McpErrorKind` adds `ACCESS_DENIED`, `CONNECTION_NOT_FOUND`, `READ_ONLY_UNAVAILABLE`, `QUERY_FAILED`, `INVALID_ARGUMENTS`, `REVOKED`); `McpAccess mcp_access = 13` on `Connection`, enum in `connections.proto` with `OFF` as the zero value `MCP_ACCESS_UNSPECIFIED`; `source = 8` and `client_name = 9` on `HistoryEntry`; stubs answer `Unimplemented`; Hello reports 18, and `assistant` and `mcp` are defined but not reported yet |
| 1 | C | Move guard and read-only policy from `tilerun` to `internal/readonly` (tiles keep working unchanged); `mcp_access` in `connections` with the production override | tile tests pass unchanged; policy table test (access × production × engine) |
| 2 | C | `internal/mcp` tools: `list_connections`, `describe_schema`, `run_query` (SQL and Mongo of D7), `explain_query`; bounds; audit; history with source `mcp` | guard matrix reused through the tool; production refusal test; Mongo stage allowlist test; audit canary; integration on PostgreSQL, MySQL, SQLite, SQL Server, Mongo |
| 3 | C | `McpService.Session` and `queravued mcp` bridge: find or start the agent, token auth, frame pipe, reattach after an agent restart | bridge e2e with a Go MCP client against a real agent; `kill -9` of the agent fails the call and the next one succeeds; no goroutine leaks under `-race` |
| 4 | C | Approvals: pending queue, `WatchApprovals`, `DecideApproval`, timeout, `NO_APPROVER`; `execute` tool | approve, deny, timeout, no approver, revoke mid-wait; fake-clock tests |
| 5 | C | `internal/assistant` providers: Anthropic (SDK), OpenAI-compatible, Ollama preset; keychain refs; `TestProvider`, `ListModels`, streaming, cancel, error kinds | tests against `httptest` servers replaying recorded streams; key never logged (canary); opt-in live tests behind a tag |
| 6 | C | Context builder (catalogs, table ranking, budgets, error and plan context) and `Generate`, `PreviewContext` | ranking table test on a 500-table fixture; boundary canary (no row values, hosts, users in the request body); 50 ms budget test |
| 7 | A | Settings: providers (add, test, model pick, key), per-connection MCP access, MCP setup snippets, audit list | widget tests on fakes; production toggle disabled with its reason |
| 8 | A | Assistant panel: ask, streamed reply, accept as diff, fix error, explain and optimize from the plan view, "Show what will be sent", cancel, palette actions and shortcuts | widget tests; goldens light and dark; nothing runs without the user pressing Run |
| 9 | A | Approval dialog and notification; pending approvals survive tab switches; timeout shown | widget tests; e2e approve and deny with a real core · **Done:** approvals controller, queued dialog, chords and palette entries, audit tab on `ListAudit`; widget tests and goldens on fakes; the real-core approve and deny e2e needs the bridge and a macOS device and is covered by PR 10's `make test-e2e-mcp` |
| 10 | — | Exit e2e, manual Claude Code and Cursor run, perf runs, docs (`docs/assistant.md`, `docs/mcp.md`), ROADMAP status and known gaps, ADR status | exit criteria recorded and green | · **Done:** PR 10a (#213): `make test-e2e-mcp` and `make test-e2e-assistant`, core refuses the assistant on production; PR 10b (#214): measurements, quality corpus, harnesses; PR 10c: `docs/assistant.md`, `docs/mcp.md`, ADRs accepted, ROADMAP. Open: the by-hand Claude Code and Cursor run (`iteration-18-mcp-run.md` not written), live-provider runs (no key)

Order: S1 runs while PR 0 is drafted (ADR 0041 §5 waits on it). After PR 0: PR 1 and PR 5 start together, then PR 2 and PR 6. PR 3 needs 2. PR 4 needs 3. PR 7 needs PR 0 stubs (fakes first). PR 8 needs 6 and 7. PR 9 needs 4 and 7. PR 10 needs everything.

## Testing
- **Read-only boundary:** the ADR 0038 guard matrix runs through `run_query` too; production and `OFF` refusals from every tool, including a hand-edited config; Mongo stages `$out`, `$merge`, `$function`, `$where` refused at any nesting.
- **Approvals:** every path (approve, deny, timeout, no approver, revoke, core restart mid-wait) with a fake clock.
- **Data boundary:** canary values seeded in rows, passwords, hosts and user names; asserted absent from provider request bodies, MCP replies other than `run_query` rows, the audit log and core logs.
- **Providers:** recorded SSE streams for Anthropic and OpenAI-compatible, including refusal, rate limit, auth failure, cut stream and cancel mid-stream.
- **Context builder:** ranking and budget table tests; a 500-table fixture.
- **App:** widget tests on fake repositories; goldens for panel and dialogs; approval e2e with a real core.
- **Quality, not a gate:** a corpus of 40 NL questions on the seeded `orders` schema, run by hand against Anthropic, OpenAI and one Ollama model; executable and correct-result rates recorded in the perf doc.

## Exit test (PR 10)
`make test-e2e-mcp`:
1. Start docker PostgreSQL with the seeded `orders` schema; create three connections through the app: `dev` (`READ`), `rw` (`READ_WRITE`), `prod` (production flag; the test also writes `READ` into its config file directly).
2. Start `queravued mcp` as a child with stdio, as a client would, and connect a Go MCP client.
3. `list_connections` returns `dev` and `rw` only. `describe_schema` on `dev` returns `orders` with its keys. `run_query` returns rows; a `DELETE` is refused with `NOT_READ_ONLY` and the row count is unchanged.
4. Any tool on `prod` returns `PRODUCTION_REFUSED`.
5. `execute` on `rw`: the app shows the approval; approve runs it; deny and a 120 s fake-clock timeout refuse it; with the app closed it returns `NO_APPROVER`.
6. The audit log and history show every call; the canary check passes.
7. By hand, recorded in `docs/perf/iteration-18-mcp-run.md`: Claude Code (`claude mcp add`) and Cursor (`mcp.json`) list, describe and query `dev`, and are refused on `prod`.

`make test-e2e-assistant` (fake provider over `httptest`): ask in the editor → reply lands as a diff, nothing runs; fix an error from the banner; explain from the plan view; the captured request body passes the canary check.

## Measurements for `docs/perf/iteration-18.md`
S1 findings; idle app, core and agent memory against main; agent with one idle MCP client; `run_query` overhead; `describe_schema` on 500 tables; context builder time; panel frame p95 while streaming; time to first token per provider (reported); quality corpus results.

## Risks
- **Prompt injection through data.** Rows returned to an AI client can carry instructions. Mitigation: read-only by construction on `READ`, no writes without a person approving the exact statement in Queravue, production never served.
- **Read-only bypass.** Same risk as ADR 0038, now driven by a model trying many forms. Mitigation: the same guard plus engine-enforced read-only contexts, refuse on doubt, audit.
- **Data leaving the machine.** Mitigation: builder fed metadata types only, preview before first send, canary tests, production off by default.
- **Client churn.** MCP clients and the spec move fast. Mitigation: stdio only in v1, the SDK behind one package, a manual run per release.
- **Provider API drift.** Mitigation: the official SDK for Anthropic, recorded-stream tests, models listed from the provider instead of hard-coded beyond the default.
- **Agent dependency.** `queravued mcp` needs a running core. Mitigation: it starts the agent in process mode; the setup page says what happens when the app and agent are both absent.

## Open questions
- Q1. Should `READ` be allowed on production connections in 1.x with a per-connection confirmation? Recommend no until there is demand.
- Q2. Should MCP expose saved queries and dashboards read-only (ADR 0037 anticipated it)? Recommend a follow-up after It. 19.
- Q3. Should the assistant get a tool loop (ask for more tables, run a read query to check its answer)? Recommend after the quality corpus shows where single-shot fails.
- Q4. Is loopback HTTP transport needed for any target client? Recommend no for v1.
