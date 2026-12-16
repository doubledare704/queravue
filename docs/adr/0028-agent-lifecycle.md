# ADR 0028 — Background agent lifecycle

**Status:** Accepted · 2026-12-03

## Context
Iteration 15 runs scheduled jobs while the UI is closed. Today `queravued` is a child of the UI and dies with it (`--exit-on-stdin-eof`). The scheduler needs a core that outlives the UI, without a second core that would share the connection store, keychain, history and task store. Related: ADR 0001 (stack), 0006 (sessions), 0029 (agent security), 0030 (jobs), 0033 (contract).

## Decision

1. **One core binary, two run modes.** `queravued` today is a child of the UI (`--exit-on-stdin-eof`). A new subcommand `queravued agent run` runs the same core as a long-lived process owned by the OS service manager, with no stdin watching, its paths derived from the state dir, and a token it generates itself. No subcommand keeps today's behaviour. The scheduler runs in whichever mode is active.
2. **One instance per user and config dir.** The scheduler owner holds an exclusive lock on `run/agent.lock` (`flock`; `LockFileEx` on Windows through `golang.org/x/sys`, already in the module graph) for its whole life. It writes `run/agent.json` (pid, start time, socket path, version, protocol version, binary path, mode) atomically once it listens. A stale descriptor (pid dead or lock free) is removed by whoever finds it.
3. **How the UI finds a core** (`AgentLauncher`, a `CoreLauncher`; its handle's `kill()` and `shutdown()` only detach):
   1. Read `agent.json`; if the socket answers `Hello`, attach with the token file.
   2. Agent installed but not answering: ask the service manager to start it (`launchctl kickstart`, `systemctl --user start`, `schtasks /Run`) and wait up to 5 s.
   3. Otherwise spawn a UI-child core as today. If that core finds the lock taken (the agent won a race), it exits with a distinct code and the UI repeats from step 1, at most 3 times.
   The supervisor's heartbeat and backoff loop is unchanged: if the agent dies and the service manager restarts it, the supervisor re-reads the token file and reattaches.
4. **Registration** (opt-in toggle in settings or `queravued agent install`; never automatic):
   - macOS: `~/Library/LaunchAgents/com.queravue.agent.plist`, `RunAtLoad`, `KeepAlive` on crash with a throttle, `bootstrap gui/<uid>`. The program path is the `queravued` embedded in the app bundle. A LaunchAgent runs only while the user is logged in. Do not set `ProcessType Background`: spike S1 measured a local CSV write 2x to 16x slower with it, depending on power state and load, which breaks timeouts and catch-up windows. Leave the default.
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

## Deviations from the proposal
- Registration gained `--mode=process` (a detached child, no OS registration), `--label` and `--dry-run`, so the exit test and CI never touch the real `com.queravue.agent` label. The mode is persisted in `agent-service.json` and used by later `start`/`status`/`uninstall`.
- The idle budget of 35 MiB is missed by a little: 36.5 MiB on a release build (Apple Silicon, `docs/perf/iteration-15.md`). Recorded as a known gap, not hidden by raising the budget here.
- Re-baselined 2026-12-16 (iteration 18): the idle agent budget is now 43.5 MiB on a release build (35.5 MiB before iteration 18, +8.0 MiB from `anthropic-sdk-go` and the MCP Go SDK; see ADR 0041 and `docs/perf/iteration-18.md`). It replaces the 35 MiB above.
- Only the macOS registration was run for real (`make test-agent-launchd`); the systemd unit and the Windows logon task are golden-file and CI-task tested.
- Spike S1 amendments (no `ProcessType Background`, wall-clock slices) are in the Decision text above.
