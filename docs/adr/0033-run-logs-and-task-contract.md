# ADR 0033 — Run logs and the TaskService contract

**Status:** Accepted · 2026-12-03

## Context
The UI reads jobs, runs and logs from a core it may not have started. The contract is additive and gated by capabilities. Related: ADR 0003 (capabilities), 0027 (streams), 0028, 0030, 0032.

## Decision

1. **What is logged.** `LogEntry{seq, time, level, message}` from the runner's `RunLog`. Messages are structured by the runner: "statement 3 of 12 (UPDATE): 4,210 rows, 1.2 s", "exported 1,000,000 rows, 84 MiB". **Never** row values, statement text, credentials or DSNs. Errors pass through the engine message redactor (ADR 0003, 0024 §10). A canary test enforces it.
2. **Limits.** A line is cut at 2 KiB. A run keeps its first 500 and last 4,500 lines (maximum 512 KiB); lines between are dropped with one "N lines omitted" entry.
3. **Streaming.** `StreamRunLogs(run_id, from_seq)` replays stored lines from `from_seq`, then follows a live run until it ends or the client cancels; a finished run replays and ends. A slow subscriber gets a bounded buffer that drops its oldest lines with a gap marker; it never blocks the runner. Lines reach `tasks.db` in batches (every 250 ms or 50 lines), so a crash loses at most 250 ms.
4. **`TaskService`** (`tasks.proto`), sketched under "Contract".
5. **`AgentService`** (`agent.proto`): `GetAgentStatus` (mode, pid, start time, versions, whether registered with the service manager and its state, scheduler running, active runs, next fire) and `StopAgent(drain, wait)`. `HelloResponse` gains `instance_id` and `run_mode` (additive) and the capabilities `tasks` and `agent`.
6. **Errors** are in-band `TaskError{kind, message, hint}`: `CONFIRMATION_REQUIRED`, `INVALID`, `CONFLICT` (version), `UNSUPPORTED`, `SECRETS_LOCKED`, `PATH_ESCAPES_ROOT`, `AGENT_UNAVAILABLE`. An unknown id is `NOT_FOUND`; a core without the capability is `FAILED_PRECONDITION`.
7. **Protocol version 15.** Additive only; no field numbers reused.

## Deviations from the proposal
- None found; the contract shipped as additive protocol version 15. A restarted UI reads the run summary, delivery status and log of a run it never saw (exit test, second half).
