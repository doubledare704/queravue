# ADR 0031 — Jobs on production connections

**Status:** Accepted · 2026-12-03

## Context
A job runs with nobody to confirm a destructive statement, so the confirmation moves to save time and the run re-checks it. Related: ADR 0009 §8 (production confirmation), 0012 §5, 0030.

## Decision

1. **Read-only by default.** A `SCRIPT` job on a production connection has `allow_writes=false`. Core classifies each statement with `sqlsplit` (read-only, write, DDL; anything it cannot classify counts as a write). A Mongo script cannot be classified, so it always counts as write-capable. `EXPORT` is read-only. `IMPORT` always writes.
2. **Confirm at save, not at run.** Saving or enabling a job that can write to a production connection (a script with writes and `allow_writes=true`, or an import) returns `CONFIRMATION_REQUIRED` listing what it will do (statement classes and counts, the target), until the call carries `confirmed=true`. The confirmation is stored as a pin: the script's SHA-256 (or the import spec's hash), the time and the classes.
3. **The run re-checks.** At run time core reads the connection again and the file again:
   - If the connection is now production and the job has no valid pin: `FAILED`, `CONFIRMATION_REQUIRED`, nothing executed. This catches a flag set after the save.
   - If the script's hash differs from the pin: `FAILED`, `SCRIPT_CHANGED`. Editing the file means saving the job again, which asks again. Inline scripts are hashed on save, so they cannot drift.
   - With `allow_writes=false`, every statement is classified again before it runs; a write stops the run with `WRITE_NOT_ALLOWED`.
4. **Run now** on a production job that can write asks again in the UI (`confirmed=true` on `RunJobNow`), since a person is present.
5. **Defence in depth (stretch, not gated):** where the engine can open a read-only transaction or session (PostgreSQL, MySQL family), a read-only job uses it.
6. Production changes nothing for notifications. Exports of production data are not blocked; the editor shows a note about load, and the default timeout applies.
7. Accepted limit: if a connection is edited to point at another server while keeping its flag, the pin does not notice. The flag is the user's statement about the connection.

## Deviations from the proposal
- None found. The exit test does not run a production-flagged job; save-time confirmation, pins and the run-time re-check are covered by core and widget tests only.
