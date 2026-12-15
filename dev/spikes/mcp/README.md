# Iteration 18 spike S1 (throwaway)

Checks the libraries for ADR 0041 §5 and the assistant providers. Nothing here
is imported by `app/` or `core/`; it is its own module so `core/go.mod` stays
untouched. Results are in `docs/perf/iteration-18.md`.

- `.` (`mcpspike`): an MCP server built on `github.com/modelcontextprotocol/go-sdk`
  behind a gRPC bidi stream of JSON-RPC frames (the stand-in for
  `McpService.Session`), and a stdio bridge that pipes frames to it.
  `pipe_test.go` drives it with the SDK's Go client through the bridge.
- `anthropic/`: `anthropic-sdk-go` against an `httptest` server replaying SSE:
  structured output, cancel, refusal, typed errors.
- `ollama/`: Ollama's OpenAI-compatible endpoint with net/http only; skipped
  unless Ollama answers on `OLLAMA_HOST` (default `http://localhost:11434`).

```bash
go test -race ./... # ollama/ needs a running Ollama and takes about 80 s
go build -o mcpspike . && ./mcpspike serve -socket /tmp/qv-mcp.sock -frames frames.log
claude mcp add --scope local queravue-spike -- "$PWD/mcpspike" bridge -socket /tmp/qv-mcp.sock
claude mcp list
```

`serve` appends each client's name, version and protocol to `clients.jsonl`
and, with `-frames`, every inbound frame to a file.
