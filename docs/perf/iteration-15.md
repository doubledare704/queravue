# Iteration 15 performance

## Lane P

### Idle RSS of `queravued agent run` (PR 1)

Method: build `queravued` with `go build`, start `agent run` with a fresh state and config dir and the in-memory secret store, read `ps -o rss=` 3 s after start, attach one `Health` stream for 5 s, cancel it, wait 60 s, read `ps -o rss=` again. The 10 s lease grace expired during the wait, so the sessions-close and `debug.FreeOSMemory` path ran (there were no open sessions to close).

| Point | RSS |
|---|---|
| 3 s after start | 34.2 MiB |
| 60 s after the client detached | 26.6 MiB |

Machine: macOS 27.2 on Apple Silicon, Go 1.27.4, one run. The budget in AGENTS.md is 150 MiB for UI plus core, so the agent alone uses about 18% of it. A run with open connections and spooled results is not measured here; the lease exists to return to this figure after them.

## Lane J

### Idle RSS with 50 jobs (PR 4)

Method as in Lane P: `go build`, `agent run` with a fresh state dir, the in-memory secret store and 50 enabled nightly cron jobs (none due), RSS 3 s after start, one `Health` stream attached for 5 s, RSS 60 s after it detached. The baseline is `origin/main` before PR 4 (no scheduler), measured back to back on the same machine, same jobs directory.

| Binary | 3 s after start | 60 s after the client detached |
|---|---|---|
| main without the scheduler | 34.0 MiB | 36.4 MiB |
| PR 4, 50 jobs | 38.8 MiB | 40.5 MiB |

The scheduler, the job files, `tasks.db` and the embedded zone database add about 4 MiB. Both figures are above the 35 MiB budget on this machine today, and above the 26.6 MiB Lane P recorded for the same method, so the machine and toolchain differ from that run; the delta is the number to watch. Not yet examined: where the 4 MiB goes (candidates: the second SQLite connection's page cache, `time/tzdata`, protojson), and why RSS does not fall after the lease grace as it did in Lane P. macOS 27.2, Apple Silicon, one run each.

### Export runner memory gate (PR 5)

Method: `LOAD_PERF=1 go test -tags=integration,duckdb -run TestIntegrationPerfExportThroughRunner ./internal/tasks/` in `core/`. A 1,000,000-row Postgres table (bigint, text, numeric, timestamptz, boolean, text) is exported by the EXPORT runner to a file under an output root. RSS is sampled every 100 ms with the It. 13 sampler; the budget is the It. 13 one (+60 MiB over the baseline), plus 25 MiB for Parquet's DuckDB.

| Format | Time | File | RSS baseline | RSS peak | Growth | Budget |
|---|---|---|---|---|---|---|
| CSV | 0.8 s | 90.8 MiB | 27.3 MiB | 37.9 MiB | +10.6 MiB | +60 |
| NDJSON | 1.6 s | 145.1 MiB | 38.0 MiB | 39.4 MiB | +1.4 MiB | +60 |
| SQL | 1.1 s | 103.3 MiB | 39.4 MiB | 39.8 MiB | +0.4 MiB | +60 |
| Parquet | 1.4 s | 18.9 MiB | 39.8 MiB | 107.3 MiB | +67.5 MiB | +85 |

The runner path adds a temp file and a rename to what the gRPC export did; memory stays flat for the streaming formats. Parquet runs after the others in one process, so its growth includes DuckDB's first load. macOS 27.2, Apple Silicon, Go 1.27.4, Postgres in OrbStack, one run.

### Import runner memory gate (PR 7)

Method: `LOAD_PERF=1 go test -tags=integration -run TestIntegrationPerfImport1GiBThroughRunner ./internal/tasks/` in `core/`. A generated 1 GiB CSV (six columns, 11.1 million rows) is written under an input root and loaded by the IMPORT runner into an existing Postgres table. RSS is sampled every 100 ms with the It. 13 sampler; the budget is the It. 13 one (+60 MiB over the baseline).

| Format | Time | Rows | RSS baseline | RSS peak | Growth | Budget |
|---|---|---|---|---|---|---|
| CSV | 88.7 s | 11,139,172 | 35.8 MiB | 40.2 MiB | +4.4 MiB | +60 |

The runner path reads the file from disk and counts bytes, as the gRPC import did from the stream; memory stays flat. The run shared the machine with `golangci-lint` and the full test suite, so 125k rows/s is a floor, not a throughput figure. The count in the table equals the count the run reported. macOS 27.2, Apple Silicon, Go 1.27.4, Postgres in OrbStack, one run.

## Close-out (PR 12)

### Idle RSS on a release build

Method: `make core` (stripped, `-trimpath`), `agent install --mode=process` and `agent start` with a fresh config dir and the in-memory secret store, no client attached, `ps -o rss=` at about 5, 30, 60, 90 and 120 s.

| Point | RSS |
|---|---|
| ~5 s | 36.5 MiB |
| ~60 s | 36.6 MiB |
| ~120 s | 36.6 MiB |

The budget is 35 MiB, so it is missed by about 1.6 MiB; ADR 0028 records this. Wake-ups per minute were not measured (`top` reported nothing usable). macOS 27.2, Apple Silicon, Go 1.27.4, one run.

### Exit test

`make test-e2e-agent` passes on this machine: it builds `queravued`, starts the agent in process mode, a Flutter integration test creates a SQLite connection (10,000 rows), a webhook channel and a ONCE export job 20 s ahead, the orchestrator kills that UI with SIGKILL, the agent writes the CSV (10,000 rows, id sum checked) and sends the signed webhook with the same agent pid, and a second UI attaches and shows the run, its log and the delivery. The registered LaunchAgent label is never touched.
