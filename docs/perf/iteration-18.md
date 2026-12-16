# Iteration 18 performance

## S1: MCP Go SDK, anthropic-sdk-go and Ollama (2026-12-15)

The spike is in `dev/spikes/mcp` ([README](https://github.com/doubledare704/queravue/blob/main/dev/spikes/mcp/README.md)). It is its own Go module (Go 1.27.5, grpc 1.85.0 as in core). Machine: Apple M4 Pro, 24 GiB, macOS. Tests ran with `-race` except `ollama/`.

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

## PR 10: measurements (2026-12-16)

Machine: Apple M4 Pro (14 cores, 24 GiB), macOS 27.3, Go 1.27.5, Flutter 3.47.9 (the local install; CI pins 3.50.3 since #209, so absolute app numbers can differ from CI, and every before/after pair below was built with the same Flutter). PostgreSQL 17.11 from `dev/docker-compose.yml`. "Main" is `b1ddee7` (all feature PRs 0 to 9 and PR 10a); "before" is `637ecfa`, main just before iteration 18 (the plan and PR 0 came next). Other load: the dev containers (postgres, mysql, mariadb, oracle, clickhouse, mongo, redis, valkey, tidb) were up and idle; timed runs were sequential and nothing else was building. Each figure is one run unless a count is given.

Rerun with `make perf-mcp`, `make test-perf-assistant`, `make test-assistant-quality`, `dev/perf-idle-compare.sh <before> <after>`, `make perf-idle-agent REF=<ref>`, `make perf-idle-core REF=<ref>`, and `go test -run xxx -bench Build500 -benchmem ./internal/assistant` in `core/`.

### Budgets

| Budget (plan, "Budgets") | Measured | Result |
|---|---|---|
| Idle app and core memory unchanged against main, assistant never opened, no MCP client | release build, 30 s idle, median of 3: app 163.0 → 164.1 MiB RSS, core 39.8 → 46.7 MiB, combined **202.5 → 210.8 MiB (+8.3 MiB, +4.1%)** | **MISS**, see "Idle memory" |
| PRD idle (UI + core) ≤ 150 MB | 210.8 MiB RSS combined (it was 202.5 MiB before iteration 18 and 197.8 MiB at the end of iteration 17) | over, as since It. 10 (`iteration-12-app-idle.md`); iteration 18 widens the gap by 8 MiB |
| Idle agent with no MCP client unchanged against main | `agent run`, 60 s idle: 35.5 MiB → **43.5 MiB (+8.0 MiB)** | **MISS** (the 35 MiB agent budget of It. 15 was already missed by 0.5 MiB) |
| Idle agent with one connected idle client: at most +5 MiB, no extra wake-ups | +1.6 and +1.4 MiB (two runs) over the same agent with one saved connection; wake-ups not measured | pass for memory |
| `run_query` overhead on top of the statement: under 10 ms and 2 MiB for a 1,000-row reply | 8.1 ms p50 and 10.0 to 10.5 ms p95 over a direct pgx query through the bridge (two runs); in process 6.3 ms p50, 9.0 ms p95; 4.9 MiB more allocated per call, about 3.7 MiB of it on the server side; agent RSS +16.4 and +16.9 MiB after 320 calls | p50 pass; **p95 at the limit**; **allocation over 2 MiB** (see below) |
| `describe_schema` first page on a 500-table PostgreSQL schema under 300 ms warm | p50 116 ms, p95 143 ms (100 tables, 112 KiB of JSON) | pass |
| Context builder on a 500-table schema under 50 ms | 0.23 ms per `Build` (298 of 500 tables fit the schema budget) | pass |
| Assistant panel streaming 2,000 tokens: frame p95 under 16 ms | build p95 1.47 and 1.51 ms over about 647 frames; raster not measurable on this backend | pass (UI thread only) |
| App RSS at most +15 MiB while the panel is open | +12.9 and +13.5 MiB over the panel-closed value after the stream | pass, 1.5 MiB of margin |
| Time to first token, per provider | Ollama `gemma4:12b-it-qat`: 3.2 s p50 on the seeded schema; 49.5 s cold then 0.1 s on the 500-table context; Anthropic and OpenAI not measured (no key) | reported, not a gate |

### Idle memory: app, core and agent against before iteration 18

`dev/perf-idle-compare.sh 637ecfa b1ddee7 3`: the It. 12 method (`iteration-12-app-idle.md`). Each ref built in a scratch worktree with `make core` and `flutter build macos --release` from the real `lib/main.dart`, fresh `QUERAVUE_CONFIG_DIR` and workspace, `ps -o rss=` and `footprint` at 30 s idle, launches interleaved.

| Ref | App RSS MiB | App footprint MiB | Core RSS MiB | Combined RSS MiB |
|---|---:|---:|---:|---:|
| 637ecfa | 161.0 | 85.8 | 39.8 | 200.9 |
| b1ddee7 | 164.3 | 85.3 | 47.0 | 211.3 |
| 637ecfa | 163.0 | 84.3 | 39.5 | 202.5 |
| b1ddee7 | 164.1 | 86.4 | 46.7 | 210.8 |
| 637ecfa | 163.3 | 84.6 | 40.3 | 203.5 |
| b1ddee7 | 163.7 | 84.9 | 46.6 | 210.3 |
| **Median before** | 163.0 | 84.6 | 39.8 | 202.5 |
| **Median main** | 164.1 | 85.3 | 46.7 | 210.8 |

The app did not change (+1.1 MiB RSS, +0.7 MiB footprint, inside the 3 MiB launch spread of It. 12). **The core grew by 6.9 MiB, and the agent by about as much.** Plain core (`dev/perf-idle-core.sh`, 5, 30 and 60 s all equal): 35.7 MiB before, 43.0 MiB at main. Agent (`dev/perf-idle-agent.sh`, new in this PR; `agent run`, fresh dirs, in-memory secrets, no client): 35.5 MiB before, 43.5 MiB at main, flat from 5 to 60 s. The It. 17 figure for main at its close (`187a328`, 197.8 MiB combined) is a different day and build; the same-day pair above is the comparison.

**Where it comes from.** Bisecting the plain core's idle RSS (8 s after start, release flags) over the iteration 18 merges:

| Commit | What it adds | Core idle RSS MiB | Binary MiB |
|---|---|---:|---:|
| `637ecfa` | before | 35.4 | 70.0 |
| `7465daf` PR 0 contract | protos, ADRs | 35.5 | 70.2 |
| `4dcb9fc` S1 | spike only | 35.4 | 70.2 |
| `9e0c942` PR 1b | access model | 35.6 | 70.2 |
| `2dbdeaa` PR 5 | assistant providers, `anthropic-sdk-go` | **41.0 (+5.4)** | 86.4 (+16.2) |
| `acbf0f8` PR 7, `9681501` PR 2, `bdf4802` PR 6 | | 40.6, 40.5, 41.3 | 86.4 to 86.5 |
| `5a1896a` PR 3 | MCP service, `go-sdk` | **43.6 (+2.3)** | 88.3 (+1.9) |
| `310a537` PR 8, `b37c5ff` PR 4, `b1ddee7` | | 43.4, 43.3, 43.7 | 88.3 to 88.4 |

The two SDKs account for it, not the feature code. A program that only blank-imports the packages (no calls) idles at 3.8 MiB bare, 9.5 MiB with `anthropic-sdk-go`, 9.2 MiB with the MCP SDK and 11.1 MiB with both. Package init heap (`GODEBUG=inittrace=1`) grew only from 3.40 to 3.75 MiB across the iteration, so the rest is pages of a 18 MiB larger binary and its runtime metadata, which a lazy construction of the providers or the MCP server cannot avoid. The S1 estimate of +4.9 MiB for `anthropic-sdk-go` was a symbol-size figure; the real binary grew 16.2 MiB at PR 5. The plan said "the MCP server allocates nothing until a client connects", which is true of its heap but not of the linked binary.

Options (a decision for the owner, not taken here): record the +8 MiB in ADR 0041 and ADR 0028 and re-baseline; or replace `anthropic-sdk-go` with a small `net/http` client on the SSE parser `openai.go` already has. The second saves little: with the MCP SDK still linked, the import experiment puts `anthropic-sdk-go` at about 1.9 MiB, so it would not restore the budget on its own. Neither was tried.

### Agent with one idle MCP client

`TestIntegrationPerfMcpBridge` (`core/cmd/queravued/mcp_perf_integration_test.go`, tag `integration`, `MCP_PERF=1`): builds `queravued` with `-trimpath -ldflags '-s -w'`, starts `agent run` as its own process, creates one READ connection through gRPC, attaches an MCP client through `queravued mcp` (`mcpsdk.CommandTransport`, initialize, `tools/list`, nothing more) and reads `ps -o rss=` 30 s after each step. Two runs:

| Step | Run 1 MiB | Run 2 MiB |
|---|---:|---:|
| Agent, no connection, no client (5 s / 30 s) | 43.7 / 43.7 | 43.7 / 43.6 |
| One saved connection | 45.1 | 45.1 |
| One idle MCP client attached | 46.7 (+1.6) | 46.5 (+1.4) |
| `queravued mcp` bridge process itself | 39.8 | 40.5 |

The client costs the agent 1.4 to 1.6 MiB, inside the +5 MiB budget. The bridge is a second `queravued` process per client, 40 MiB of RSS outside the agent, which is the same linked binary (the `mcp` subcommand shares the SDK-laden `main`). Not measured: wake-ups per minute (`top` gave nothing usable in It. 15 either).

### `run_query` overhead

Query: `SELECT g, md5(g::text), (g * 1.5)::numeric(10,2), now() FROM generate_series(1, 1000) g`, 1,000 rows by 4 columns, `limit: 1000`, reply 77 KiB of JSON. 20 warm-ups, then 300 calls.

| Path | p50 | p95 |
|---|---:|---:|
| Direct pgx query, `rows.Values()` on every row (run 1, run 2) | 1.94, 1.80 ms | 2.82, 2.59 ms |
| MCP client → `queravued mcp` → gRPC → agent → PostgreSQL (run 1, run 2) | 10.08, 9.89 ms | 12.82, 13.10 ms |
| **Overhead through the bridge** | **8.1, 8.1 ms** | **10.0, 10.5 ms** |
| In process: `engine.Executor.Execute` into a counting sink | 1.05 ms | 1.47 ms |
| In process: `run_query` over the SDK's in-memory transport | 7.30 ms | 10.43 ms |
| In process overhead | 6.25 ms | 8.96 ms |

The overhead is the tool's own work, not the bridge: of the 8.1 ms through the bridge, 6.3 ms is already there with no process hop. Allocation (`runtime.MemStats.TotalAlloc` per call, in process, client and server in one process): 0.31 MiB for the direct call, 5.21 MiB for `run_query`. An allocation profile (`-memprofile`, rate 1, `alloc_space`) puts 78% of it under the server's request handler: the tool's own `query` 22% (engine and row decoding), the SDK's `applySchema` (which parses the whole reply again) 19%, and marshalling the response frame 27%; the remaining 22% is the in-process client decoding the reply. So about 4.0 MiB per call (3.7 MiB above the direct call) is server side, over the 2 MiB budget if the budget means churn; if it means retained memory, the number that matters is the agent's RSS: it rose 16.4 and 16.9 MiB over its idle value during the 320 calls and stayed there 30 s later, which is Go keeping its heap (and macOS keeping the pages, as in It. 13). Whether it plateaus under longer load was not run. The first candidates for the 6 ms were the output-schema validation and the double JSON encoding; the follow-up below tests them.

#### Follow-up: encode the `run_query` reply once (2026-12-16)

The SDK's typed tool handler marshals the output, parses it back into `any` to validate it against the output schema (`applySchema`), then the wire encoder reformats it again. `run_query` now registers with the same output schema but returns a finished `CallToolResult` (structured content and the text fallback from one `json.Marshal`), so the SDK skips its marshal, parse and validation. The `tools/list` schema and the reply bytes are unchanged. Same machine, same query, `make perf-mcp` harness (`TestIntegrationPerfRunQueryOverhead`, three runs each, in-process over the in-memory transport):

| In process, `run_query` | p50 | p95 | Allocated per call |
|---|---:|---:|---:|
| Before | 7.28, 7.21, 7.10 ms | 9.93, 10.18, 9.27 ms | 5.22, 5.26, 5.23 MiB |
| After | 6.58, 6.27, 6.02 ms | 8.93, 8.41, 9.00 ms | 4.02, 4.01, 3.97 MiB |

Allocation drops 23% (about 1.2 MiB), p50 about 0.9 ms. Through the bridge (`TestIntegrationPerfMcpBridge`, three runs after): overhead 8.3, 6.9, 7.8 ms p50 and 11.2, 9.2, 10.9 ms p95, against 8.1 ms and 10.0 to 10.5 ms before. The bridge p95 did not move beyond run-to-run noise (direct pgx p50 varied 0.8 to 1.8 ms between runs), so **p95 is still at the 10 ms limit and allocation is still over 2 MiB**.

The remaining 4.0 MiB per call, from the allocation profile: the SDK encoding the response frame (about 1.3 MiB, the reply goes out twice, as structured content and as the text fallback), the engine read and `ChartData` build (about 0.8 MiB), the row sizing in `replyFromChart` (0.2 MiB) and the reply encode (0.5 MiB), and the in-process client decoding (0.55 MiB). Getting under 2 MiB means changing the reply shape (dropping the text copy would break clients that read only `content`) or the SDK, so it is left as a decision rather than done here.

### `describe_schema` on 500 tables

The seeded 500-table schema (`dev/seed/postgres/large/01_500_tables.sql`: schema `large`, 500 tables, about 7,500 columns, one foreign key per non-base table) through the same bridge, `schema: "large"`.

| | Result (run 1, run 2) |
|---|---|
| First call after the agent started, first page of 100 tables (112 KiB) | 129 ms, 120 ms |
| 30 warm calls, first page | p50 116.5 and 116.2 ms, p95 143.4 and 139.8 ms |
| All 5 pages | 566 ms, 572 ms |

No cache is involved: each call lists the objects and inspects the 100 tables of the page again. The budget is 300 ms for the first page.

### Context builder

`BenchmarkBuild500Tables` (`core/internal/assistant/context_bench_test.go`): `Build` on the 500-table fixture of the budget test, a generate question that names `orders`, `-count 3`:

| ns/op | B/op | allocs/op | tables kept | estimated tokens |
|---:|---:|---:|---:|---:|
| 225,607 / 225,109 / 225,819 | 402,700 | 3,055 | 298 of 500 | 7,706 of 8,000 |

0.23 ms against the 50 ms budget, 220 times under it (`TestBuildStaysWithin50ms` keeps the gate). It covers `Build` only. Not measured: `Source.Load` (assembling the catalog from the completion snapshot and the diagram graph), which reads caches that exist already (graph of 500 tables: 27 ms p95 in It. 9).

### Assistant panel frames while streaming

`app/integration_test/assistant_perf_test.dart` (`make test-perf-assistant`): profile build of the real app and core, docker PostgreSQL, a fake OpenAI-compatible provider in the test process that streams one reply of 8,049 characters (about 2,000 tokens at 4 characters per token) as 200 SSE chunks of about 10 tokens every 50 ms, so 10.6 s at about 190 tokens/s. The window is 1600×1000. Frames come from `addTimingsCallback` between tapping Ask and the reply being parsed, 16 ms pump steps, panel open with the diff view of the reply. Two runs:

| | Frames | p50 | p90 | p95 | p99 | Worst | Over 16.7 ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| Build (UI thread), run 1 | 646 | 1.02 | 1.30 | 1.47 | 1.98 | 13.0 | 0 |
| Build (UI thread), run 2 | 648 | 1.07 | 1.36 | 1.51 | 1.84 | 10.3 | 0 |
| Total span, run 1 | 646 | 1.21 | 1.54 | 1.74 | 4.34 | 26.6 | 1 |
| Total span, run 2 | 648 | 1.24 | 1.61 | 1.73 | 2.91 | 32.6 | 1 |

Raster time reads 0.00 ms on this macOS backend (as in the diagram and compare runs), so only the UI thread is measured; one frame in each run has a total span over 16.7 ms, not located. App RSS (`ProcessInfo.currentRss`, profile build, so about 55 MiB above a release build): 220.3 and 219.3 MiB with the panel closed and connected, +5.0 and +5.4 MiB once the panel is open and the prompt typed, +12.9 and +13.5 MiB after the stream. Typing into the prompt needs `controller.text` here: `tester.enterText` does not reach the field under `flutter drive`.

### Time to first token

Measured: the Ollama 0.40.22 preset (`reasoning_effort: "none"` as S1 found) with `gemma4:12b-it-qat` (7.2 GB) on this Mac. `Usage.FirstTokenMillis`, request sent to first content delta.

| Case | First token |
|---|---|
| 23 corpus questions on the seeded schema, model already loaded | 3.05 to 3.30 s, p50 3.19 s |
| 500-table context (298 tables), first request, model not loaded | 49.5 s |
| Same prompt again, three runs | 149, 108, 109 ms |

The 500-table case is the long-prefix case: Ollama counted 12,279 input tokens for it, and the repeat is served from its prompt cache (the schema block is stable on purpose). Not measured: Anthropic and OpenAI, because this environment has no API key; the hosted numbers are the providers' and `TestLiveAnthropic` / `TestLive*` run when a key is set. Two findings from the run:

1. **The default Ollama context is too small for a large schema.** Ollama picked `default_num_ctx=4096` on this Mac, and the 500-table request failed with HTTP 400 "the prompt is longer than the context length". Raising the server's `OLLAMA_CONTEXT_LENGTH` to 16384 fixed it. The OpenAI-compatible endpoint cannot set the context per request. What the UI shows for that 400 was not checked.
2. **`EstimateTokens` undercounts this tokenizer by about 37%.** It estimated 7,706 tokens (characters / 4) for the schema prompt and Ollama counted 12,279 (the real count is 59% above the estimate). The 8,000-token `SchemaTokenBudget` is therefore about 12,000 real tokens for identifier-heavy schemas with this model.

### Quality corpus

A corpus now exists: `core/internal/assistant/testdata/quality/corpus.json`, 23 cases over the seeded PostgreSQL schema (`dev/seed/postgres/01_schema.sql`): 20 questions (selects, joins, groups, a NOT EXISTS, a view, the Unicode table, a range count) and 3 "fix this error" cases. Each has an expected statement. The runner is `core/internal/assistant/quality_test.go` behind the build tag `quality` (`make test-assistant-quality`; `OLLAMA_MODEL` and/or `ANTHROPIC_API_KEY` choose the providers). It builds the context with `assistant.Build` from the live schema (tables, views, keys), asks the provider, then runs the generated and the expected SQL in a read-only transaction and compares the result rows as text, ignoring column names, and ignoring row order unless the case says `ordered`. A statement that does not run counts as not executable; one that runs with other rows counts as executable but wrong. `TestQualityCorpusIsExecutable` checks that every expected statement runs and returns rows without any provider.

Run once against Ollama `gemma4:12b-it-qat`, default temperature, single sample:

| Provider | Executable | Correct result | First token p50 |
|---|---:|---:|---:|
| Ollama gemma4:12b-it-qat | 23 / 23 | 23 / 23 | 3.19 s |
| Anthropic | not run (no key) | not run | not measured |
| OpenAI-compatible hosted | not run (no key) | not run | not measured |

This is a smoke test, not a ranking: the seeded schema has 10 tables and 3 to 4 rows each, the questions are short, and a 12B model solves all of them. It will show regressions in the prompt or the parsing, and the corpus is smaller than the 40 questions of the plan; the harder cases (500-table schemas, ambiguous names, dialect quirks) are not in it yet.

### What was not measured

- Anthropic and OpenAI time to first token, and the quality corpus on them (no key).
- Wake-ups per minute of the agent with a client attached.
- `run_query` and agent memory under sustained load (only 320 calls), and a CPU profile of the 6 ms in-process overhead.
- `Source.Load` on the 500-table schema.
- Raster time of the panel (this backend reports zero), and the one frame over 16.7 ms.
- Only one machine, one run for the idle table's before and after beyond the three launches, and Flutter 3.47.9 locally against CI's 3.50.3.
