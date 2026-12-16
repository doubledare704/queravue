# ADR 0040 — AI assistant: providers and data boundary

**Status:** Accepted · 2026-12-16 · Proposed 2026-12-15 with owner sign-off on iteration 18 D4, D5 and D6 (option a). Implemented in iteration 18: providers PR 5 (#204), context builder and `Generate` PR 6 (#205), settings PR 7 (#203), panel PR 8 (#208), production refusal in core and exit tests PR 10a (#213), measurements PR 10b (#214). User guide: `docs/assistant.md`.

## Context
Iteration 18 adds an assistant that turns a question into SQL or MQL, explains or optimizes a query and fixes an error. It talks to a model provider over the network, so it must decide where provider calls run, where keys live and exactly what may leave the machine. Core already owns network I/O and the keychain (ADR 0029) and already makes outbound HTTP with redaction and a canary test (ADR 0032, 0033). Related: ADR 0015, 0017, 0026, 0029, 0032, 0033.

## Decision

1. **Providers in core.** `internal/assistant` owns providers behind one `Provider` interface (`Models`, `Generate` streaming deltas, `Test`). Providers: `anthropic` through the official `anthropic-sdk-go` (default model `claude-opus-5-5`, effort set explicitly, streaming, the schema block marked for prompt caching, refusal fallbacks on) and `openai_compatible` through the standard library with SSE parsing (OpenAI, OpenRouter, LM Studio, vLLM). Ollama is a preset of `openai_compatible` at `http://localhost:11434/v1`, its models listed from `/api/tags`. Model pickers list the provider's own models endpoint. Keys never cross to the app.
2. **Config and keys.** Provider config (id, kind, base URL, model, effort or temperature where the API takes it) lives in the config dir; the API key in the keychain under `assistant/<provider-id>`. A provider without a key (Ollama) stores none.
3. **Context builder, structured reply.** Requests are built by a context builder from cached catalogs only (`completion.Manager`, `completion.MongoCatalog`, the diagram graph, the explain plan); it never runs a query on a database. At most ~8k tokens of schema per request, ranked by name match with the prompt, tables referenced in the editor, their foreign-key neighbours, then recently used tables. The reply is structured (`sql`, `explanation`, optional `notes`); the app shows it as a diff the user accepts and never executes it on its own. Requests are single-shot; there is no tool loop in v1.
4. **Data boundary (D5).** What may leave the machine: schema metadata (names, types, keys, indexes, comments), the query text, the error text and the plan tree. Never row values, connection strings, hosts, ports or user names. The builder enforces this by construction (it is fed metadata types, not rows) and a canary test proves it. The app offers "Show what will be sent" before the first send per provider; Ollama on localhost is marked local. On production connections the assistant is off until enabled per connection. Sample rows are out of v1.
5. **No silent network.** No network call happens until a provider is configured; there is no telemetry and no default provider.
6. **Cancel and errors.** Cancel cancels the HTTP request. Refusals and provider errors map to typed `AssistantError` kinds: `AUTH`, `RATE_LIMITED`, `REFUSED`, `CONTEXT_TOO_LARGE`, `UNREACHABLE`, `INVALID_REPLY`.

## Consequences
- One place to audit what is sent: the context builder and its canary test.
- A new dependency, `anthropic-sdk-go` (MIT), justified by streaming, structured output, refusal fallbacks and typed errors.
- Answers are only as good as the cached catalog; a stale catalog yields stale names until it refreshes.
- The assistant cannot check its own answer by running it; a tool loop is a later candidate (plan Q3).

## As built (2026-12-16)
- **Production:** the assistant is off on production connections with no per-connection override. The app says so before asking and core refuses `PreviewContext` and `Generate` with `REFUSED` (PR 10a). Decision 4's "until enabled per connection" is not built; a per-connection opt-in is a later question.
- **First-send confirmation** is kept in memory per app run, not persisted.
- **Ollama preset** sends `reasoning_effort: "none"` (a thinking model took 30 s to its first content token without it).
- **Memory:** `anthropic-sdk-go` costs +5.4 MiB RSS and +16 MiB of binary, not the +4.9 MiB the S1 spike read from symbol sizes. With the MCP SDK (ADR 0041) the idle plain core grew 35.7 to 43.0 MiB and the app plus core 202.5 to 210.8 MiB. The owner re-baselined the idle budgets on 2026-12-16 (see ADR 0041).
- **Token estimate:** `EstimateTokens` (characters / 4) undercounted Ollama's `gemma4` by about 37%, so the 8,000-token schema budget can be about 12,000 real tokens.
