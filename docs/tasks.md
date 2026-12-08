# Tasks: scheduled jobs and notifications

Jobs run in the core. When the background agent is enabled (Settings, Agent) the core outlives the UI, so jobs run with the app closed; without it they run while the app is open.

## What a job is
A name, a connection (or source and target connections for COMPARE and SYNC) and a kind: SCRIPT (a SQL/MQL script, writes off by default), EXPORT (a table, query or collection to CSV, JSON, Parquet and the other formats), IMPORT (a file from an input folder into a table), COMPARE (scheduled schema and/or data drift check) or SYNC (continuous real-time sync). A job has up to eight triggers (cron, interval, once), a policy (overlap, timeout, retries with backoff, catch-up) and notification rules.

## Using it
- Create a job from the Tasks tab, or from an export or import with "Schedule this".
- Files are read and written only under output folders you approved; the default is `~/Queravue/exports`.
- Production-flagged connections default to read-only jobs and ask again before a job that can write is saved or run now.
- Runs, their summary, delivery status and logs stay in the history (retention caps apply). A run that was cut short by a restart is `INTERRUPTED`.
- Notifications: desktop, signed webhook (HMAC over `timestamp.body`, no row data) and Slack, with a rate limit and a test button.

## Where it is described
- Agent lifecycle, registration and removal: [agent](agent.md)
- Scheduler, storage, catch-up: [scheduler](tasks-scheduler.md); triggers and DST: [schedule](tasks-schedule.md)
- Notifications and channels: [notifications](tasks-notifications.md)
- Decisions: ADRs 0028 to 0033

## COMPARE jobs
- A `COMPARE` job compares schemas (`schema`), table data pairs (`data`, up to 200 pairs with optional ignored columns), or both between a source and target connection.
- Each run writes counts only (differences per change kind, risk counts, unsupported-object counts, and per-table `only_source` / `only_target` / `changed` / `same` row counts) to the run log and `RunSummary`. Diff results and row values are never persisted or logged.
- When `notify_on_drift` is enabled (which requires at least one notification rule listening for `SUCCESS`), a successful run notifies once through the notification outbox only if total differences exceed `drift_threshold` (0 means any difference), with a title naming both connections and a counts-only summary; when `notify_on_drift` is disabled, normal notification rule matching applies.
- The scheduler claims both the source and target connections for the duration of a `COMPARE` run, serializing with other `COMPARE` or `SYNC` jobs on either connection.
- Both sides are read-only; production-flagged connections run data scans in read-only transactions with the production row-rate throttle.

## Tests
`make test-e2e-agent` is the exit test: a UI is killed with SIGKILL after scheduling a one-shot export and a webhook, the agent still runs the job, and a new UI attaches and shows the run. It needs macOS, Flutter and Go; it starts nothing outside a temp directory. `make test-agent-launchd` is the opt-in real LaunchAgent check.
