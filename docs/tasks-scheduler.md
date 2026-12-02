# Task scheduler (core/internal/tasks)

Implements ADR 0030 and 0033 §1 to §3 and §6. Triggers are evaluated by `tasks/schedule` (see `docs/tasks-schedule.md`).

## Where things live
| What | Where | Owner |
|---|---|---|
| Job definitions | `<config dir>/jobs/<id>.json`, `{"format_version": 1, "job": <protojson of Job>}`, atomic write, human-readable | `Jobs` |
| Runs, log lines, scheduler state, notification outbox | `<state dir>/tasks.db` (SQLite, WAL), `meta.format_version` = 1 | `RunStore` |

A newer `format_version` is refused: `tasks.db` fails to open with `ErrFormatTooNew`; a job file becomes a disabled job with an UNSUPPORTED `definition_error`. A damaged job file becomes a disabled job with an INVALID `definition_error` naming the file. Neither stops other jobs. Files edited by hand are re-read on every tick (by size and mtime).

The `outbox` table is created now and written by PR 8.

## Scheduler rules
- `Tick` is the whole evaluation and takes no sleeps; the loop calls it at least every 30 s and exactly at the next fire. Time comes from the injected `Clock`, wall-clock readings have the monotonic part stripped (`schedule.WallClock`).
- A tick after start, or one that follows a gap of more than two slices, is a catch-up tick: fires in (`last_evaluated`, now] follow the job's policy. `RUN_ONCE` runs the latest fire when it is inside the window (trigger kind `CATCH_UP`); every other fire is recorded `MISSED`. At most 1,000 missed fires per job and tick are recorded.
- `last_evaluated` advances for every job on every tick, disabled jobs included, so enabling a job never back-fills. It is written to `tasks.db` when a fire happens and otherwise every 5 minutes; a stale value after a crash is harmless because the unique fire key (`job|trigger|instant`) rejects a replayed fire.
- Overlap `SKIP` records a `SKIPPED` run; `QUEUE` keeps at most one waiting run. Queue cap 50; a waiting run is `SKIPPED` after the wait limit (30 min). Global limit 2 runs; one run per connection id; one run per job.
- Retries: only `network`, `tunnel_lost`, `timeout` (runner-reported), `secrets_locked` and `server` are retried, with backoff 30 s x2 up to 10 min and 20 % jitter. During the wait the run is `QUEUED`, holds no slot and counts as active for overlap.
- Three consecutive `auth` failures disable the job and say so in the run's reason.
- Timeout and cancel cancel the runner's context. After 30 s without a return the run is `ABANDONED`, the slot stays held until the runner returns. Panics become `FAILED` / `internal`.
- At start, runs found `QUEUED` or `RUNNING` become `INTERRUPTED`; their fires stay used. A graceful stop cancels active runs the same way.
- The run timeout is a clock timer, so on macOS it does not count time asleep (spike S1); a run that spans a sleep can outlive its timeout by the sleep length.

## Logs
`RunLogger` (the `RunLog` a runner gets) cuts lines at 2 KiB, keeps a run's first 500 and last 4,500 lines within 512 KiB, writes batches every 250 ms or 50 lines, and fans lines out to live subscribers through a bounded queue that drops its oldest entries (reported as a gap) instead of blocking. The omitted middle is reported as a gap by `StreamRunLogs`, derived from the missing sequence numbers.

## Retention
After every finished run: 100 runs per job, 90 days, and a 64 MiB soft cap on used bytes. Over the cap the logs of the oldest runs go first, then the oldest runs. Queued and running runs are never pruned.

## Extension points
- `RunSink` (`SchedulerConfig.Sink`): PR 8 implements `Emit(ctx, job, Notification)`; it is called outside the scheduler's locks for `succeeded`, `failed`, `timed_out`, `interrupted`, `abandoned` and `missed` runs.
- `Registry`: PR 5 to 7 register their runners; `ManagerConfig.Runners` takes them at construction.
- `core/internal/api/task_channels.go`: PR 8 replaces the file and defines the four channel RPCs on `*taskChannels`.
- Production confirmation (ADR 0031) is not in this PR; `confirmed` flags are accepted and ignored until PR 6.
