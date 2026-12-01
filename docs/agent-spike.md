# Iteration 15 S1: unattended core spike

Findings for ADR 0028 (agent lifecycle) and ADR 0029 (agent security). Throwaway programs are in `dev/spikes/agent/` and are not part of the product.

Machine: macOS 27.2.1 (arm64, Apple Silicon laptop), Go 1.27.4, Dart 3.13.7. Linux and Windows ran on GitHub-hosted runners (run [46699863090](https://github.com/doubledare704/queravue/actions/runs/46699863090) on PR #109): `ubuntu-latest` and `windows-latest` (Windows Server 2025, build 10.0.26100, Dart 3.14.2). The workflow that ran them was removed from the PR after the run; its scripts are `dev/spikes/agent/ci/`.

Caveat for every Linux and Windows row: a CI runner is a logged-in, interactive session on a fresh image, not a desktop with a human. Rows say what that does and does not prove.

## Summary

| # | Question | Result | ADR impact |
|---|---|---|---|
| 1 | Keychain read from a service | Unlocked: works on all three. Locked: **macOS blocks on a dialog until killed**; Linux fails in 23 ms (no prompter); Windows has no locked state | 0029 §5 holds, with one required change: the deadline must kill the child (below) |
| 2 | Service environment | See table. macOS has `SSH_AUTH_SOCK` and `TMPDIR` only; Linux unit has all but `TMPDIR`; Windows task has none of the four | 0029 §6: `SSH_AUTH_SOCK` assumption is wrong for Linux on this image; Windows needs a named-pipe path |
| 3 | Timers after sleep | Confirmed: a long timer fired exactly the sleep length late (3 m 04 s after a 184 s sleep); the 30 s wall-clock slice loop was 5 s late | 0030 §7 confirmed; add the monotonic-clock pitfall |
| 4 | Notifications from a service | macOS: delivered, sender **Script Editor**. Linux: bus reachable, no daemon in CI. Windows: API call succeeds, display not observed | 0029/0033 wording; macOS sender is not "generic" but wrong |
| 5 | `AF_UNIX` on Windows | Go gRPC server and Dart client both work on build 26100 | 0029 §3 holds, fallback not needed |
| 6 | `ProcessType Background` | 2x to 16x slower on a local CSV write, depends on power state and load | Do not set `Background` |

## 1. Keychain, Secret Service, Credential Manager from a service

### macOS (LaunchAgent, `gui/501`)

Unlocked login keychain. `go-keyring` set from a shell, read from a LaunchAgent (`ProgramArguments` = `kr get 10s`, `RunAtLoad`), no dialog:

```
$ kr set   -> op=set elapsed=43ms
$ kr get   -> op=get elapsed=21ms val="spike-secret-value"
LaunchAgent com.queravue.spike.kr-get -> op=get elapsed=32ms val="spike-secret-value"
```

The item was created by `/usr/bin/security -i` (go-keyring's `Set`), so `/usr/bin/security` is on the item's ACL and reads it without a prompt. Service name `com.queravue.spike.keyring`, deleted afterwards.

Locked keychain. I did not lock the real login keychain. I created a separate keychain, put an item in it, locked it, and ran the same argv go-keyring uses (`security find-generic-password -s <svc> -wa <account>`) plus the keychain path, from a LaunchAgent, with a 10 s `CommandContext` deadline:

```
security create-keychain -p spikepw spike-test.keychain-db
security add-generic-password -s com.queravue.spike.keyring -a spike-item -w locked-secret spike-test.keychain-db
security lock-keychain spike-test.keychain-db
launchctl bootstrap gui/501 com.queravue.spike.kr-locked.plist    # kr getfile 10s <keychain>
```

Result: `op=getfile elapsed=10.001s DEADLINE EXCEEDED (read blocked)`. During the 10 s, `pgrep` showed one `security find-generic-password` process and one `SecurityAgent` process (the system's unlock dialog) the whole time. So **a read from a LaunchAgent does block waiting for a dialog**; there is no built-in timeout. After the deadline killed `security`, **`SecurityAgent` stayed alive and the dialog stayed on screen** until I ran `pkill SecurityAgent`. A first locked attempt, made while an earlier dialog from my own `security show-keychain-info` was still open, returned `exit status 128` after 1.9 s; I did not isolate why, so treat the clean case as "blocks".

Consequence for ADR 0029 §5:
- The statement "the deadline turns that into `SECRETS_LOCKED`" is true only if the deadline **kills `/usr/bin/security`**. `go-keyring` calls `exec.Command` without a context, so wrapping `keyring.Get` in a goroutine with a timer abandons a blocked child (and its dialog) forever. `internal/secrets` on macOS must run `/usr/bin/security` itself with `exec.CommandContext`, or the project must carry a patched copy of that one function.
- The user will see a keychain dialog on screen for a run they did not start. Retry policy must not re-trigger it every few seconds: `SECRETS_LOCKED` retries need a long backoff, and the failure should notify.
- Not verified: whether the login keychain locks on sleep or screen lock. It does not by default, but a managed Mac can set it.

### Linux (`systemd --user` transient unit, Ubuntu runner)

Setup: `loginctl enable-linger`, `systemctl start user@1001.service`, `gnome-keyring-daemon --unlock --components=secrets -d` fed a password on stdin, then `systemd-run --user --wait --pipe kr get 10s`.

```
unlocked: op=get elapsed=4ms val="spike-secret-value"
locked (Secret.Service.Lock, Locked property = true):
          op=get elapsed=23ms err=failed to unlock correct collection '/org/freedesktop/secrets/collection/login'
daemon not running:
          op=get elapsed=21ms err=failed to unlock correct collection '/org/freedesktop/secrets/collection/login'
```

Locked and absent both fail fast with the same error because no prompter (`gcr-prompter`) exists on a headless runner. On a desktop with a prompter the call would probably block on a dialog as on macOS. That is not verified, so keep the deadline. Map this `go-keyring` error to `SECRETS_LOCKED`. `go-keyring` on Linux also takes no context; a timed-out read leaks a goroutine, which is acceptable.

### Windows (Task Scheduler, ONLOGON, `/IT`)

`schtasks /Create /TN com.queravue.spike.kr /SC ONLOGON /TR "cmd /c kr.exe get 10s > out.txt" /RL LIMITED /IT /F`, then `schtasks /Run`:

```
Logon Mode: Interactive only   Run As User: runneradmin   Last Result: 0
op=get elapsed=2ms val="spike-secret-value"
```

Credential Manager reads work from the task (the secret was written by an earlier process of the same user). Credential Manager has no locked state, so there is no hang to measure. Not verified: the logon trigger firing at a real logon (the runner is already logged on, so I used `/Run`), and a logged-out user (out of scope per ADR 0028 §4).

## 2. Environment inside each service

| Variable | macOS LaunchAgent | Linux `systemd --user` | Windows ONLOGON task |
|---|---|---|---|
| `SSH_AUTH_SOCK` | set, `/var/run/com.apple.launchd.*/Listeners` (same as the GUI session) | set, `/run/user/1001/openssh_agent` (Ubuntu 24.04 runner image) | not set |
| `TMPDIR` | set, `/var/folders/.../T/` | not set | not set (`TEMP`/`TMP` are the Windows names) |
| `DBUS_SESSION_BUS_ADDRESS` | not set | set, `unix:path=/run/user/1001/bus` | not set |
| `XDG_RUNTIME_DIR` | not set | set, `/run/user/1001` | not set |

macOS full environment names: `HOME LOGNAME OSLogRateLimit PATH SHELL SSH_AUTH_SOCK TMPDIR USER XPC_FLAGS XPC_SERVICE_NAME`. `PATH` is `/usr/bin:/bin:/usr/sbin:/sbin`. On Windows `HOME` and `USER` are also unset (`USERPROFILE` is set).

Consequences:
- 0029 §6 says `systemd --user` does not provide `SSH_AUTH_SOCK` by default. On the Ubuntu 24.04 image it does (socket-activated `ssh-agent`), but it holds no keys unless the user loaded some, and other distributions differ. Keep `SSH_AGENT_UNAVAILABLE`, and treat "socket exists but has no identities" as the same error with a different hint.
- Windows OpenSSH's agent is a named pipe (`\\.\pipe\openssh-ssh-agent`), not an env var. The tunnel code needs a Windows branch that tries the pipe. Not verified here.
- macOS `PATH` has no `/usr/local/bin` or Homebrew. The agent must use absolute paths for everything it spawns and must not depend on `PATH` (`security`, `ssh`, `launchctl` are all in `/usr/bin` or `/bin`).
- Linux: `TMPDIR` unset means Go falls back to `/tmp`. The plan puts `run/` under `$XDG_RUNTIME_DIR/queravue`, which is set, so ADR 0029 §2 works.
- macOS: no `DBUS_SESSION_BUS_ADDRESS` or `XDG_RUNTIME_DIR` is expected and harmless.

## 3. Timers across sleep (macOS)

Program `timers 5m`: one `time.NewTimer(5m)` and a loop of `time.Sleep(30s)` that compares the wall clock (monotonic reading stripped with `Round(0)`) to the target. Started 19:02:53, so the target was 19:07:53. The machine slept with `pmset sleepnow`; `pmset -g log` shows `Sleep 19:03:18` and `Wake 19:06:22`, 184 s.

```
slice tick wall=19:06:27 gap_wall=3m34s gap_mono=30s     <- first tick after wake
target wall=19:07:53
first=wall-clock slice loop at wall=19:07:57 late=5s
long timer fired wall=19:10:57 late=3m4s
```

- Go's timers and `time.Since` on macOS do not count time asleep: the monotonic gap between ticks was 30 s while the wall gap was 3 m 34 s. The long timer fired late by 3 m 04 s, which is the sleep.
- The 30 s slice loop was 5 s late (the remaining slice after wake).
- ADR 0030 §7 is confirmed. One addition: the comparison must use wall readings. `now.Sub(last)` between two `time.Now()` values uses the monotonic clock and **hides the gap**, which is why the program printed `gap_mono=30s`. The scheduler must call `Round(0)` (or compare `UnixNano`) when it detects a wake or clock jump, or it will never see the gap it is looking for. Add a test with an injected clock that advances wall time only.
- Linux and Windows were not tested; Go uses a clock that does count suspend on Linux (`CLOCK_MONOTONIC` does not, so the same rule applies) and Windows behaviour is not verified.

## 4. Notifications from a service

macOS: `osascript -e 'display notification "spike body from LaunchAgent" with title "Queravue spike" subtitle "S1" sound name "Glass"'` as a LaunchAgent exited 0 with no output. The unified log (`log show --predicate 'process == "usernoted"'`) records:

```
Delivering <NotificationRecord app:"com.apple.ScriptEditor2" ... alertStyle:"banner" ...>
  to [ .alert .lockScreen .notificationCenter ]: askBeforePresenting: false, shouldPresent: true
```

So the banner is delivered and the sender is **Script Editor** (its name and its icon). I could not take a screenshot (screen-recording permission needed an app restart), so the name and icon come from the bundle id in the log. Not verified: a machine where the user has never allowed Script Editor notifications (the first notification may show a permission prompt or be silent). ROADMAP/plan risk text says "generic sender"; the real behaviour is "Script Editor", which is misleading in a Queravue notification. Prefer a webhook or in-app channel as the primary and call `osascript` best effort until the signed helper in It. 19.

Linux: from the user unit, `notify-send` reached the session bus (`dbus-monitor` saw `org.freedesktop.Notifications.GetServerInformation` calls from the unit) and failed with `ServiceUnknown: The name org.freedesktop.Notifications was not provided by any .service files`, because no notification daemon runs on a headless runner. Result: a unit can reach the bus; delivery to a real daemon is not verified.

Windows: a logon task ran a PowerShell script calling `ToastNotifier.Show()`; `Show()` returned and `Setting` was `Enabled`. My script had a bug in building the toast text (collection-modified error), so the toast was empty, and a CI runner has no visible desktop. Result: the WinRT toast API is callable from the task; display is not verified.

## 5. `AF_UNIX` on Windows

`dev/spikes/agent/afunix/`: a Go gRPC server (`net.Listen("unix", path)` plus the standard health service) and a Dart client (`Socket.connect(InternetAddress(path, type: InternetAddressType.unix), 0)`, then `grpc` `ClientChannel` calling `/grpc.health.v1.Health/Check`).

```
Windows Server 2025 Datacenter 10.0.26100 (CI):
  Go: listening on C:\Users\RUNNER~1\AppData\Local\Temp\afspike.sock   (file attributes: Archive, ReparsePoint)
  Dart: raw AF_UNIX connect OK: InternetAddressType: Unix
        grpc Health/Check response bytes=[8, 1] (expect [8, 1] = SERVING)
macOS 27.2.1, Dart 3.13.7 (app's SDK): same output.
```

Both directions work, so ADR 0029 §3 holds and the loopback fallback is not needed. Limits to write into the ADR: the Windows build must support `AF_UNIX` (Windows 10 1803 / build 17063 or later; I tested 26100 only); the path must fit the 108-byte `sun_path` (documented limit, not measured here), which is fine for `%LocalAppData%\Queravue\run\agent.sock` unless the user name is very long. Not verified: Dart 3.13.7 on Windows (CI used 3.14.2), and Flutter's own gRPC stack in the app (the spike used the `grpc` package directly, as the app does). Spike-script artifact: the Dart client printed its result and then did not exit within 60 s on Windows and macOS; the cause was not investigated, and it is not a transport failure.

## 6. `ProcessType Background`

`csvexport` writes 1,000,000 rows (about 55 MB) as CSV with a 64 KiB buffer and `fsync`, run as a LaunchAgent with and without `<key>ProcessType</key><string>Background</string>`. "Loaded" = 14 `yes >/dev/null` processes (one per core) running. Times are the program's own elapsed time; ranges are min to max of 3 to 5 runs.

| Power state | Load | Standard | Background | Slowdown |
|---|---|---|---|---|
| Battery | idle | 118 to 120 ms | 213 to 244 ms | 1.8x to 2.0x |
| Battery | loaded | 375 to 453 ms | 1.2 to 2.2 s | 3x to 5x |
| AC | idle | 121 to 126 ms | 1.77 to 1.98 s | 14x to 16x |
| AC | loaded | 441 to 554 ms | 4.0 to 6.4 s | 9x to 13x |
| AC + Low Power Mode | idle | 137 to 141 ms | 465 to 499 ms | 3.4x to 3.6x |
| AC + Low Power Mode | loaded | 523 to 613 ms | 2.1 to 2.3 s | 3.5x to 4.4x |

(Battery + Low Power Mode was not measured.) The slowdown is large and varies with power state and with machine activity at the time; AC idle was slower than battery idle for `Background`, which I did not explain (the I/O throttle is the likely part, since the work is mostly file writes). Standard stays flat across all states. The workload is local CPU and disk, not a database export, so a real export (network and server bound) will lose a smaller share, but the throttle applies to the whole process.

Consequence for ADR 0028 §4: do **not** set `ProcessType Background` in the plist. A job's duration matters (timeouts, overlap, catch-up windows) and the throttling is unpredictable. Leave `ProcessType` at the default. Not measured: `Adaptive`, and Linux `Nice=`/Windows priority equivalents.

## Assumptions that failed or need an edit

1. 0029 §5 (macOS): the deadline alone does not clean up; the blocked `security` process and the `SecurityAgent` dialog survive unless the child is killed, and the dialog stays after the kill.
2. 0029 §6: `systemd --user` does provide `SSH_AUTH_SOCK` on the tested image; Windows has no env var at all.
3. Plan risk "macOS notifications show under a generic sender": the sender is Script Editor.
4. 0030 §7: right, but the wall-clock comparison must strip the monotonic reading.
5. 0028 §4: no `ProcessType Background`.

## Not verified

- A real logon (macOS login window, GNOME/KDE session, Windows logon) as opposed to a CI session; logged-out and lingering runs.
- A Linux desktop with a prompter (the locked Secret Service may block there).
- Windows toast display, Linux notification delivery, the macOS banner pixels.
- Real login keychain locked (a separate keychain was used on purpose); keychain lock on sleep.
- Timers across sleep on Linux and Windows; Windows builds older than 26100.
- Battery + Low Power Mode for Q6.

## Cleanup performed

macOS: every `com.queravue.spike.*` LaunchAgent was booted out (`launchctl list | grep spike` is empty; nothing was written to `~/Library/LaunchAgents`), the test keychain file and the `com.queravue.spike.keyring` login-keychain item are deleted (`security find-generic-password -s com.queravue.spike.keyring` finds nothing), and the scratch directory was removed. No real Queravue keychain item was read or written. Windows and Linux runner state is discarded with the runner; the Windows tasks were deleted by the script.
