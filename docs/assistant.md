# AI assistant

Decisions: [ADR 0040](adr/0040-ai-assistant-providers-and-data-boundary.md) (providers and data boundary), [plan](plans/iteration-18.md). Measurements: [Iteration 18](perf/iteration-18.md). The MCP server is a separate feature: [mcp.md](mcp.md).

The assistant turns a question into SQL or MQL, explains or optimizes a query, and proposes a fix for an error. It never runs anything: a reply lands as a diff in the editor, and running it goes through the normal editor path (production confirmation included). The app shows it when `Hello` reports `assistant`.

## Providers

Open **Assistant and MCP settings** (⌘, or the palette), tab **Providers**. Core makes every provider call; the app never sees a key.

| Kind | Talks to | Notes |
|---|---|---|
| Anthropic | `api.anthropic.com` through the official `anthropic-sdk-go` | Default model `claude-opus-5-5`. Streaming, the schema block marked for prompt caching, refusals fall back to the default model. |
| OpenAI-compatible | any `/v1/chat/completions` server with SSE (OpenAI, OpenRouter, LM Studio, vLLM) | Standard library only. Models come from the server's `/models`. |
| Ollama | `http://localhost:11434/v1` (a preset of OpenAI-compatible) | No key. Models come from `/api/tags`. Sends `reasoning_effort: "none"` so thinking models answer in seconds, not 30 s. |

- **Keys** live in the OS keychain under `assistant/<provider-id>`. The provider list (id, kind, base URL, model, effort) is `assistant.json` in the config dir and holds no secret. A key is never logged and never returned to the app; a canary test checks request bodies, logs and errors.
- **Test** on a provider checks the key and the endpoint and reports the round trip.
- **No provider, no network.** Nothing is sent until a provider is configured. There is no telemetry and no default provider.

## What leaves the machine

Only this, and only when you press send:

- schema metadata: table, column, view, index and key names, types, comments; at most about 8,000 estimated tokens, chosen by name match with your prompt, tables the editor text references, their foreign-key neighbours, then recently used tables;
- your prompt and the editor text (for explain, optimize and fix);
- the error text (fix);
- the plan tree (explain and optimize from a plan tab).

Never row values, connection strings, hosts, ports, user names or passwords. The context builder is fed metadata types, not rows, and runs no query on a database; it reads the cached catalogs. A canary test seeds values in rows, passwords, hosts and user names and asserts they are absent from the request body.

**Show what will be sent** (⌘⌥P, the panel's menu) opens the exact text, section by section, with the table list and the token estimate. The first send to a provider that is not on loopback shows it and waits for a yes; Ollama on localhost is marked local and skips it.

## Using it

The panel opens beside the editor (⌘⌥U or "Ask the assistant"). Type a question, Ask, and the reply streams in. The reply is `{sql, explanation, notes}`; the SQL shows as a diff against the editor text. Accept applies it to the editor; Reject drops it. Cancel (⌘⌥C) cancels the HTTP request.

| Action | Where | Shortcut (⌘ is Ctrl off macOS) |
|---|---|---|
| Ask | editor, panel | ⌘⌥U |
| Fix with AI | error banner of a failed query | ⌘⌥F |
| Explain with AI | editor, plan tab | ⌘⌥X |
| Optimize with AI | editor, plan tab | ⌘⌥Z |
| Show what will be sent | panel menu | ⌘⌥P |
| Cancel | while a request runs | ⌘⌥C |
| Provider settings | palette, ⌘, | |

Every action is also in the command palette. From a plan tab, explain and optimize send the plan tree, not a fresh `EXPLAIN ANALYZE`.

Errors have typed kinds, each with a hint: `AUTH`, `RATE_LIMITED`, `REFUSED`, `CONTEXT_TOO_LARGE`, `UNREACHABLE`, `INVALID_REPLY`, `PROVIDER_NOT_FOUND`, `INVALID`.

## Production

The assistant is off on production connections, in two places: the app shows the reason instead of sending, and core refuses `PreviewContext` and `Generate` with `REFUSED` ("the assistant is off on production connections") whatever the client does. There is no per-connection override in v1.

## Known limits

- **Single shot.** No tool loop: the model cannot ask for more tables or run a read query to check its answer. It is only as good as the cached catalog, so a stale catalog gives stale names until it refreshes.
- **Large schemas.** `EstimateTokens` counts characters / 4. On Ollama's `gemma4` it undercounted by about 37% (7,706 estimated, 12,279 counted), so the 8,000-token budget can be about 12,000 real tokens for identifier-heavy schemas.
- **Ollama context.** Ollama's default context (4,096 on the measured machine) rejects a large-schema prompt with HTTP 400. Set `OLLAMA_CONTEXT_LENGTH=16384` on the server; the OpenAI-compatible endpoint cannot set it per request.
- **First send confirmation is per app run.** The "what will be sent" yes is kept in memory and asked again after a restart.
- **No database field.** `AssistantRequest` names a session, not a database, so the context is the session's catalog.
- **Quality is a smoke test.** The corpus has 23 cases on the seeded 10-table schema; Ollama `gemma4:12b-it-qat` passed 23 of 23. Anthropic and OpenAI were not run (no key), so hosted time to first token and quality are not measured. Rerun with `make test-assistant-quality` (`OLLAMA_MODEL` and/or `ANTHROPIC_API_KEY`).

## For developers

- `core/internal/assistant`: `Provider` interface (`Models`, `Generate`, `Test`), `anthropic.go`, `openai.go`, `registry.go` (config and keychain refs), `context.go` and `catalog.go` (builder), `source.go` (loads catalogs from the completion snapshot and the diagram graph), `scrub.go`.
- `core/internal/api/assistant_service.go`, `assistant_generate.go`: thin handlers; the production refusal is in `buildContext`.
- App: `app/lib/features/assistant/` (panel controller, flow, actions, settings tabs).
- Tests: `make test-e2e-assistant` (fake provider over `httptest`: ask, fix and explain land as diffs, request body passes the canary, production refused by core), `make test-perf-assistant` (panel frames while 2,000 tokens stream), `TestLive*` behind a key.
