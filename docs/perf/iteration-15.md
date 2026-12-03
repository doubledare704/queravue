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
