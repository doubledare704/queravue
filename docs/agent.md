# Background agent: registration and unattended use

How `queravued agent install` registers the agent, what it needs to run without the UI, and how to remove it. Decisions: ADR 0028 §4 and §7, ADR 0029 §5 and §6. Measurements: `docs/agent-spike.md`.

## Commands

```
queravued agent install   [--mode service|process] [--label L] [--dry-run] [--json]
queravued agent uninstall [--drain=true] [--wait 60s] [same flags]
queravued agent start     [same flags]
queravued agent stop      [--drain=true] [--wait 60s]
queravued agent status    [--json]
```

`--label` names the registration so tests never touch the real one. `--mode=process` registers nothing: `start` spawns a detached child (tests, CI). `--dry-run` prints every file and command and changes nothing. `stop` asks the running agent to exit over gRPC, so the service managers below (restart on failure only) do not bring it back.

`install` records what it registered in `agent-service.json` in the state dir (label, mode, binary path, arguments). `agent.json` cannot hold this: it disappears whenever the agent exits. `agent status --json` reports `binary_missing` when the recorded binary no longer exists, for example after the app was deleted.

`agent status --json` keys: `state` (`not_registered`, `registered`, `binary_missing`), `registered`, `running`, `binary_missing`, `version`, `protocol_version`, `pid`, `binary_path`, `label`, `descriptor` (as in `agent.json`) and `environment`: `ssh_auth_sock`, `ssh_agent_reachable`, `secret_store_reachable`, `secret_store_detail` (`SECRETS_LOCKED` or `unavailable`). The secret store probe uses a 3 s deadline and reads one key that does not exist. On a Mac with a locked login keychain the probe can make macOS show its unlock dialog.

## What registers what

| OS | Registration | Start | Runs |
|---|---|---|---|
| macOS | `~/Library/LaunchAgents/<label>.plist` (default `com.queravue.agent`), `launchctl bootstrap gui/<uid>` | `launchctl kickstart gui/<uid>/<label>` | While the user is logged in. `RunAtLoad`, `KeepAlive` on unsuccessful exit, `ThrottleInterval` 30 s. `ProcessType` is not set: `Background` made a local export 2x to 16x slower (spike S1). |
| Linux | `~/.config/systemd/user/<label>.service` (default `queravue-agent`), `systemctl --user enable --now` | `systemctl --user start` | While the user has a systemd user session. `Restart=on-failure`. |
| Windows | Task Scheduler task `<label>` (default `QueravueAgent`) created from XML with `schtasks /Create /XML` | `schtasks /Run` | From logon, for the current user, least privilege, interactive token, restart on failure every minute, no time limit, hidden. Not a Windows service: a service has no Credential Manager and no user profile. |

The unit or plist holds the absolute path of the `queravued` that ran `install`, and its `--state-dir`, `--config-dir` and `--secrets` when they were set. Nothing depends on `PATH` or on HOME inside the service.

## Logged out, linger, sleep

- "UI closed" is the exit criterion, not "logged out". A macOS LaunchAgent and a Windows logon task run only while the user is logged in.
- Linux: with no session the user manager stops, and so does the agent. `loginctl enable-linger <user>` keeps it running. Queravue documents this and never runs it for you. With linger and no login the Secret Service is locked or absent, so jobs that need a stored secret fail with `SECRETS_LOCKED`.
- After sleep the scheduler compares wall-clock time (ADR 0030 §7).

## Secrets with no UI

Every secret read of the agent goes through `secrets.WithDeadline` (10 s). A timeout, a locked store and a missing provider all give `secrets.ErrLocked`, mapped to the run error `SECRETS_LOCKED`: retryable, never a prompt. The `Store` interface is unchanged.

- macOS: the read runs `/usr/bin/security` itself with a context, so the deadline kills the child. A locked keychain blocks `security` on a system dialog; killing the child does not close the dialog, and it stays on screen until the user answers or dismisses it. Retries of `SECRETS_LOCKED` need a long backoff for that reason.
- Linux: Secret Service over the session bus. A locked collection or no daemon fails in milliseconds on a headless machine. On a desktop with a prompter the read may block, so the deadline stays. The read is in a goroutine that cannot be cancelled and is abandoned on timeout.
- Windows: Credential Manager has no locked state.

## SSH

The agent needs `SSH_AUTH_SOCK` to use agent authentication. Spike S1 found it in a LaunchAgent and in a `systemd --user` unit on Ubuntu 24.04, not in a Windows logon task, which has none of `SSH_AUTH_SOCK`, `TMPDIR`, `DBUS_SESSION_BUS_ADDRESS` or `XDG_RUNTIME_DIR`. On Windows the OpenSSH agent is the named pipe `\\.\pipe\openssh-ssh-agent`; `agent status` reports whether it exists. A missing agent is `SSH_AGENT_UNAVAILABLE` for the run. Every agent path derives from the state dir, never from environment variables.

## What the spike found

Verified: reads from an unlocked keychain work in all three service managers; the macOS locked-keychain block and the surviving dialog; the service environment table; `AF_UNIX` on Windows build 26100; `ProcessType Background` slowdown. Not verified: a real logon (as opposed to a CI session), logged-out and lingering runs, a Linux desktop with a Secret Service prompter, a Windows task firing at a real logon, older Windows builds. Full table: `docs/agent-spike.md`.

Known gap: a console program run by Task Scheduler with `Hidden` set may still show a console window; hiding it needs a GUI-subsystem launcher, which is not part of this PR.

## Deleting the app and manual removal

Deleting `Queravue.app` leaves the registration behind and points at a binary that no longer exists. `agent status` then says `binary_missing`; run `queravued agent uninstall` from any copy, or remove by hand:

- macOS: `launchctl bootout gui/$(id -u)/com.queravue.agent; rm ~/Library/LaunchAgents/com.queravue.agent.plist`
- Linux: `systemctl --user disable --now queravue-agent; rm ~/.config/systemd/user/queravue-agent.service; systemctl --user daemon-reload`
- Windows: `schtasks /End /TN QueravueAgent` then `schtasks /Delete /TN QueravueAgent /F`

Then delete `agent-service.json` in the state dir. Job definitions and history stay.

## Tests

- Goldens for the three definitions: `core/internal/agent/service/testdata`, rewrite with `go test ./internal/agent/service -update`.
- `make test-agent-launchd` (macOS, build tag `agentlaunchd`): registers a throwaway label `com.queravue.agenttest.<pid>` that runs `/bin/sleep`, checks it runs, uninstalls it, and removes everything even when it fails. It never touches `com.queravue.agent`.
- `make test-e2e-agent` (macOS): the Iteration 15 exit test. It registers the agent with `--mode=process` in a temp config dir, so the real label is never used; see [tasks](tasks.md).
- CI job `agent-windows` creates, queries and deletes a task named `QueravueAgentCI`.
