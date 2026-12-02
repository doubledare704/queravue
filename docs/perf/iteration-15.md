# Iteration 15 performance

## Lane P

### Idle RSS of `queravued agent run` (PR 1)

Method: build `queravued` with `go build`, start `agent run` with a fresh state and config dir and the in-memory secret store, read `ps -o rss=` 3 s after start, attach one `Health` stream for 5 s, cancel it, wait 60 s, read `ps -o rss=` again. The 10 s lease grace expired during the wait, so the sessions-close and `debug.FreeOSMemory` path ran (there were no open sessions to close).

| Point | RSS |
|---|---|
| 3 s after start | 34.2 MiB |
| 60 s after the client detached | 26.6 MiB |

Machine: macOS 27.2 on Apple Silicon, Go 1.27.4, one run. The budget in AGENTS.md is 150 MiB for UI plus core, so the agent alone uses about 18% of it. A run with open connections and spooled results is not measured here; the lease exists to return to this figure after them.
