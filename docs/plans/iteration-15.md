# Iteration 15 plan — Task manager + notifications

**Status:** Done · 2026-12-03 · Protocol version 15 · Built in PRs 0 to 12 and spike S1; the exit test is `make test-e2e-agent`. ADR 0029 changes the security model; the owner accepted D1 to D6, the product defaults and the proposals in the open questions as written on 2026-12-01 (AGENTS.md "Ask before"). ADR 0029 stays Proposed until spike S1 confirms its per-OS assumptions; an assumption that fails is amended in the ADR before PR 0 merges.

## Goal (from ROADMAP)
- Core-side scheduler: cron and interval jobs (run script, export, import; compare arrives in It. 16).
- Task history, logs, retries; desktop notifications and a webhook (Slack included).
- **Done when:** a nightly export job runs while the UI is closed (core runs as a background agent).

The exit criterion as a test (PR 12, details under "Exit test"):
- The app creates a SQLite connection and a job "export table `orders` to CSV" with a one-off trigger 20 s ahead, and the background agent is enabled.
- The test then `kill -9`s the **UI process**. The agent keeps its PID, is not a child of the UI, and runs the job: the CSV appears under the job's output root with the right row count and checksum, and the run is recorded `SUCCEEDED` with its logs.
- The UI is started again, attaches to the same agent PID (no new core is spawned) and shows the run, its logs and the webhook delivery in the Task manager tab.

Added exit criteria:
- Schedules are right: cron in a named time zone survives DST changes (never skips a day, never runs a fixed-time job twice), and a run missed while the machine slept or the agent was down follows the job's catch-up policy.
- A job on a connection flagged production cannot write unless its save was confirmed. A changed script, or a connection flagged production after the save, stops the run instead of running it.
- Notifications go out when the UI is closed (desktop, webhook, Slack), survive restarts and retries, and never carry row data or credentials (canary test).
- Budgets hold (see "Budgets"): an idle agent with no UI and no running job stays under its own RSS budget, and attaching the UI to the agent adds no process.

## What the code says today (it shapes the plan)
- `core/cmd/queravued/main.go`: the UI spawns core with `--socket`, a token in `QUERAVUE_TOKEN` and `--exit-on-stdin-eof`, so core dies with the UI. There is no `tasks` package and no scheduler.
- `core/internal/server/server.go`: the only listener is a Unix socket (`listenUnix`, mode 0600, stale socket removed). **There is no Windows loopback listener**, although PRD §7 and ADR 0001 name one.
- `app/lib/core_client/core_launcher.dart`: socket in a fresh temp dir per launch, a random token, `CoreHandle { socketPath, token, exitCode, kill, shutdown }`. `core_supervisor.dart` already reconnects with backoff when the core dies. An attach handle fits these two interfaces unchanged.
- `core/internal/secrets`: `go-keyring` (macOS drives `/usr/bin/security`, Windows Credential Manager, Secret Service over D-Bus). `godbus` and `golang.org/x/sys` are already in the module graph as indirect dependencies.
- Exports are gRPC streams to the app (ADR 0024 §1). `transfer.ExportSpool` is in `core/internal/transfer`, but `ExportTable` and `ExportCollection` live in `core/internal/api/transfer_service.go`. Jobs need them behind a writer, so PR 5 lifts them (the handlers stay thin).
- `session.Manager.WithOnOpen` starts a completion catalog per session. Jobs must not open sessions; they use `connections.Service.OpenReleasing` directly, so a nightly export builds no catalog, shell or schema cache.
- `connections.Connection.Production` exists; confirmation is `CONFIRMATION_REQUIRED` + `confirmed=true` (ADR 0009 §8).
- `history.db` (SQLite, `modernc.org/sqlite`) is the precedent for a capped local store. Go is 1.26, so `time/tzdata` and `log/slog` need nothing new.

Carry-forward gaps from It. 13 and 14 that this iteration meets:
| Gap | What it means here |
|---|---|
| No cancel RPC for import, export, mock data (It. 13) | Jobs run the pipeline in process, so `CancelRun` cancels a context and the run keeps its summary and committed count. |
| No `single_transaction` import (It. 13) | An interrupted or retried import can leave or duplicate rows. Import jobs default to **no retry** and say so in the editor. |
| Parquet export misses the core memory gate by about 25 MiB (It. 13) | The agent's run budget keeps the same 25 MiB allowance for Parquet. |
| No dry run for a new table's DDL (It. 13) | The job editor previews the DDL with `SchemaDesignService.PreviewDDL` at save, as the import dialog does. |
| App idle memory over budget (It. 12) | Not fixed here, not worsened: an attached agent is the core, so no process is added. |
| Idle tunnel loss has no session-health reporting (It. 10) | A tunnel lost mid-run surfaces as `NETWORK` on the run, which is retryable. |
| Metric history across restarts "belongs to the task manager" (ADR 0027 §4) | **Not in this iteration.** A "sample metrics" job kind is a later candidate; the runner registry (ADR 0030 §2) is the hook. |
| Plan compare and the compare job (It. 14, ROADMAP) | The job kind arrives in It. 16 through the same registry; see ADR 0030 §2. |

## Decisions that need the owner
Security model and architecture (AGENTS.md says ask first). Each has a recommendation, written into the ADR drafts below.

| # | Decision | Recommendation |
|---|---|---|
| D1 | Process model: the core is the agent when the agent is enabled and the UI's child otherwise (one core per user), or a separate scheduler-only agent beside the UI's own core | One core. Two cores would share the connection store, keychain, history and workspace and the task store. ADR 0028 §1. |
| D2 | How the UI authenticates to a core it did not start | Token file (0600) in a 0700 run dir, new token per agent start, plus a peer-uid check on Unix. ADR 0029 §2. |
| D3 | Windows transport (PRD says loopback + token; core has only a Unix listener today) | `AF_UNIX` socket in a per-user `%LocalAppData%` dir; no persistent loopback TCP port. ADR 0029 §3. |
| D4 | Secrets with no UI | Fail closed: `SECRETS_LOCKED`, no file vault, no passphrase cache. Jobs need an unlocked keychain, so they do not run while the user is logged out. ADR 0029 §5. |
| D5 | Core writes job output and reads import files by itself (ADR 0024 §1 said core never opens a UI-sent path) | Only under user-approved **output roots**, with the workspace path rules. ADR 0029 §7. |
| D6 | How the agent is registered | A plain per-user LaunchAgent / systemd user unit / logon task, written by core after an explicit opt-in. Signed helper, `SMAppService` and installers move to It. 19. ADR 0028 §4. |

Product defaults I chose; say if you disagree:
- Catch-up default `RUN_ONCE` within 6 h of the missed time; `RUN_ALL` is not offered.
- Retries: export 3 attempts with backoff, script and import 1.
- Retention: 100 runs per job, 90 days, `tasks.db` soft cap 64 MiB, run log cap 512 KiB.
- Job definitions live in the config dir (not in the workspace or Git): they reference local connection ids and output roots.
- Own cron evaluator instead of a library (a dependency choice): see "Dependencies".
- "Delete old export files" (`keep_last_n`) is built, off by default, and only deletes files that the job's own runs recorded.

## What we build on
| Need | Existing piece | ADR |
|---|---|---|
| Optional features gated by capability name | capabilities, `Hello.capabilities` | 0003 |
| Cancel, per-call contexts | `context.Context` everywhere, statement cancel | 0006 |
| One SSH tunnel per opened connection | `netpath.Tunnel` via `connections.Service.OpenReleasing` | 0018 |
| Export and import pipelines, writers, loaders | `transfer`, `dataformat`, `engine.RowLoader`, `DocumentLoader` | 0024 |
| Statement splitting and classification | `sqlsplit` | 0008 |
| Mongo scripts | `internal/shell` (goja runtime, cancellable) | 0010 |
| Saved scripts, roots, path safety, header `connection:` | `internal/workspace` | 0011 |
| Capped local SQLite store | `internal/history` | — |
| Secrets in the OS keychain | `internal/secrets` | AGENTS.md |
| Production confirmation | `CONFIRMATION_REQUIRED` + `confirmed=true`, `isProduction` | 0009 §8, 0012 §5 |
| Redaction of engine messages | `engine.Redact`, loader message rules | 0003, 0024 §10 |
| Core launch, reconnect with backoff, heartbeats | `CoreLauncher`, `CoreHandle`, `CoreSupervisor`, `Health` stream | It. 0 |
| Memory sampling method | `docs/perf/iteration-12-app-idle.md`, `make perf-*-release` | — |
| Metric tiles, tables, virtualized lists, status bar | `features/monitor`, `features/transfer`, `features/history` | 0004, 0027 |

## Decisions to record (PR 0)
ADRs 0028 to 0033, written as Proposed. 0029 needs sign-off before PR 0 merges; the others are accepted at close-out with deviations noted, as in earlier iterations.

### ADR 0028 — Background agent lifecycle
1. **One core binary, two run modes.** `queravued` today is a child of the UI (`--exit-on-stdin-eof`). A new subcommand `queravued agent run` runs the same core as a long-lived process owned by the OS service manager, with no stdin watching, its paths derived from the state dir, and a token it generates itself. No subcommand keeps today's behaviour. The scheduler runs in whichever mode is active.
2. **One instance per user and config dir.** The scheduler owner holds an exclusive lock on `run/agent.lock` (`flock`; `LockFileEx` on Windows through `golang.org/x/sys`, already in the module graph) for its whole life. It writes `run/agent.json` (pid, start time, socket path, version, protocol version, binary path, mode) atomically once it listens. A stale descriptor (pid dead or lock free) is removed by whoever finds it.
3. **How the UI finds a core** (`AgentLauncher`, a `CoreLauncher`; its handle's `kill()` and `shutdown()` only detach):
   1. Read `agent.json`; if the socket answers `Hello`, attach with the token file.
   2. Agent installed but not answering: ask the service manager to start it (`launchctl kickstart`, `systemctl --user start`, `schtasks /Run`) and wait up to 5 s.
   3. Otherwise spawn a UI-child core as today. If that core finds the lock taken (the agent won a race), it exits with a distinct code and the UI repeats from step 1, at most 3 times.
   The supervisor's heartbeat and backoff loop is unchanged: if the agent dies and the service manager restarts it, the supervisor re-reads the token file and reattaches.
4. **Registration** (opt-in toggle in settings or `queravued agent install`; never automatic):
   - macOS: `~/Library/LaunchAgents/com.queravue.agent.plist`, `RunAtLoad`, `KeepAlive` on crash with a throttle, `bootstrap gui/<uid>`. The program path is the `queravued` embedded in the app bundle. A LaunchAgent runs only while the user is logged in.
   - Linux: `~/.config/systemd/user/queravue-agent.service` (`Restart=on-failure`), `systemctl --user enable --now`. It runs while the user has a session. Running with the user logged out needs `loginctl enable-linger`, which we document and never run for the user.
   - Windows: a Task Scheduler task for the current user, trigger "at logon", least privilege, interactive token, restart on failure, no execution time limit, started hidden. Not a Windows service: a service runs outside the user's logon session, where Credential Manager and the user's profile are not available.
   - No service-manager library. A small package per OS (build tags) shells out to `launchctl`, `systemctl` and `schtasks` and writes unit files from templates covered by golden tests.
   - "UI closed" is the exit criterion, not "user logged out". Logged-out runs are out of scope and documented.
5. **Sessions follow clients.** The UI's open `Health` stream is its lease. When the last lease ends and none returns within 10 s, core closes every interactive session, shell, watch and spool (the existing `OnClose` hooks) and calls `debug.FreeOSMemory()`. Job runs are not sessions and are unaffected. This is how the agent returns to its idle budget after the UI quits.
6. **Version skew.** `Hello` already carries `core_version` and `protocol_version` (the request carries the client version). The UI attaches only on an exact protocol match. On a mismatch (app updated, or an older app started): if no run is active the UI restarts the agent from its own bundled binary, re-registering the unit when the path differs; if a run is active the UI shows "A background job is running; the agent will update when it finishes" with Wait and "Cancel the run and update". The stores carry a `format_version`; a binary refuses to open a newer one with a clear message, and migrations only go forward.
7. **Turning it off.** `agent uninstall` (settings toggle): drain (running jobs finish, up to 60 s, then the user decides), stop, unregister, remove run files. Job definitions stay; the UI-child core now runs the scheduler while the UI is open, and the Task manager says "Jobs run only while Queravue is open". `QUERAVUE_AGENT=off` disables discovery for development and tests.
8. **CLI.** `queravued agent run|install|uninstall|start|stop|status [--json]`. The UI uses `install`, `uninstall` and `status`, so there is one implementation.
9. **Agent log.** `logs/agent.log` in the state dir, size-rotated by core (5 MiB × 3, standard library only), same logging rules as AGENTS.md.
10. **Alternative rejected:** a separate scheduler-only agent next to the UI's core (D1). It halves the always-on surface in name only, since a job can run any script on any saved connection, and it doubles the writers of `connections.json`, history and the secret store, and adds a third process to the idle budget.

### ADR 0029 — Agent security: transport, token, secrets without a UI
Changes the security model; **Proposed — needs owner sign-off.**
1. **Threat model.** Today the token lives only in the UI's and core's process environments, which other processes of the same user can generally read. The agent does not add a new class of attacker. It lengthens the window from "while the UI is open" to "while the user is logged in", and it keeps credential access alive without a person present. We say so in the ADR, and we add no listener that other users can reach.
2. **Run dir and token (D2).** `run/` is created 0700 in the state dir (`$XDG_RUNTIME_DIR/queravue` on Linux when set, else under the state dir). The socket stays 0600. A new random token (at least 128 bits) is written to `run/agent.token` (0600, atomic rename) at every agent start and is required on every request, as now. The UI reads it on each attach. A fixed or long-lived token is rejected.
3. **Windows (D3).** `AF_UNIX` in `%LocalAppData%\Queravue\run\` (the profile directory is user-only by default; the installer sets an explicit ACL on `run\`). No persistent loopback port. If PR S1 shows the Dart side cannot dial `AF_UNIX` on a supported Windows build, the fallback is a loopback listener on a random port written to `agent.json`, with the token in the user-only file and `Host` and `Origin` checks, and the ADR is amended before that PR merges.
4. **Peer check (Unix).** On accept, compare the peer uid (`SO_PEERCRED` on Linux, `LOCAL_PEERCRED` on macOS, through `x/sys/unix`) with the agent's uid. Defence in depth behind the 0600 socket.
5. **Secrets with no UI (D4).** All reads go through `internal/secrets` with a deadline (10 s). A timeout, a locked store or a missing provider is `SECRETS_LOCKED`, which is a typed run error, retryable, never a hang and never a prompt. Behaviour per OS, to be confirmed by spike S1 and recorded in the ADR before acceptance:
   - macOS: items made through `/usr/bin/security` are trusted by `security`, so any of our binaries reading through it does not prompt as long as the login keychain is unlocked. If the keychain is locked the system wants to show a dialog; the deadline turns that into `SECRETS_LOCKED`.
   - Linux: Secret Service over the user's D-Bus (`systemd --user` provides the session bus). The login collection is unlocked by PAM at graphical login; with linger and no login it is locked or absent, which gives `SECRETS_LOCKED`.
   - Windows: Credential Manager is per user and available to a task running in the interactive logon session.
   - No file vault, no passphrase held in memory, no copy of a secret into a job file. Rejected: a vault would need a passphrase after every reboot, which defeats an unattended nightly run.
6. **SSH.** Agent auth needs `SSH_AUTH_SOCK`, which a service unit may not have (macOS launchd usually provides it; `systemd --user` does not by default; verify in S1). A missing agent socket is `SSH_AGENT_UNAVAILABLE`. An unknown or changed host key cannot be answered with no UI, so the run fails with `SSH_HOST_KEY_UNKNOWN` or `_CHANGED` (ADR 0018 §3; there is no ignore path). The job editor's "Run now" is the place to trust a host while the user is present.
7. **Output roots (D5).** The user approves directories (default `~/Queravue/exports`; the list is core settings, like workspace roots). A job's output or input is `root_id` plus a relative path or template. The ADR 0011 §4 rules apply: cleaned, `..` rejected, symlinks resolved and rejected when they leave the root, error `PATH_ESCAPES_ROOT`. Output is written to a temp file in the same directory and renamed, as the app does today. Core never opens a path that is not under an approved root.
8. **The agent adds no inbound network surface and no download of code.** Outbound traffic is the databases, SSH, and notification webhooks. Logging follows AGENTS.md: no credentials, DSNs, webhook URLs or row data.

### ADR 0030 — Jobs: model, schedules, execution, storage
1. **Job** = id, name, enabled, connection id, kind, a kind-specific spec, triggers (at most 8), policy, notification rules, version (optimistic concurrency), timestamps. The job stores the connection **id**, never credentials.
2. **Kinds come from a registry.** `tasks.Runner{ Kind(); Validate(ctx, Job); Run(ctx, Job, *RunEnv) (RunResult, error) }` registered in `tasks.Registry`. `GetTaskCapabilities` lists the registered kinds; the UI offers only those. Kinds in It. 15: `SCRIPT`, `EXPORT`, `IMPORT`. `COMPARE` is a reserved enum value and a reserved `oneof` field number; It. 16 adds a runner and a spec message without touching the scheduler. A job whose kind this binary does not know is shown as "needs a newer Queravue" and fails its runs with `UNSUPPORTED_KIND`. Runners need capabilities of the connection: scripts `execute` or the shell, exports `execute` or `document_store`, imports `bulk_load` or `document_load`; Redis has no job kind yet.
3. **Specs.**
   - `ScriptSpec`: a workspace file (`root_id`, path) or inline text; `.sql` runs statement by statement through `sqlsplit` on one connection, `.mongo.js` runs in the shell runtime. `allow_writes` (default false on a production connection, true elsewhere). Output is counts and timings, never rows.
   - `ExportSpec`: source (table with columns, filter and sort as `ExportTable` takes them; collection with field paths; or a saved query), format and options as in `transfer.proto`, output root, file name template (`{job}`, `{date}`, `{datetime}`, `{run}`, `{ext}` in the job's time zone; a name clash gets `-2`), `keep_last_n` (0 = keep all; deletes only files recorded by this job's runs, still under the root).
   - `ImportSpec`: input root and file, format options, target (existing table or collection with the mapping the dialog chose, or a new table with its DDL), error policy. The mapping is fixed at save; `InferImport` is not run at execution. Missing file: `FAIL` or `SKIP` (default FAIL).
4. **Triggers.**
   - `CRON`: five fields (minute hour day-of-month month day-of-week) with lists, ranges, steps and names, plus `@hourly @daily @weekly @monthly`; day-of-month and day-of-week combine with OR when both are restricted, as in Vixie cron. Evaluated in the trigger's IANA zone, stored as a name. The zone database is embedded (`time/tzdata`, stdlib). The UI never stores "local"; the core suggests a zone and the user confirms (Windows has no IANA name for its local zone without a mapping table).
   - `INTERVAL`: every N seconds, N ≥ 60, fixed-rate from an anchor (no drift, immune to DST).
   - `ONCE`: one instant; the trigger disables itself after firing. Used for "run later" and for the exit test.
5. **DST rules** (pure functions, table-tested on `Europe/Kyiv`, `America/New_York`, `Australia/Lord_Howe`): a fixed-time expression whose time falls in a spring-forward gap fires once at the end of the gap; in a fall-back overlap it fires once, at the first occurrence; an expression with a wildcard hour (`0 * * * *`) fires at every real matching instant. The dedupe key is (trigger, wall-clock time). Never skip a day, never run a fixed-time job twice in a day.
6. **Fire identity.** A run is inserted as `QUEUED` with the unique key (job, trigger, scheduled instant) before anything executes. A crash between fire and run, or a restart replaying the same window, cannot create a second run.
7. **Clock.** The scheduler sleeps in slices of at most 30 s and compares the **wall clock** to the next fire. Go's monotonic timers on macOS do not count time asleep (to be confirmed by S1), so one long timer would fire late after a wake. A gap between ticks of more than twice the slice is treated as a wake or clock change and the schedule is re-evaluated. The budget is at most two wake-ups a minute while idle.
8. **Missed runs.** The scheduler keeps `last_evaluated` per job. On start and after a wake it lists the fires in (`last_evaluated`, now]. Policy per job: `SKIP`, or `RUN_ONCE` (default) when the latest missed fire is within the catch-up window (default 6 h; shown in the editor), otherwise skipped. Every missed fire is recorded as a `MISSED` run so history shows why a night is empty.
9. **Overlap and concurrency.** Per job: `SKIP` (default; the new fire is recorded as `SKIPPED`, reason overlap) or `QUEUE` (at most one waiting). Global limit of concurrent runs (default 2) and **one run at a time per connection**. Waiting runs are FIFO with a wait limit (default 30 min), then `SKIPPED` with the reason. Queue cap 50.
10. **Retries.** Per job: attempts, initial backoff (30 s), factor 2, cap 10 min, 20% jitter. Retried kinds: `NETWORK`, `TUNNEL_LOST`, `TIMEOUT` while connecting, `SECRETS_LOCKED`, `SERVER` marked transient by the engine. Never retried: `AUTH`, confirmation and pin failures, `PARSE`, `MAPPING`, `CONSTRAINT`, `UNSUPPORTED`, `CANCELED`. A job pauses itself after 3 consecutive `AUTH` failures, so a wrong password does not lock a database account. Attempts belong to one run. A next fire that arrives during a retry wait follows the overlap policy.
11. **Timeout and cancel.** Per-run timeout (default 1 h; 10 s to 24 h), as a context deadline. `CancelRun` cancels the context; engines stop server-side work as in ADR 0006. If the runner has not returned 30 s after cancel or timeout, the run is marked `ABANDONED`, an error is logged, and the slot stays held until it returns. Every run goroutine recovers panics into a `FAILED` run with kind `INTERNAL` (AGENTS.md rule 6).
12. **States.** `QUEUED`, `RUNNING`, `SUCCEEDED`, `FAILED`, `CANCELED`, `TIMED_OUT`, `SKIPPED`, `MISSED`, `INTERRUPTED` (a run found `RUNNING` at start; it is not re-run, the fire counts as used, and the user can re-run).
13. **Storage.**
    - Definitions: `jobs/<id>.json` in the config dir, one file per job, atomic writes, human-readable. Output roots and channels (without secrets) are small JSON files next to them.
    - Runs, logs, scheduler state (`last_evaluated`, next fire) and the notification outbox: `tasks.db` (SQLite, WAL) in the state dir, same driver and idioms as `history.db`.
    - Retention: 100 runs per job and 90 days, whichever removes more; the `tasks.db` soft cap is 64 MiB, pruning oldest runs first. A run's summary row outlives its log.
    - Only the scheduler owner writes any of it (ADR 0028 §2). The CLI and UI go through `TaskService`.
14. **Runs use no session.** A runner opens its connection with `connections.Service.OpenReleasing` and its own tunnel, and closes both at the end.

### ADR 0031 — Jobs on production connections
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

### ADR 0032 — Notifications
1. **Channels** are defined once, per user: `DESKTOP`, `WEBHOOK`, `SLACK`. Definitions (name, kind, non-secret options) are a JSON file; the URL, headers and signing secret are in the keychain under refs, and never come back from the API (`has_*` flags, as in ADR 0018).
2. **Rules per job:** (channel, events). Events: `FAILURE` (failed, timed out, interrupted), `SUCCESS`, `MISSED`; "always" is all three. New jobs get desktop on failure. A `FAILURE` rule sends at most one notification per (job, channel) per 15 minutes and reports how many it held back, so a failing every-minute job does not flood. `SUCCESS` is never rate limited.
3. **Who shows desktop notifications.** Core, always, so it works with the UI closed and does not double up with the UI (the UI only shows a status-bar badge). A `Notifier` interface with one implementation per OS, no new dependency: macOS `osascript` (`display notification`; it shows under a generic sender until a signed helper exists, It. 19), Linux D-Bus `org.freedesktop.Notifications` through `godbus` (already in the graph), Windows a PowerShell toast. A notification is title (job name), the status and the duration; no actions.
4. **Webhook.** `POST` JSON, `schema: queravue.run.v1`, event name, job id, name and kind, run id, status, attempt, trigger (`cron`, `interval`, `once`, `catch_up`, `manual`), timestamps, duration, error **kind** and a fixed text for that kind, and a summary of counts (rows, bytes, output path **relative to its root**). The error message from the engine is included only when the channel has "include error message" on (default off), then redacted and cut at 300 characters. Never row data, credentials, absolute paths, connection strings or SQL text.
   - Optional signature: `X-Queravue-Signature: sha256=<hmac>` over `timestamp.body` with the channel secret, and `X-Queravue-Timestamp`.
   - `https` only, except loopback. Timeout 10 s, redirects not followed, response body read up to 4 KiB and dropped.
5. **Slack.** An incoming-webhook URL, `https` and host `hooks.slack.com`; a short text plus one block (job, status, duration, relative output). No bot tokens and no OAuth in this iteration.
6. **Delivery.** Each notification is a row in the `tasks.db` outbox with a delivery id (sent as `Idempotency-Key`). At-least-once: up to 5 attempts, 10 s doubling to 10 min, and 24 h expiry. 4xx is final except 408 and 429 (429 honours `Retry-After`). The outbox survives restarts and is capped at 1,000 rows. A failing channel never fails or delays the run; its delivery results show in the run detail. `TestChannel` sends a sample event.

### ADR 0033 — Run logs and the TaskService contract
1. **What is logged.** `LogEntry{seq, time, level, message}` from the runner's `RunLog`. Messages are structured by the runner: "statement 3 of 12 (UPDATE): 4,210 rows, 1.2 s", "exported 1,000,000 rows, 84 MiB". **Never** row values, statement text, credentials or DSNs. Errors pass through the engine message redactor (ADR 0003, 0024 §10). A canary test enforces it.
2. **Limits.** A line is cut at 2 KiB. A run keeps its first 500 and last 4,500 lines (maximum 512 KiB); lines between are dropped with one "N lines omitted" entry.
3. **Streaming.** `StreamRunLogs(run_id, from_seq)` replays stored lines from `from_seq`, then follows a live run until it ends or the client cancels; a finished run replays and ends. A slow subscriber gets a bounded buffer that drops its oldest lines with a gap marker; it never blocks the runner. Lines reach `tasks.db` in batches (every 250 ms or 50 lines), so a crash loses at most 250 ms.
4. **`TaskService`** (`tasks.proto`), sketched under "Contract".
5. **`AgentService`** (`agent.proto`): `GetAgentStatus` (mode, pid, start time, versions, whether registered with the service manager and its state, scheduler running, active runs, next fire) and `StopAgent(drain, wait)`. `HelloResponse` gains `instance_id` and `run_mode` (additive) and the capabilities `tasks` and `agent`.
6. **Errors** are in-band `TaskError{kind, message, hint}`: `CONFIRMATION_REQUIRED`, `INVALID`, `CONFLICT` (version), `UNSUPPORTED`, `SECRETS_LOCKED`, `PATH_ESCAPES_ROOT`, `AGENT_UNAVAILABLE`. An unknown id is `NOT_FOUND`; a core without the capability is `FAILED_PRECONDITION`.
7. **Protocol version 15.** Additive only; no field numbers reused.

## The app (PRs 9 to 11)
Code in `app/lib/features/tasks` (domain, data, application, presentation), Riverpod plain Notifiers, no engine ids, everything gated on the `tasks` and `agent` capabilities and on the kinds `GetTaskCapabilities` returns.
- **Task manager tab** (a new `TabKind`, one per window). Left: jobs (name, kind icon, connection chip in the connection's colour so production reads red, next run, last status, enabled switch). Right: run history of the selected job (virtualized, status filter), and a run detail with status, attempts, duration, summary, output path (relative), notification deliveries and the live log (virtualized, follows the tail, pause, copy, at most 5,000 lines in memory).
- **Agent banner** at the top of the tab: "Background agent running · jobs run when Queravue is closed", or "Off · jobs run only while Queravue is open" with Enable. Menu: restart, stop, show the agent log. A status-bar item shows running jobs and a failure badge since the tab was last viewed. The UI shows no OS notifications for runs (core does, ADR 0032 §3).
- **Job editor.** Name, connection, kind sections from the registry. Triggers with presets (nightly, hourly, weekdays), a cron field validated by core, a time zone field and the next five fire times with UTC offsets, so DST is visible before saving. Policy (overlap, timeout, retries, catch-up and its window). Notification rules and channels with Test. Core's `CONFIRMATION_REQUIRED` becomes a confirmation that lists what will run on a production connection.
- **"Schedule this…" entry points:** the export dialog and the import dialog's review step (prefilled from their state), the SQL editor and the Mongo shell (selection or file), the workspace tree's file menu, and "New job…" in the Task manager. If the agent is off, the editor says "this job runs only while Queravue is open" with an Enable agent button.
- **Keyboard-first.** Palette entries: open the Task manager, new job, schedule the current script, run now, cancel run, enable or disable, enable or disable the agent, restart, show the agent log. Proposed keys, to be checked against `builtin_actions.dart` for collisions: arrows move in lists, Enter opens, Space toggles enabled, Cmd+R run now, Cmd+. cancel. Export and import keep `Cmd+Alt+E` and `Cmd+Alt+I`.
- **Memory:** `WatchTasks` is one small stream; logs and runs page from core, never accumulating beyond the windows above.

## Contract (PR 0)
- `proto/queravue/v1/tasks.proto`, `TaskService`:
  - `GetTaskCapabilities` (job kinds, trigger kinds, channel kinds, time zone suggestion, limits).
  - `ListJobs`, `GetJob`, `CreateJob(job, confirmed)`, `UpdateJob(job, expected_version, confirmed)`, `DeleteJob`, `SetJobEnabled(confirmed)`.
  - `ValidateJob` (no execution: connection, capability, roots, classification, DDL for a new table) and `PreviewSchedule(triggers, count)` (next fire instants in the zone, with their UTC offsets, which is what makes DST visible in the editor).
  - `RunJobNow(job_id, confirmed) → run_id`, `CancelRun(run_id)`.
  - `ListRuns(job_id?, statuses, page)`, `GetRun`, `StreamRunLogs` (server stream), `WatchTasks` (server stream: a snapshot of jobs and active runs, then job and run events), `PruneRuns(job_id?)`.
  - `ListChannels`, `SaveChannel(channel, secrets)`, `DeleteChannel`, `TestChannel`.
  - `GetOutputRoots`, `SetOutputRoots`.
- Messages: `Job` with `oneof spec { ScriptSpec script = 10; ExportSpec export = 11; ImportSpec import = 12; }` (13 reserved for compare), `Trigger`, `JobPolicy`, `NotifyRule`, `Run` (status, attempts, trigger kind, scheduled and started and finished times, `RunSummary` of counts, error), `LogEntry`, `Channel`. Export and import option fields reuse the messages of `transfer.proto` where they stand alone and are factored out additively where they do not.
- `proto/queravue/v1/agent.proto`, `AgentService` as in ADR 0033 §5.
- Go: `core/internal/tasks` gets the interfaces and types only (`Runner`, `RunEnv`, `RunLog`, `Registry`, `Notifier`, `Clock`), plus `internal/agent` constants for paths. Stub services return `UNIMPLEMENTED`. Generated Go and Dart code is committed; fakes go to `app/test/support/fakes.dart`.
- Protocol version 15. `Hello` capabilities `tasks` and `agent` are reported only once their services are implemented.

## Dependencies
- **None new in the proposal.** Cron evaluator: ours (about 250 lines plus tables). DST handling is the thing libraries disagree on, and ADR 0030 §5 defines our own rules; a fixed spec is easier to test than a library's behaviour. If you prefer a library, the candidate is `github.com/robfig/cron/v3` (MIT), parsing only; I have not checked its current maintenance, so verify before adopting.
- `golang.org/x/sys` (BSD-3-Clause) moves from indirect to direct, for `LockFileEx`, `SO_PEERCRED` and `LOCAL_PEERCRED`. `godbus/dbus/v5` (BSD-2-Clause) moves to direct for Linux notifications. `time/tzdata` adds about 450 KB to the binary (stdlib).
- Service managers and notifications shell out to `launchctl`, `systemctl`, `schtasks`, `osascript` and PowerShell.

## Budgets
| Budget | Value | How it is checked |
|---|---|---|
| Idle agent: no UI, no running job, 50 enabled jobs | RSS ≤ 35 MiB, 60 s after the last client left (It. 10 measured 23.6 MB idle with a tunnel, It. 12 33 MiB 30 s after launch) | fixed method of `docs/perf/iteration-12-app-idle.md` |
| Idle wake-ups, CPU | ≤ 2 wake-ups a minute, average CPU under 0.1% | sampled over 10 min |
| One run | CSV, NDJSON, SQL export and 1 GiB import ≤ +60 MiB over the agent baseline; Parquet export +25 MiB more (It. 13 gate) | reuse the It. 13 tests through the runner |
| Two concurrent exports (the default limit) | ≤ +100 MiB over baseline | measured in PR 12 |
| UI plus agent, UI attached | no more than the UI-child baseline + 3 MiB; the agent is the core, no process is added | `make perf-idle-release` in agent mode |
| UI attach to a running agent | Hello within 300 ms | measured |
| Schedule precision | a due run starts within 1 s while awake and within 2 s of a wake | fake clock plus one real sleep test |
| Task manager | 10,000 runs and 5,000 log lines scroll at frame rate; app RSS peak ≤ baseline + 20 MiB | widget and perf test |

## PRs and lanes
PR 0 first. Then lanes run in parallel: **P** (platform: agent process, service managers, secrets), **J** (jobs core), **N** (notifications), **A** (app). PR 12 closes.

| PR | Lane | Scope | Done when |
|---|---|---|---|
| S1 | P | Spike, findings only (throwaway code in `dev/spikes/agent/`): keychain, Secret Service and Credential Manager reads from a LaunchAgent, a `systemd --user` unit and a logon task, locked and unlocked; `SSH_AUTH_SOCK`, `TMPDIR` and `DBUS_SESSION_BUS_ADDRESS` in each; monotonic timers across sleep on macOS; osascript from a LaunchAgent; Dart `AF_UNIX` on Windows | `docs/agent-spike.md` with a result per question; ADR 0029 amended if any assumption failed |
| 0 | — | ADRs 0028 to 0033, `tasks.proto`, `agent.proto`, Go interfaces and stubs, protocol version 15 | ADR 0029 signed off; `buf lint` and `buf breaking` clean; generated code committed; Hello reports 15 |
| 1 | P | `core/internal/agent` (paths, lock, descriptor and token files, peer check, lease, log file), `queravued agent run|status|stop`, `AgentService`, scheduler hook in both modes | second `agent run` exits "already running"; stale descriptor after `kill -9` is cleaned; token file 0600 and new per start; detaching the last client closes sessions within the grace; idle RSS within budget |
| 2 | P | Service managers: launchd, systemd user, Task Scheduler installers, `agent install|uninstall|start`, templates with golden tests; secrets deadline and `SECRETS_LOCKED`; `docs/agent.md` | goldens; opt-in `make test-agent-launchd` really bootstraps and removes a test-label agent on macOS; Windows CI creates, queries and deletes the task; the secrets timeout test passes against a fake locked store |
| 3 | J | `tasks/schedule`: cron parser and evaluator, interval, once, zones and DST, catch-up window arithmetic, `PreviewSchedule` as a pure function | table tests on three zones across both transitions; fuzz on the parser; no sleeps |
| 4 | J | `tasks` store (`jobs/*.json`, `tasks.db`), scheduler (slices, wake detection, catch-up, overlap, concurrency, retries, timeouts, cancel, interrupted recovery), runner registry with a fake runner, `TaskService` (all but the real runners and channels), log pipeline and streaming, retention | fake-clock tests for every policy; `-race`; kill-and-restart test; log and retention caps; a store `format_version` test |
| 5 | J | Lift `ExportTable` and `ExportCollection` logic from `api/transfer_service.go` into `transfer` (writer-based; handlers unchanged in behaviour); output roots (`Get/SetOutputRoots`, path safety); the `EXPORT` runner with atomic write, name templates, `keep_last_n` | existing transfer tests green unchanged; export job on SQLite and docker Postgres and Mongo; cancel keeps the summary; memory gate passes through the runner |
| 6 | J | The `SCRIPT` runner (SQL through `sqlsplit`, Mongo through the shell) and the production rules of ADR 0031 (classification, save-time confirmation, pins, run-time re-check, Run now) | rule matrix test; flag set after save stops the run; changed file stops the run; writes refused with `allow_writes=false` |
| 7 | J | The `IMPORT` runner (input roots, fixed mapping, error policy, new-table DDL), no-retry default | import job on SQLite, Postgres, Mongo; missing file policy; the It. 13 import memory gate through the runner |
| 8 | N | Channels (store and keychain refs), dispatcher and outbox, per-job rules and rate limit, desktop notifier per OS, webhook with HMAC, Slack, `TestChannel` | `httptest` receiver tests (HMAC, retries, 429, 4xx, expiry); outbox survives restart; the canary test; each OS notifier unit-tested behind the interface |
| 9 | A | `AgentLauncher` and attach discovery in the core client, agent settings (enable, disable, restart, log path), version-skew flow, `features/tasks` repository and controllers on fakes | supervisor tests with a fake agent; reattach after agent restart; skew flow tests |
| 10 | A | Task manager tab: jobs list, run history, run detail with live logs, agent banner, status bar item, palette entries | widget tests and goldens; a 10,000-run list and a 5,000-line log scroll; capability gating |
| 11 | A | Job editor (kind sections, triggers with schedule preview, policy, notification rules), channels settings, "Schedule this…" entry points, palette entries and shortcuts | widget tests; entry points prefill the editor from the export and import dialogs, the SQL editor, the Mongo shell and the workspace tree |
| 12 | — | Exit e2e (kill the UI), real-agent tests, measurements, docs (`docs/tasks.md`, `docs/agent.md`), ROADMAP status and known gaps, ADR status, plan status | exit criteria recorded and green |

Order: S1 runs first and in parallel with PR 0's drafting; PR 0 needs its result for ADR 0029. After PR 0: PR 1, PR 3 and PR 9 start together. PR 2 follows PR 1. PR 4 follows PR 3. PR 5, 6, 7 follow PR 4 and are the only J PRs that may overlap each other (see shared files). PR 8 starts on a fake run-event source after PR 0 and finishes against PR 4. PR 10 and PR 11 start on fakes after PR 9's repository lands. PR 12 needs PRs 2, 5, 8, 10 and 11 (6 and 7 are covered by core tests).

## Testing
- **Schedule:** a table-driven suite for every parser rule; next-fire tables across spring-forward, fall-back and a 30-minute zone; interval and once; catch-up window arithmetic; parser fuzz (never panics, never loops).
- **Scheduler:** injectable clock and fake runner, no sleeps. Cases: overlap `SKIP` and `QUEUE`, global and per-connection limits, queue wait limit, retry schedule with jitter pinned, no retry for `AUTH`, pause after 3 `AUTH` failures, timeout and `ABANDONED`, panic to `FAILED`, restart with a `RUNNING` row to `INTERRUPTED`, replay of a window creates no duplicate (unique fire key), sleep simulated as a clock jump (`RUN_ONCE`, `SKIP`, outside the window).
- **Crash:** a Go test starts the agent as a real child, kills it with `-9` during a run and restarts it.
- **Stores:** `format_version` refusal, retention by count, age and size, log caps with the omitted-lines marker, definitions edited by hand and a corrupt file reported without stopping the scheduler.
- **Runners:** the existing export and import suites run through the runners on SQLite, Postgres, Mongo; cancel keeps the committed count; output roots reject `..` and an escaping symlink; atomic rename leaves no `.part` file after a failure.
- **Production:** matrix of (kind × production × allow_writes × save/enable/run/run-now × file changed × flag set later).
- **Notifications:** `httptest` receivers; signature verified; 429 with `Retry-After`; 4xx final; outbox survives restart; rate limit and the "held back" count; the HTTPS and Slack host rules.
- **Canary:** a job exports and runs a script against a database that holds a canary value in its rows, and the connection has a canary password and webhook secret. Assert that none appears in run logs, the agent log, webhook bodies, Slack bodies or desktop text.
- **Agent:** single instance, stale cleanup, token rotation and permissions, peer check, lease close, `QUERAVUE_AGENT=off`, skew flow with a fake old agent.
- **Service managers:** golden unit files; an opt-in macOS test with a real LaunchAgent under a test label; Windows CI task create, query, delete.
- **App:** controller tests on fakes (snapshot then events, reconnect), widget tests and goldens, editor validation messages from core, capability gating, keyboard paths.
- **Memory:** idle agent after detach, two concurrent exports, UI attach, Task manager with a large history, all with the fixed sampling method.

## Exit test (PR 12)
`make test-e2e-agent` runs an orchestrator (a Go test in `dev/e2e/agentexit/`) and two Flutter integration tests. It uses a temp config dir. The agent runs with `--secrets memory` (it never restarts in the main flow, so the webhook secret survives); the opt-in launchd variant uses a real keychain item under a test service name.
1. Build the app and core. Start the app (debug build) with the temp config dir and the agent in process mode (`agent install --mode=process` starts `agent run` as a detached child, so CI needs no launchd).
2. `agent_setup_test.dart`: create a SQLite connection to a seeded database (`orders`, 10,000 rows), approve an output root, enable the agent, add a webhook channel pointing at the orchestrator's local receiver, and create the job (`EXPORT`, CSV, `ONCE` at now + 20 s, notify on success). Write `ready` to a file.
3. The orchestrator verifies the agent PID from `agent.json` is alive and its parent is not the app, then sends `SIGKILL` to the app process and waits for it to be gone.
4. Within 60 s: the CSV exists under the root; its row count is 10,000 and its SHA-256 matches an export of the same table made directly; the receiver got one signed `run.succeeded` with no row data; `queravued agent status --json` shows the same PID and one `SUCCEEDED` run.
5. `agent_history_test.dart`: start the app again. Assert it attached to the same agent PID (no second `queravued` process), the Task manager shows the run and its logs, and the webhook delivery is listed.
6. Variants: kill the agent with `-9` during a longer export and see `INTERRUPTED` after restart and a failure notification; a job whose `ONCE` time passed while the agent was stopped runs once on start (`RUN_ONCE`) and is recorded with trigger `catch_up`.
7. Local, opt-in on macOS: `make test-agent-launchd` repeats steps 3 to 5 with a real LaunchAgent under a test label.

## Measurements for `docs/perf/iteration-15.md`
- Idle agent RSS and wake-ups with 50 jobs, 60 s after detach; RSS after a UI session (sessions, a monitor watch, a shell) and after the lease grace.
- Time from UI launch to Hello when attaching; agent start to socket.
- One run per format through the runner: peak RSS over baseline and throughput (also with `ProcessType` set as in the unit and with it off, since a background priority class can slow an export); two concurrent exports.
- Scheduler lateness: due time to run start while awake, and after a sleep (one real sleep on the dev machine).
- Task manager: frame times with 10,000 runs and a 5,000-line live log; app RSS peak.
- Notification delivery time on the local receiver; outbox behaviour during a 10-minute receiver outage.

## Risks
- **The keychain is the weak point of an unattended run.** A locked macOS keychain, a locked Secret Service or a logged-out user makes jobs fail with `SECRETS_LOCKED`. We fail clearly and notify; we do not work around it (D4). S1 measures how each OS behaves before the ADR is accepted.
- **No SSH agent in a service environment, unknown host keys** fail tunnelled jobs. Messages say what to do; "Run now" with the user present trusts the host once.
- **Time zones on Windows:** the local zone has no IANA name without a mapping, so the editor asks for an explicit zone when core cannot detect one.
- **macOS notifications show under a generic sender** until a signed helper exists (It. 19). Documented.
- **A deleted or moved app** leaves a LaunchAgent that points at a missing binary. `agent status` reports `binary_missing`, the next launch of the app repairs the registration, and the manual removal steps are in `docs/agent.md`. The installer in It. 19 removes it.
- **Version skew and a busy agent:** the UI can wait on a long job before it may use its own newer binary. The flow offers Cancel; the run is recorded `CANCELED`.
- **`INTERRUPTED` imports** may have committed batches (no `single_transaction`). The run summary says how many rows the last progress event reported.
- **Catch-up can land on a busy production hour.** The window is per job and shown in the editor; `SKIP` is one click.
- **A job file edited by hand** can be invalid. It is reported on the job, not applied, and never stops other jobs.
- **Power:** two wake-ups a minute is cheap but not free. The slice length is a constant to tune after measuring.
- **A Windows `AF_UNIX` client in Dart** may not work on every supported build (S1). The fallback is in ADR 0029 §3.

## Open questions
All answered on 2026-12-01: "accept all", meaning the recommendation or proposal given for each item stands.
1. D1 to D6 above: accepted as recommended (D2 to D6 are the security model).
2. Should the catch-up default really be `RUN_ONCE` (a nightly export would run at the moment the laptop wakes, possibly mid-morning)? Proposed: yes, with the window shown, since a silently missing nightly export is worse.
3. Retention defaults (100 runs, 90 days, 64 MiB) and the 512 KiB log cap: keep?
4. Should job definitions be shareable through Git (a workspace folder) later? Proposed: not now; they hold local connection ids and roots. An export and import of a definition is a later item.
5. Should `keep_last_n` be built now, given that it deletes files? Proposed: yes, off by default, files recorded by the job only.
6. Is a Windows or Linux agent required for the iteration's exit, or does the exit gate on macOS (e2e) with Linux and Windows covered by goldens and CI task checks? Proposed: macOS gates the exit; Linux and Windows registration are built and unit-tested, with manual verification noted.
7. Timezone list in the app: ship a static IANA list as an asset (generated from Go at build), or accept free text validated by `PreviewSchedule`? Proposed: asset plus validation.

## Batch 1 prompts (after PR 0)

**Base:** `main` after PR 0 merges. The contract (`tasks.proto`, `agent.proto`), the stub `TaskService` and `AgentService`, the interfaces in `core/internal/tasks` and the constants in `core/internal/agent` are on main, and protocol version 15 is reported.

| Job | PR | Area | Depends on | Can run now |
|---|---|---|---|---|
| S1 | S1 | `dev/spikes/agent/` (throwaway), `docs/agent-spike.md` | — | yes (start before PR 0 is final) |
| P1 | 1 | `core/internal/agent` (new), `core/cmd/queravued` (subcommands), `core/internal/api/agent_service.go`, `core/internal/session` (client leases only) | PR 0 | yes |
| J1 | 3 | `core/internal/tasks/schedule` (new) | PR 0 | yes |
| A1 | 9 | `app/lib/core_client/` (new `agent_launcher.dart`), `app/lib/features/tasks/{domain,data,application}` (new) | PR 0 | yes, on fakes |

**Shared files:**
- P1 owns `core/cmd/queravued/main.go` in this batch. Add the subcommand dispatch and an agent mode; keep today's flag-only path byte-for-byte compatible (the existing tests in `main_test.go` must pass unchanged).
- J1 adds only new files under `core/internal/tasks/schedule/`. It must not edit the interface files from PR 0.
- A1 touches no existing file except `core_providers.dart` (one provider added) and the fakes file (additive).
- No job changes anything under `proto/` or the interface files from PR 0. A contract change goes in a separate PR.

### Prompt S1 — spike: unattended core on three OSes
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. This is a findings-only task: throwaway programs go in dev/spikes/agent/ and are not wired into the product. Do NOT change anything under proto/ or core/internal.

Context: Iteration 15 runs core as a background agent with no UI. Read docs/plans/iteration-15.md (ADRs 0028 and 0029, the S1 row, Risks), core/internal/secrets/secrets.go, core/internal/server/server.go and app/lib/core_client/core_launcher.dart.

Task: answer, with evidence and the exact commands used, on the machine at hand (macOS first; Linux and Windows through a VM or CI where available, otherwise mark "not verified"):
1. Can a LaunchAgent (and a systemd --user unit, and a logon Task Scheduler task) read a secret that go-keyring stored, with the keychain/collection unlocked? What exactly happens when it is locked, and does a read ever block waiting for a dialog? Measure the time to failure with a deadline.
2. Which of SSH_AUTH_SOCK, TMPDIR, DBUS_SESSION_BUS_ADDRESS and XDG_RUNTIME_DIR exist inside each service environment?
3. Do Go timers fire late after a macOS sleep (monotonic clock)? Record a sleep of at least 2 minutes with a 30 s wall-clock slice loop and a single long timer side by side.
4. Does osascript display notification work from a LaunchAgent? Which sender name and icon appear? Is a D-Bus notification delivered from a systemd user unit? Does a PowerShell toast work from a logon task?
5. Can a Dart process dial an AF_UNIX socket on Windows (which builds), and can a Go gRPC server listen on one there?
6. With ProcessType Background in the plist, how much slower is a 1M-row CSV export than without it, on AC power and with Low Power Mode?

Done when: docs/agent-spike.md lists each question with result, evidence and the consequence for ADR 0028 or 0029 (including any assumption that failed), and a PR titled "Iteration 15 S1: unattended core spike" is open. Do not merge code from dev/spikes into core.
```

### Prompt P1 — PR 1: agent process foundation
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them: names over comments, ctx first, wrapped errors, table-driven tests, no new dependencies without a reason in the PR (golang.org/x/sys becomes a direct dependency; say so). Do NOT change anything under proto/ or the interface files added by PR 0.

Context: Read docs/plans/iteration-15.md (ADR 0028, ADR 0029 §2 to §4 and §8, PR 1 row, Budgets), docs/adr/0006-query-execution-sessions-spool.md, core/cmd/queravued/main.go and main_test.go, core/internal/server/server.go, core/internal/session (Manager, WithOnClose), core/internal/api/core_service.go (Health) and the agent constants from PR 0.

Task: implement PR 1 on a new branch `iteration-15-pr1-agent-process` from the latest origin/main.
1. core/internal/agent: state and run directories per OS (run/ is 0700), the exclusive lock (flock, LockFileEx), the atomic descriptor file agent.json, the token file (0600, new random token at every start, atomic rename), stale-descriptor cleanup, the size-rotated log file (5 MiB x 3, standard library only).
2. queravued subcommands `agent run`, `agent status [--json]`, `agent stop`. `agent run` has no stdin watching and takes socket and token from the run dir. No subcommand keeps today's behaviour exactly. A core started the old way takes the lock too; if it is taken it exits with a distinct code.
3. server: on Unix, check the peer uid against the process uid on every accepted connection (SO_PEERCRED on Linux, LOCAL_PEERCRED on macOS). Leave the Windows listener for the spike result; keep it out of this PR.
4. Client leases: while any Health stream is open there is a lease. When the last one ends and none returns within 10 s, close every session through the existing close path and call debug.FreeOSMemory. Job runs will not use sessions, so nothing else is affected. Make the grace a Config field so tests need no 10 s waits.
5. AgentService: GetAgentStatus and StopAgent(drain, wait). With no tasks yet, active runs is 0 and next fire is unset. Report the capability `agent` only when registered.
6. Tests: second `agent run` exits "already running"; a `kill -9` leaves a stale descriptor that the next start removes; token file mode and rotation; peer check rejects another uid through a fake credential source; lease close with a short grace; StopAgent drain; the existing main tests pass unchanged. Measure the idle RSS of `agent run` 60 s after a client detaches with the fixed method and record it in docs/perf/iteration-15.md under "Lane P".

Done when: `cd core && go build ./... && go vet ./... && go test ./... && golangci-lint run` is green and a PR titled "Iteration 15 PR 1: agent process foundation" is open against main.
```

### Prompt J1 — PR 3: schedule evaluator
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Pure Go, no new dependencies, no sleeps in tests. Do NOT change anything under proto/ or the interface files added by PR 0.

Context: Read docs/plans/iteration-15.md (ADR 0030 §4, §5, §7, §8, PR 3 row, Testing, Dependencies).

Task: implement PR 3 on a new branch `iteration-15-pr3-schedule` from the latest origin/main, in the new package core/internal/tasks/schedule.
1. Cron parser: five fields with lists, ranges, steps, month and weekday names, `@hourly @daily @weekly @monthly`; day-of-month and day-of-week combine with OR when both are restricted. Errors name the field and position, since the UI shows them.
2. `Next(after time.Time, loc *time.Location) (time.Time, bool)` for cron with the DST rules of ADR 0030 §5: a fixed-time match inside a spring-forward gap fires once at the gap's end; a fall-back overlap fires once, at the first occurrence; a wildcard-hour expression fires at every real matching instant; dedupe by (trigger, wall-clock time).
3. Interval (fixed-rate from an anchor, minimum 60 s) and once.
4. `FiresBetween(trigger, from, to, limit)` for catch-up, and `Preview(trigger, from, count)` returning instants with their zone offsets for the editor.
5. Time zones by IANA name, with `time/tzdata` embedded so Windows works.
6. Tests: table-driven for each rule; next-fire tables on Europe/Kyiv, America/New_York and Australia/Lord_Howe across both transitions and across a year; interval across a DST change; `FiresBetween` bounds and limit; a fuzz target for the parser (never panics, never loops, always terminates `Next` within a bounded search of 5 years).

Done when: `cd core && go build ./... && go vet ./... && go test ./... && golangci-lint run` is green and a PR titled "Iteration 15 PR 3: schedule evaluator" is open against main.
```

### Prompt A1 — PR 9: agent attach and task repository in the app
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them: Riverpod plain Notifiers (ADR 0002), feature-first folders, no business logic in widgets, gate on capabilities (no engine ids in Dart). Do NOT change anything under proto/ or core/.

Context: Read docs/plans/iteration-15.md (ADR 0028 §3, §6, §7; ADR 0033; PR 9 row), app/lib/core_client/core_launcher.dart, core_supervisor.dart, core_connection.dart, core_providers.dart, app/lib/features/transfer and app/lib/features/monitor for the repository, controller and fake pattern. The cores' TaskService and AgentService are stubs until later PRs; build on fakes and the real generated Dart contract.

Task: implement PR 9 on a new branch `iteration-15-pr9-agent-attach` from the latest origin/main.
1. core_client/agent_launcher.dart: an AgentLauncher implementing CoreLauncher with the discovery order of ADR 0028 §3 (descriptor and token file, ask the service manager to start, spawn a child). Its CoreHandle only detaches on kill and shutdown. A QUERAVUE_AGENT=off switch skips discovery.
2. An AgentController and repository over AgentService and the `queravued agent install|uninstall|status --json` CLI: enabled, running, version, binary missing, skew; enable and disable with the sequence from ADR 0028 §7; restart.
3. The skew flow: exact protocol match attaches; a mismatch with no active run restarts the agent; with an active run shows Wait or Cancel and update.
4. features/tasks (domain, data, application only): repository over TaskService, a TasksController that holds the WatchTasks snapshot and events and reconnects with the supervisor, and models for jobs, runs and log entries. No widgets yet.
5. Tests: supervisor and launcher tests with a fake agent (attach, agent restarts and the token file changes, agent never appears so a child is spawned, lock race retried at most 3 times); controller tests for snapshot then events; skew flow tests; fakes in app/test/support/fakes.dart.

Done when: `cd app && flutter analyze && flutter test` are green and a PR titled "Iteration 15 PR 9: agent attach and task repository" is open against main.
```

## Batch 2 prompts (after batch 1)

**Base:** `main` after PR 1, PR 3 and PR 9 merge (their hashes to be filled in then). The agent process, the schedule evaluator and the app's attach layer are on main. PR 4 is the long pole of the iteration; start it first.

| Job | PR | Area | Depends on | Can run now |
|---|---|---|---|---|
| J2 | 4 | `core/internal/tasks` (store, scheduler, registry), `core/internal/api/task_service.go` | PR 3 ✅ | yes |
| P2 | 2 | `core/internal/agent/service/` (new, per OS), `core/internal/secrets` (deadline only), `docs/agent.md` | PR 1 ✅ | yes |
| N1 | 8 | `core/internal/notify` (new), channel messages in `core/internal/api/task_service.go` (channels RPCs only) | PR 0; real events after J2 | yes, on a fake event source |
| A2 | 10 | `app/lib/features/tasks/presentation/` (new), status bar, palette | PR 9 ✅ | yes, on fakes |

**Shared files:**
- J2 owns `core/internal/api/task_service.go` except the four channel RPCs, which N1 adds in a new file `task_channels.go` of the same package (embedded in the service struct by one line J2 adds in advance as a documented extension point). Whoever merges second rebases.
- P2 touches `core/internal/secrets` only to add the deadline wrapper and the `SECRETS_LOCKED` error; it changes no existing signature.
- A2 and the later A3 both touch `app/lib/features/editor/application/editor_tabs.dart` (`TabKind`), `app/lib/features/command_palette/application/builtin_actions.dart` and the status bar. Keep edits additive: one enum value, one action each.
- No job changes `proto/` or the PR 0 interface files.

### Prompt J2 — PR 4: store, scheduler and TaskService
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. No new dependencies. Do NOT change anything under proto/ or the interface files from PR 0.

Context: Read docs/plans/iteration-15.md (ADR 0030 whole, ADR 0033 §1 to §3 and §6, PR 4 row, Testing, Budgets), core/internal/tasks (interfaces from PR 0), core/internal/tasks/schedule (PR 3), core/internal/history (SQLite store idioms), core/internal/api/monitor_service.go (service and streaming patterns) and core/cmd/queravued/main.go (wiring in both modes, from PR 1).

Task: implement PR 4 on a new branch `iteration-15-pr4-scheduler` from the latest origin/main.
1. Stores: jobs/<id>.json (atomic, versioned, one corrupt file is reported on that job only) and tasks.db (runs, log lines, scheduler state, outbox table created now and used by PR 8, `format_version`), with retention by count, age and size.
2. Scheduler: wall-clock slices of at most 30 s, wake detection, catch-up policy and MISSED runs, unique fire key, overlap SKIP and QUEUE, global and per-connection limits, queue wait limit, retries with backoff and jitter and the retried and never-retried kinds, pause after 3 AUTH failures, timeouts, CancelRun, ABANDONED after 30 s, panic recovery, INTERRUPTED recovery at start. Everything uses the injected Clock.
3. Runner registry with a fake runner for tests; RunEnv and RunLog implementations; the log pipeline with caps, batching to tasks.db and the bounded live fan-out.
4. TaskService: jobs CRUD with versions, SetJobEnabled, ValidateJob (delegating to runners), PreviewSchedule, RunJobNow, CancelRun, ListRuns, GetRun, StreamRunLogs, WatchTasks, PruneRuns, GetTaskCapabilities. Channels and output roots stay UNIMPLEMENTED. NOT_FOUND and FAILED_PRECONDITION as in ADR 0033 §6.
5. Wire the scheduler into both run modes; report capability `tasks`; AgentService now reports active runs and the next fire.
6. Tests as listed under Testing (scheduler, crash, stores, logs), with `-race`. Record the idle RSS with 50 jobs in docs/perf/iteration-15.md under "Lane J".

Done when: `cd core && go build ./... && go vet ./... && go test -race ./... && golangci-lint run` is green and a PR titled "Iteration 15 PR 4: store, scheduler and TaskService" is open against main.
```

### Prompt P2 — PR 2: service managers and unattended secrets
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. No new dependencies; shell out to launchctl, systemctl and schtasks. Do NOT change anything under proto/.

Context: Read docs/plans/iteration-15.md (ADR 0028 §4 and §7, ADR 0029 §5 and §6, PR 2 row, Risks), docs/agent-spike.md (S1 findings), core/internal/agent (PR 1) and core/internal/secrets.

Task: implement PR 2 on a new branch `iteration-15-pr2-service-managers` from the latest origin/main.
1. core/internal/agent/service with one implementation per OS behind build tags and one interface (Install, Uninstall, Start, Stop, State). Templates for the plist, the systemd user unit and the Task Scheduler XML, with golden tests. The installer writes the binary path it was started from and records it in agent.json; `agent status` reports binary_missing.
2. CLI: `agent install|uninstall|start|stop` with `--mode=process` (detached child, for tests and CI) and `--label` (so tests never touch the real registration), and `--dry-run` printing what would change.
3. secrets: a deadline wrapper (default 10 s) around Store reads, with the error kind SECRETS_LOCKED for a timeout, a locked store or a missing provider; it is retryable and never prompts. Keep the Store interface as it is.
4. Environment checks surfaced by `agent status --json`: SSH_AUTH_SOCK present or not, secret store reachable or not.
5. docs/agent.md: what registers what on each OS, logged-out behaviour, linger, deleting the app, manual removal, and what the S1 spike found.
6. Tests: goldens; fake locked store; the opt-in `make test-agent-launchd` (build tag, test label, removes everything it makes); a Windows CI step that creates, queries and deletes the task.

Done when: core build, vet, tests and lint are green, the opt-in macOS test passes locally, and a PR titled "Iteration 15 PR 2: service managers and unattended secrets" is open against main.
```

### Prompt N1 — PR 8: notifications
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. No new dependencies (godbus becomes a direct dependency on Linux; say so). Do NOT change anything under proto/.

Context: Read docs/plans/iteration-15.md (ADR 0032, ADR 0029 §5, the canary test under Testing, PR 8 row), docs/adr/0018-network-paths-ssh-tls.md §1 (secrets never come back, has_* flags), core/internal/secrets and the Notifier and event interfaces from PR 0. Run events come from the scheduler in PR 4; build on a fake source and swap in the real one when PR 4 has merged.

Task: implement PR 8 on a new branch `iteration-15-pr8-notifications` from the latest origin/main.
1. core/internal/notify: channel store (JSON file; URL, headers and signing secret in the keychain by ref), the dispatcher that matches job rules to channels, the rate limit for FAILURE and its "held back" count, and the outbox worker over the tasks.db table from PR 4 (5 attempts, 10 s doubling to 10 min, 24 h expiry, 1,000-row cap, Idempotency-Key).
2. Senders: desktop (osascript on macOS, D-Bus on Linux, PowerShell toast on Windows, each behind the Notifier interface), webhook (payload of ADR 0032 §4, optional HMAC with timestamp, https only except loopback, 10 s timeout, no redirects, response body dropped) and Slack (host hooks.slack.com).
3. The channel RPCs (ListChannels, SaveChannel, DeleteChannel, TestChannel) in a new file in core/internal/api.
4. Tests: httptest receivers (signature, retries, 429 with Retry-After, final 4xx, expiry, restart); the rate limit; scheme and host rules; payload golden files with the forbidden-content check; the canary test once PR 4 and a runner exist (until then, over the fake source).

Done when: core build, vet, tests and lint are green and a PR titled "Iteration 15 PR 8: notifications" is open against main.
```

### Prompt A2 — PR 10: Task manager tab
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them: Riverpod plain Notifiers, feature-first folders, no business logic in widgets, keyboard-first, only virtualized lists, golden tests for key widgets, gate on capabilities (the `tasks` and `agent` capabilities from Hello, never an engine id). Do NOT change anything under proto/ or core/.

Context: Read docs/plans/iteration-15.md ("The app", the PR 10 and 11 rows, Budgets), app/lib/features/tasks (PR 9), app/lib/features/monitor (tab kind, tables, banners) and app/lib/features/history. TaskService is real once PR 4 merges; build on fakes.

Task: implement PR 10 on a new branch `iteration-15-pr10-task-manager` from the latest origin/main.
1. A Task manager tab (new TabKind, one per window): jobs list (name, kind icon, connection chip with the production colour, next run, last status, enabled switch); run history for the selected job (virtualized, filter by status); run detail with status, attempts, duration, summary, output path and notification deliveries; the live log (virtualized, follows the tail, pause, copy, at most 5,000 lines held).
2. Actions: Run now (with the production confirmation when core asks), Cancel (after 300 ms of a running run), Enable and Disable, Edit, Duplicate, Delete with a confirmation; prune history.
3. Agent banner: running, version, off with a note "Jobs run only while Queravue is open", Enable, Restart, Stop, reveal the log. Status bar item: running count and a failure badge since last viewed; clicking opens the tab.
4. Command palette entries and shortcuts (additive): open the Task manager, run now, cancel, enable or disable, agent actions. Keyboard: arrows move, Enter opens, Space toggles enabled, Cmd+R runs now, Cmd+. cancels (check for collisions in builtin_actions.dart before assigning).
5. Tests: widget tests and goldens (list, detail, banner, empty and error states); a 10,000-run list and a 5,000-line log scroll test; capability gating; controller tests for reconnect.

Done when: `cd app && flutter analyze && flutter test` are green and a PR titled "Iteration 15 PR 10: Task manager tab" is open against main.
```

## Batch 3 prompts (after batch 2)

**Base:** `main` after PR 2, PR 4, PR 8 and PR 10 merge.

| Job | PR | Area | Depends on | Can run now |
|---|---|---|---|---|
| J3 | 5 | `core/internal/transfer` (lift), `core/internal/api/transfer_service.go` (handlers thinned), `core/internal/tasks/runner_export.go`, output roots | PR 4 ✅ | yes |
| J4 | 6 | `core/internal/tasks/runner_script.go`, `core/internal/tasks/production.go` | PR 4 ✅ | yes |
| J5 | 7 | `core/internal/tasks/runner_import.go` | PR 4 ✅; share J3's roots | after J3's output roots merge |
| A3 | 11 | `app/lib/features/tasks/presentation/` (editor), entry points in `features/transfer`, `features/editor`, `features/shell`, `features/workspace` | PR 10 ✅ | yes |
| C1 | 12 | `dev/e2e/agentexit/`, `app/integration_test/`, docs, ROADMAP | PR 2, 5, 8, 10, 11 | no |

**Shared files:**
- J3 changes `core/internal/api/transfer_service.go` and the `transfer` package; no other job touches them in this batch. Its first commit must be the pure lift with the existing transfer tests green and unchanged.
- J4 and J5 each add their own runner and register it in `core/internal/tasks/registry_default.go` (one line each, appended). J5 needs the output roots from J3.
- A3 edits the export and import dialogs (`features/transfer`) only to add a "Schedule…" button that opens the editor with a prefilled spec; it changes no dialog logic. The SQL editor, shell and workspace tree get one menu entry and one palette action each.

### Prompt J3 — PR 5: export runner and output roots
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. No new dependencies. Do NOT change anything under proto/.

Context: Read docs/plans/iteration-15.md (ADR 0029 §7, ADR 0030 §3 and §14, PR 5 row), docs/adr/0024-import-export.md, docs/import-export.md, docs/adr/0011-workspace-saved-queries.md §4 (path safety), core/internal/api/transfer_service.go (ExportTable, ExportCollection, ExportResult), core/internal/transfer/export.go, core/internal/dataformat and core/internal/tasks.

Task: implement PR 5 on a new branch `iteration-15-pr5-export-runner` from the latest origin/main.
1. Lift the table and collection export logic out of api/transfer_service.go into core/internal/transfer behind a dataformat.Writer and a progress callback, so the gRPC handlers and the runner share one code path. First commit: the lift alone, existing transfer tests unchanged and green.
2. Output roots: GetOutputRoots and SetOutputRoots, stored in core settings, default ~/Queravue/exports, resolved with the workspace path rules (cleaned, no `..`, symlink escape rejected, PATH_ESCAPES_ROOT).
3. The EXPORT runner: table, collection or saved-query source, format options, name template in the job's time zone, clash suffix, atomic write through a temp file in the same directory and rename, `keep_last_n` deleting only files recorded by this job's runs that are still under the root, a summary of rows and bytes with the output path relative to the root, cancel keeping the summary. Open the connection with connections.Service.OpenReleasing, never through session.Manager.
4. Register the runner and report the kind only for connections with the needed capabilities.
5. Tests: export jobs on SQLite, docker Postgres and Mongo; no `.part` file after failure or cancel; roots reject `..` and escaping symlinks; the It. 13 memory gate (CSV, NDJSON, SQL +60 MiB, Parquet +25 MiB more) through the runner, recorded in docs/perf/iteration-15.md under "Lane J".

Done when: core build, vet, tests and lint are green, integration tests pass, and a PR titled "Iteration 15 PR 5: export runner and output roots" is open against main.
```

### Prompt J4 — PR 6: script runner and production rules
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. No new dependencies. Do NOT change anything under proto/.

Context: Read docs/plans/iteration-15.md (ADR 0031 whole, ADR 0030 §3, PR 6 row, the production matrix under Testing), docs/adr/0009-document-model.md §8, docs/adr/0010-mongo-shell-runtime.md, docs/adr/0011-workspace-saved-queries.md, core/internal/sqlsplit, core/internal/shell, core/internal/api/admin_error.go and core/internal/tasks.

Task: implement PR 6 on a new branch `iteration-15-pr6-script-runner` from the latest origin/main.
1. The SCRIPT runner: a workspace file or inline text; SQL runs statement by statement through sqlsplit on one connection, Mongo scripts in the shell runtime with the run's context; logs are counts and timings, never statement text or rows.
2. core/internal/tasks/production.go: statement classification (read-only, write, DDL; unknown counts as write; Mongo scripts always write-capable), the save-time and enable-time confirmation with the listed classes, the pin (SHA-256, time, classes), the run-time re-check of the connection flag, the file hash and each statement, and the Run now confirmation.
3. Validate (at save) returns the classification so the editor can show it.
4. Tests: the matrix (kind × production × allow_writes × save, enable, run, run now × file changed × flag set later); WRITE_NOT_ALLOWED stops before the write; SCRIPT_CHANGED; CONFIRMATION_REQUIRED at run for a flag set later; scripts on SQLite, docker Postgres and Mongo; cancel and timeout.

Done when: core build, vet, tests and lint are green and a PR titled "Iteration 15 PR 6: script runner and production rules" is open against main.
```

### Prompt J5 — PR 7: import runner
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. No new dependencies. Do NOT change anything under proto/.

Context: Read docs/plans/iteration-15.md (ADR 0030 §3 and §10, ADR 0031 §1 and §2, PR 7 row), docs/adr/0024-import-export.md and docs/import-export.md, core/internal/transfer (importer, mapper), core/internal/tasks and the output roots from PR 5.

Task: implement PR 7 on a new branch `iteration-15-pr7-import-runner` from the latest origin/main.
1. The IMPORT runner: reads the file from an input root through the path rules, runs the fixed mapping and error policy through the transfer importer in process, supports an existing table, a collection, or a new table whose DDL was reviewed at save, and reports committed rows even when cancelled or interrupted. Missing file: FAIL or SKIP.
2. No retry by default; the editor text and the Validate result say why. Production: always confirmed at save and pinned (spec hash).
3. Tests: import jobs on SQLite, docker Postgres and Mongo; error policies; missing file; cancel keeps the committed count; the It. 13 1 GiB import memory gate through the runner; recorded in docs/perf/iteration-15.md under "Lane J".

Done when: core build, vet, tests and lint are green and a PR titled "Iteration 15 PR 7: import runner" is open against main.
```

### Prompt A3 — PR 11: job editor and "Schedule this…"
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them: Riverpod plain Notifiers, feature-first folders, no business logic in widgets, keyboard-first, golden tests, gate on capabilities (job kinds from GetTaskCapabilities, never an engine id). Do NOT change anything under proto/ or core/.

Context: Read docs/plans/iteration-15.md (ADR 0030, 0031, 0032, PR 11 row, open question 7), app/lib/features/tasks (PR 9 and 10), app/lib/features/transfer (the export and import dialogs and their state), app/lib/features/editor, features/shell and features/workspace for where "Schedule this…" belongs.

Task: implement PR 11 on a new branch `iteration-15-pr11-job-editor` from the latest origin/main.
1. The job editor (dialog or tab): name; connection (production chip); kind sections from the registered kinds. Script: workspace file picker or inline text; allow-writes switch that shows the core's classification. Export: source, format options, output root and name template with a live preview, keep-last-N with its warning. Import: input file, target and mapping reused from the import dialog, error policy, no-retry notice, new-table DDL preview.
2. Triggers: cron with presets (nightly, hourly, weekdays) and a raw field validated by core, interval, once; a time zone field with the asset list and a validation from PreviewSchedule; the next five fire times with UTC offsets so DST is visible.
3. Policy: overlap, concurrency note, timeout, retries, catch-up and its window. Notification rules (channel, events) and a channels settings page with Test.
4. Save flow: ValidateJob messages inline; CONFIRMATION_REQUIRED shows a confirmation that lists what will run and retries with confirmed=true; the banner "this job runs only while Queravue is open" with an Enable agent button when the agent is off.
5. Entry points: a "Schedule…" button on the export dialog and on the import dialog's review step (prefilled from their state), the SQL editor and the Mongo shell (selection or file, also from the palette), the workspace tree's file menu, and "New job…" in the Task manager. Palette entries and shortcuts, added to the actions registry additively.
6. Tests: controller tests on fakes; widget tests and goldens for each kind and the DST preview; each entry point prefills the editor; capability gating.

Done when: `cd app && flutter analyze && flutter test` are green and a PR titled "Iteration 15 PR 11: job editor and Schedule this" is open against main.
```

### Prompt C1 — PR 12: exit test and close-out (start after PRs 2, 5, 8, 10 and 11 merge)
```text
Repository: Queravue. Read AGENTS.md and CLAUDE.md first and follow them. Do NOT change anything under proto/.

Context: Read docs/plans/iteration-15.md (exit criteria, Exit test, Measurements, Budgets, PR 12 row), the ADRs 0028 to 0033, docs/agent.md, docs/perf/iteration-15.md (Lanes P and J are recorded), docs/testing.md, the e2e Makefile targets and the iteration 14 close-out PR for the shape of a close-out.

Task: implement PR 12 on a new branch `iteration-15-pr12-closeout` from the latest origin/main.
1. `make test-e2e-agent`: the orchestrator in dev/e2e/agentexit/ and the two integration tests, exactly as in "Exit test", including the two variants, plus the opt-in `make test-agent-launchd`.
2. Measurements in docs/perf/iteration-15.md as listed, with the fixed sampling method; gates from "Budgets".
3. Docs: docs/tasks.md (jobs, schedules, DST rules, catch-up, retries, production rules, notifications, logs), docs/agent.md final; ADRs 0028 to 0033 set to Accepted with a "Deviations from the proposal" section; the ROADMAP It. 15 entry marked done with a status paragraph and "Known gaps (carry forward)"; the plan status set to done.

Done when: core and app builds, lint and tests are green, `make test-e2e-agent` passes, the measurements are recorded, and a PR titled "Iteration 15 PR 12: exit test and close-out" is open against main.
```
