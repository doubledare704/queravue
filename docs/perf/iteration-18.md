# Iteration 18 performance

## S1: MCP Go SDK, anthropic-sdk-go and Ollama (2026-12-15)

The spike is in `dev/spikes/mcp` ([README](../../dev/spikes/mcp/README.md)). It is its own Go module (Go 1.27.5, grpc 1.85.0 as in core). Machine: Apple M4 Pro, 24 GiB, macOS. Tests ran with `-race` except `ollama/`.

### 1. MCP Go SDK over a gRPC-piped transport

**Package checks.** `github.com/modelcontextprotocol/go-sdk` exists. The latest stable release is **v1.9.1**; the module has been at v1.x since v1.0.0 and v1.9.0-pre.1 is the only pre-release near it. Its `LICENSE` says the project is moving from MIT to **Apache-2.0**: new code is Apache-2.0, and older parts whose authors have not agreed to relicense stay MIT. Both are allowed. Its dependencies, as linked into the server: `google/jsonschema-go` (MIT), `segmentio/encoding` and `segmentio/asm` (MIT), `yosida95/uritemplate` (BSD-3), `golang.org/x/oauth2`, `x/time`, `x/sync` and `x/sys` (BSD-3). It adds no cgo. Symbol sizes in the binary: SDK 317 KiB, jsonschema 76 KiB, segmentio 114 KiB, the rest 17 KiB, so about **0.5 MiB** in total.

**Custom transport works.** `mcp.IOTransport{Reader, Writer}` accepts any `io.ReadCloser`/`io.WriteCloser`. The spike puts it on `frameConn` (`pipe.go`, 77 lines), which turns a gRPC bidi stream with one message per JSON-RPC frame into newline-delimited bytes. The gRPC service is registered by hand (`wrapperspb.BytesValue`, no codegen) and stands in for `McpService.Session` of D1. The SDK also exposes `mcp.Connection` (`Read`/`Write` of `jsonrpc.Message`, plus `jsonrpc.EncodeMessage`/`DecodeMessage`). With it, core could map one gRPC message to one JSON-RPC message without newline re-framing, and that is the better fit for PR 3. The bridge (`mcpspike bridge`) holds no MCP logic: `io.Copy` stdin → stream and stream → stdout.

The numbers come from `pipe_test.go`: the SDK's Go client → stdio pipe → bridge → gRPC over a Unix socket → SDK server. They are in-process, so they show the cost of the transport and SDK, not of process spawning.

| | |
|---|---|
| Handshake through bridge and gRPC | 4.7 ms |
| `list_connections` round trip, 2,000 calls | p50 0.79 to 0.87 ms, p99 1.2 to 1.3 ms (two runs) |
| Call after the serving process stops (gRPC `Stop`) | fails in 0.25 to 0.34 ms with `connection closed: EOF`, no hang |
| Tool handler panics | caught by the spike's recover middleware; the session keeps serving |

**Real Claude Code, 2.1.346.** `claude mcp add --scope local queravue-spike -- mcpspike bridge -socket …` worked, and `claude mcp list` showed `✔ Connected`. `claude -p` with `--allowedTools mcp__queravue-spike__list_connections` called the tool and answered with the two fake connection names. The config entry was removed afterwards with `claude mcp remove`.

**Finding for ADR 0041 §1 (now recorded there): Claude Code sends no `initialize`.** Claude Code speaks MCP protocol **2026-07-28** (SEP-2575, sessionless). These are the frames recorded at the server, in order: `server/discover`, `subscriptions/listen`, `server/discover`, `tools/list`, then `tools/call`. The `mcp list` health check sends the same frames without the call. Every request carries the client in `_meta`:

```json
"_meta": {
  "io.modelcontextprotocol/protocolVersion": "2026-07-28",
  "io.modelcontextprotocol/clientInfo": {"name": "claude-code", "title": "Claude Code", "version": "2.1.346", …},
  "io.modelcontextprotocol/clientCapabilities": {"roots": {"listChanged": true}, "elicitation": {"form": {}, "url": {}}, "extensions": {"io.modelcontextprotocol/tasks": {}}}
}
```

The client name for audit and approvals is therefore **`claude-code`**, read from `_meta["io.modelcontextprotocol/clientInfo"].name` on each request. For legacy clients, `initialize.params.clientInfo.name` is the fallback. A hand-written 2025-06-18 client (`initialize`, `notifications/initialized`, `tools/call`) through the same bridge also worked, and the server answered with protocol `2025-06-18`. The SDK negotiates both versions without any extra code; the spike's `recordClients` middleware reads both shapes.

**Cursor:** not installed on this machine, so not run. It is still in the manual exit run (PR 10). Its client name is not known yet.

**What the SDK does not do.** The `mcp` and `internal/jsonrpc2` packages contain no `recover()`. A panic in a tool handler or a middleware crashed the spike server before the fix (seen while developing it). Core must add a recover middleware (`Server.AddReceivingMiddleware`) to keep AGENTS.md rule 6. `InitializedHandler` never fires for Claude Code, because there is no `initialize`.

**Fallback, if the SDK is ever rejected.** A minimal JSON-RPC server for five tools would be about 400 to 600 lines: framing, `initialize` and `tools/list`/`tools/call`, error mapping, and JSON Schema for the tool inputs. It would also need the 2026-07-28 sessionless methods (`server/discover`, `subscriptions/listen`, per-request `_meta`), because the current Claude Code speaks only that, and it would have to keep up with later spec revisions. That ongoing maintenance is the main argument for the SDK.

### 2. anthropic-sdk-go v1.84.0

MIT licence (Anthropic). The tests ran against an `httptest` server that replays SSE in the API's event shapes. No API key was configured, so there was no live call and no real time to first token. The tests are in `anthropic/anthropic_test.go`.

| Check | Result |
|---|---|
| Streaming with structured output | `OutputConfig.Format = JSONOutputFormatParam{Schema}` sends `"output_config":{"format":{"schema":…,"type":"json_schema"}}` with `"stream":true`. The text deltas accumulate (`Message.Accumulate`) into JSON that unmarshals into `{sql, explanation}`. Usage (in/out tokens) comes through. |
| Cancel mid-stream | After `ctx` is cancelled, `stream.Next()` returns false within 49 µs, with `stream.Err()` = `context.Canceled`. The server saw the request end 72 µs after the cancel, so the HTTP request really closes. |
| Refusal | `stop_reason: "refusal"` arrives as a normal end of stream (no error). The partial text is not valid JSON. Detect it by `msg.StopReason == anthropic.StopReasonRefusal` before parsing, then map it to `REFUSED`. |
| Typed errors before the stream | `errors.As(err, *anthropic.Error)` gives `StatusCode`, `Type()` (`authentication_error`, `rate_limit_error`, `overloaded_error`, `billing_error`, …) and `RequestID`. The key does not appear in `Error()` or in `DumpRequest(true)` (canary checked). |
| Retries | 2 retries by default on 429/5xx (3 calls seen), honouring `Retry-After`. 401 and 400 are not retried. `option.WithMaxRetries(0)` turns retries off. |
| `event: error` mid-stream | Also an `*anthropic.Error`, with `Type()` = `overloaded_error` but **`StatusCode` 200**: classify by `Type()`, not by status. |

Footprint: a stripped binary that only streams one message is **+4.9 MiB** over a net/http + encoding/json baseline (6.3 → 11.5 MiB). The SDK brings OpenTelemetry (core already has `otel` indirectly), `invopop/jsonschema`, `tidwall/gjson`/`sjson`, `buger/jsonparser`, `go.yaml.in/yaml/v4` (rc), `pb33f/ordered-map` and `standard-webhooks`. All are MIT, BSD or Apache. This is the cost of D4's "official SDK"; it is recorded here for the PR 5 description.

### 3. Ollama 0.40.22, OpenAI-compatible endpoint

Ollama was running locally with one model, `gemma4:12b-it-qat` (11.9B, 6.7 GiB, a thinking model). The client uses net/http only (`ollama/ollama_test.go`).

- `/api/tags` lists the models with size and parameter count. That is enough for `ListModels`.
- `/v1/chat/completions` with `response_format: {type: "json_schema", json_schema: {name, strict: true, schema}}` and `stream: true` returned schema-valid `{sql, explanation}` on every run (4 of 4).
- **Thinking models stream `delta.reasoning` before any `delta.content`.** A client that only watches `content` waits through the whole reasoning phase.

| `reasoning_effort` | First reasoning chunk | Reasoning chars | First content chunk | Total |
|---|---|---|---|---|
| default, run 1 | 0.53 s | 2,757 | 30.9 s | 35.9 s |
| default, run 2 | 0.17 s | 2,757 | 30.7 s | 35.6 s |
| `"none"`, run 1 | — | 0 | 0.40 s | 5.1 s |
| `"none"`, run 2 | — | 0 | 0.09 s | 4.8 s |

All four replies were valid SQLite. The `"none"` replies used `BETWEEN '2026-01-01' AND '2026-12-31'` on a text timestamp, which misses times on 31 December; that is a quality matter for the corpus, not a transport one. Cancelling the request context ended the read loop within 0.15 ms. Whether Ollama then stopped generating on its side was not checked.

For the OpenAI-compatible provider: parse `delta.reasoning` (show it as progress or drop it, but never treat it as reply text), and let the Ollama preset send `reasoning_effort: "none"` by default for SQL generation. Time to first token stays a reported number, not a gate.

### Recommendation for ADR 0041 §5 (adopted in PR 0)

**Use the official MCP Go SDK, `github.com/modelcontextprotocol/go-sdk` v1.9.x** (Apache-2.0, older parts MIT; about 0.5 MiB; no cgo). It runs over a custom transport, serves both the 2026-07-28 sessionless protocol that Claude Code now speaks and the 2025-06-18 `initialize` protocol, and handshakes with real Claude Code. With it:

1. In PR 3, implement `mcp.Connection` directly on the `McpService.Session` stream (one gRPC message = one JSON-RPC message), rather than `IOTransport` with newline framing.
2. Install a recover middleware on every server, since the SDK recovers no panics.
3. ADR 0041 §1 (updated in PR 0): take the client name from `_meta["io.modelcontextprotocol/clientInfo"]` on each request, with `initialize.clientInfo` as the fallback. Claude Code reports `claude-code`.
4. Pin the minor version and treat SDK upgrades like proto changes: the spec is still moving (2026-07-28 replaced the session handshake).
