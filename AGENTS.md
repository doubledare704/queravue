# AGENTS.md — Queravue

Instructions for AI coding agents (Claude Code, Codex, Cursor, Gemini CLI, ...) and humans.
Product scope lives in `PRD.md`; delivery plan in `ROADMAP.md`; decisions in `docs/adr/`.

## What this is
Queravue is a native desktop DB GUI for SQL + NoSQL engines.
- **UI:** Flutter desktop app in `app/`.
- **Core:** Go sidecar process in `core/`. It owns all DB I/O.
- **Contract:** gRPC/protobuf in `proto/`. This is the only way UI and core talk.

## Repo layout (target; create pieces as iterations need them)
```
app/                    Flutter desktop app
  lib/
    core_client/        generated gRPC stubs + sidecar launcher
    features/<feature>/ UI by feature (connections, editor, grid, schema, mongo, redis, ...)
    shared/             widgets, theme, utils
  test/  integration_test/
core/                   Go module: github.com/<owner>/queravue/core
  cmd/queravued/        sidecar entrypoint
  internal/api/         gRPC service implementations (thin)
  internal/atomicfile/  atomic config/state file writes
  internal/engine/      Engine interface, capabilities, registry
  internal/engine/sqlutil/  shared SQL batcher, args, tx, keyword helpers
  internal/engine/<name>/  one package per engine (postgres, mysql, mssql, oracle, sqlite, clickhouse, duckdb, mongo, redis)
  internal/secrets/     OS keychain access
  internal/netpath/     SSH tunnels and TLS dialers
  internal/tasks/       scheduler
  internal/mcp/         MCP server
proto/queravue/v1/      .proto files (buf)
dev/docker-compose.yml  test databases
docs/adr/               architecture decision records
```

## Commands
```bash
# test databases
docker compose -f dev/docker-compose.yml up -d

# contract (run after any .proto change; commit generated code)
cd proto && buf lint && buf generate

# core
cd core && go build ./... && go test ./... && golangci-lint run
cd core && go test -race ./internal/<pkg>/...  # run with -race on touched packages
cd core && go test -tags=integration ./...      # needs docker DBs
cd core && CGO_ENABLED=1 go build -tags duckdb ./... && CGO_ENABLED=1 go test -tags duckdb ./...   # with the cgo DuckDB engine (make core-duckdb)

# app
cd app && flutter pub get && flutter analyze && flutter test
cd app && flutter run -d macos
make app-build-linux    # Linux bundle with the core embedded (CMake install rule)
make app-build-windows  # Windows bundle, from Git Bash
```

## Architecture rules
1. **UI never talks to a database directly.** All DB access goes through core via gRPC.
2. **Contract first:** change `.proto`, then regenerate, then implement core, then UI. Never break field numbers; deprecate instead.
3. **Engines implement capabilities, not one fat interface.** Base `Engine` (connect, ping, close, execute) plus optional interfaces (`SchemaInspector`, `Explainer`, `DocumentStore`, `KeyValueStore`, `Monitor`, `UserManager`). Core reports capabilities and the UI enables features based on them. Never use `if engine == "postgres"` in the UI.
4. **Results stream.** Queries return a server stream of row batches (default 500 rows). Never collect a full result set in memory, in core or UI.
5. **Everything is cancellable.** Pass `context.Context` through every core call; the UI exposes cancel for any operation > 300 ms.
6. **Core must not crash.** Recover panics at the gRPC boundary and in each driver goroutine; return typed errors.

## Code style: names over comments
Code explains itself through naming. Files stay small; comments do not pad them.
- Name classes, methods, variables, fields and tests so that a reader needs no comment to know what they are and do. If you feel the urge to comment a block, first try a rename or extracting a well-named function.
- Do not comment what the code already says: no doc comment that restates the name (`// Close closes the connection`), no per-field or per-line narration, no section banners, no commented-out code, no change-log or "added in PR x" notes.
- A comment is allowed only for what names cannot carry: a non-obvious *why* (a server quirk, a workaround, a trade-off, a hidden invariant, a concurrency or security constraint). Write it as one short line directly above the code it explains, never trailing.
- Exported Go identifiers need a doc comment only when the linter requires one or when it adds information beyond the name. Keep it to one sentence. Dart: same rule, no `///` that repeats the member name.
- Anything longer than two lines is documentation, not a comment: put it in `docs/` (engine notes in `docs/engines/`, decisions in `docs/adr/`) and, if needed, point to it with a one-line comment.
- When you touch a file, remove comments in the lines you change that break these rules. Do not mass-strip comments in code you are not changing.

## Shared primitives (reuse before writing new helpers)
- **SQL engines (`internal/engine/sqlutil` & `internal/engine`):** use `sqlutil.RowBatcher` (slab-backed), `sqlutil.ToArgs`/`AppendArgs`, `sqlutil.RollbackWithTimeout`, `sqlutil.RunTransaction`, `sqlutil.LeadingWord`, `engine.CheckLoadWidths`, and `(*engine.TableDetails).ComputeEditability`.
- **SQL lexing, quoting & DDL (`internal/sqlsplit`, `internal/sqldialect`):** use `sqlsplit.Tokenize` and `sqlsplit.UnquoteIdent`; quote/paginate/build DDL through `sqldialect.For` and `ddlProfile`. Never hand-roll SQL scanners, string-replace pagination, or `strings.Contains(strings.ToUpper(sql), ...)` keyword checks.
- **Read-only queries (`internal/readonly`):** use `readonly.Guard` to accept a single read statement, `readonly.ExecutorFor` to pick the read-only executor under the production policy, and `readonly.ForbiddenMongoOperator` for Mongo filters and pipelines. Never re-check read-only-ness with a new scanner.
- **gRPC API layer (`internal/api`):** keep handlers thin (proto ↔ domain translation only; move orchestration, graph resolution, and multi-step workflows into their domain package). Reuse `api/helpers.go` (`isProduction`, `recordHistory`, `historyErrorText`, `getSession`, `getCapability`, `beginSession`, `spoolStreamSink`, `discardSink`).
- **Persistence & formats:** use `internal/atomicfile.Write` for config/state files, `internal/dataformat` (`WriteJSONString`, `UniqueColumnNames`) for JSON/column helpers, and `internal/tasks/runner_common.go` for task-runner lifecycle.

## Go conventions
- Go ≥ 1.23. `gofmt`/`goimports`; `golangci-lint` clean.
- Wrap errors with context: `fmt.Errorf("postgres: list tables: %w", err)`. No `panic` for control flow.
- `context.Context` is the first param of anything doing I/O.
- Logging: `log/slog`, structured. **Never log credentials, connection strings with passwords, or row data.**
- **Goroutines:** every spawned goroutine must have `defer recover()` + `slog.Error` and a bounded shutdown path (`sync.WaitGroup` or cancellation channel).
- **Locks:** never hold a mutex across blocking I/O (DB/network RPCs, disk reads/fsync, OS keychain calls, or `Close()` that waits on goroutines). Snapshot under lock, unlock, then perform I/O. Return deep clones (`Clone()`) of mutable structs/maps/pointers from concurrent stores.
- **Cleanup contexts:** run `ROLLBACK;`, cursor kills (`closeCursor`), and teardown with a short-timeout `context.WithoutCancel(ctx)` / `context.Background()` — never with an already-cancelled request `ctx`.
- **SQL & drivers:** always check `rows.Err()`, close intermediate rowsets before issuing another query on the same connection, and cancel child query contexts on `engine.ErrStop`. Guard closed connections with a mutex-backed `live(op)` helper.
- **Hot paths & memory bounds:**
  - Precompute per-column metadata before `rows.Next()`; avoid per-cell `strings.ToUpper`/regex/slice allocations in scan and serialization loops.
  - Never use `time.After` inside loops (use `time.NewTimer` + `defer Stop()` or `time.NewTicker`).
  - Bound every in-memory map, pool, queue, and recursive parser (cap + eviction/reservoir sampling, ring buffers with `clear()` on reslice, explicit recursion depth limit).
  - Batch metadata/pragma queries and push filters (`$match`, SQL joins, indexed cutoffs) to the DB instead of N+1 loops or `NOT IN (SELECT ... LIMIT N)`.
- **Secret updates:** back up/write new secrets before mutating or deleting old ones, and delete stale secrets only after persistence succeeds.
- **File size:** keep `.go` files focused (target ≤ 450 LOC); split by responsibility rather than growing multi-responsibility files.
- Tests: table-driven unit tests; integration tests behind `//go:build integration` using docker-compose DBs or testcontainers-go.
- Prefer pure-Go drivers (avoid cgo) except DuckDB.

## Flutter / Dart conventions
- Latest stable Flutter; `flutter analyze` must be clean (`very_good_analysis` or `flutter_lints`).
- State management: Riverpod, plain Notifiers without codegen (ADR 0002). Feature-first folders.
- No business logic in widgets; widgets call providers/controllers, which call `core_client`.
- Large data: only virtualized lists/grids; never build widgets for off-screen rows.
- Keyboard-first: every main action has a shortcut and a command-palette entry.
- Golden tests for key widgets; integration tests drive the app against a real core + docker DBs.

## Performance budgets (from PRD — check on any change to the grid, streaming or startup)
- Idle memory (UI + core) ≤ 150 MB. 1M-row result ≤ +200 MB.
- Cold start ≤ 1.5 s on Apple Silicon. Autocomplete ≤ 50 ms.

## Security
- Secrets only in the OS keychain via `internal/secrets`. Config files hold references, not passwords.
- Core listens on an `AF_UNIX` socket on every OS, including Windows (ADR 0029), in a user-only `run/` directory; reject requests without the token.
- Connections flagged `production` default to read-only in the MCP server and require confirmation for destructive statements in the UI.

## Working agreement for agents
- Work iteration by iteration from `ROADMAP.md`. Keep PRs small and focused on one roadmap item.
- Before coding: read the relevant PRD section and ADRs. If a decision isn't covered, propose an ADR instead of guessing.
- Definition of done: builds + `golangci-lint` + unit tests (`-race` on touched packages, `-tags duckdb` when touching `duckdb`/`transfer`) green; integration tests added for new engine behaviour; budgets not regressed; docs/ADR updated.
- Don't add dependencies without a reason in the PR description; prefer well-maintained, permissively licensed packages (MIT/BSD/Apache).
- Don't copy code, UI assets, text or branding from VisuaLeaf or other proprietary tools. Re-implement features from their descriptions only.
- Ask before: changing the proto contract in a breaking way, adding cgo deps, changing the security model.
