# CLAUDE.md

@AGENTS.md

## Claude Code specifics
- MCP servers for this repo are in `.mcp.json` (Dart/Flutter tooling, gopls).
- After editing Dart, use the Dart MCP `analyze_files` tool and `hot_reload` if the app is running.
- After editing Go, run `go build ./... && go test -race <touched-pkgs> && golangci-lint run` in `core/` before reporting done (also `CGO_ENABLED=1 go build -tags duckdb ./...` when touching `duckdb` or `transfer`).
- Before writing a helper (SQL scanning/quoting, atomic write, API session/history/production check, engine batching/rollback), check "Shared primitives" in `AGENTS.md` first.
- Keep `internal/api/` handlers thin and split `.go` files by responsibility when they approach ~450 LOC.
- Use plan mode for anything touching `proto/` or the `Engine` interface.
- Follow "Code style: names over comments" in AGENTS.md. Default to writing no comments; rename or extract instead. Put explanations that need more than two lines into `docs/` (md files), not into code.
- Keep generated-code, test and implementation files lean: no restating doc comments, no narration of obvious steps.
