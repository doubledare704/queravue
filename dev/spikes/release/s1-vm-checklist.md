# S1 VM checklist: Windows 11 x64 and Ubuntu 24.04

Pending owner input. Fill the **Observed** column and send the file back (or paste it into the PR). Builds come from the throwaway workflow `.github/workflows/spike-win-linux.yml` on branch `spike/s1-win-linux`. If a step fails, write what you saw and keep going; later steps are independent unless noted.

Result codes: **OK** as expected, **DIFF** different (describe), **SKIP** could not run (why).

## 0. Get the build

1. Open the Actions run for the workflow "Spike S1 Windows and Linux app (throwaway)" (run it from the Actions tab with "Run workflow" on branch `spike/s1-win-linux`, or use the latest push run).
2. Download artifact `queravue-Windows-patched` (Windows VM) or `queravue-Linux` (Ubuntu VM). The plain `queravue-Windows` build cannot find its core and cannot connect to it (breaks W1 and W2 in `docs/perf/iteration-19.md`); the `-patched` one has those two lines changed in CI only. Record in 0.1 that you used it. Each is the release bundle with `queravued` (`queravued.exe`) already next to the app executable. Missing artifact means that OS failed to build: stop and report which job.
3. Windows: unzip to `C:\spike\queravue` (any path without spaces). Linux: `mkdir ~/spike && unzip queravue-Linux.zip -d ~/spike/queravue && chmod +x ~/spike/queravue/queravue ~/spike/queravue/queravued`.
4. Record: OS build (`winver` / `lsb_release -a`), `echo $XDG_SESSION_TYPE` on Linux, desktop (GNOME/KDE), Docker available (yes/no).

| # | Step | Expected | Observed |
|---|---|---|---|
| 0.1 | Artifact downloaded and unzipped | `queravue(.exe)` and `queravued(.exe)` in one folder | |
| 0.2 | Windows: SmartScreen / Defender warning on first run? | Unsigned build: a warning is expected; note exact text and whether "Run anyway" works | |
| 0.3 | Linux: missing shared libraries (`ldd ~/spike/queravue/queravue \| grep "not found"`) | Nothing printed | |

## 1. Launch with the embedded core

| # | Step | Expected | Observed |
|---|---|---|---|
| 1.1 | Start the app (Windows: double click `queravue.exe`; Linux: `./queravue` from a terminal, keep it open) | Window opens within a few seconds, no "core binary not found" banner | |
| 1.2 | Core status indicator (bottom bar or Core status panel) | Shows connected, protocol version, no error | |
| 1.3 | Windows: Task Manager Details tab; Linux: `pgrep -a queravued` | One `queravued` process, parent is the app (or the agent, see section 6) | |
| 1.4 | Terminal output on Linux (or `queravued` logs) | JSON logs on stderr, no panics | |
| 1.5 | Close the app window normally | `queravued` process disappears within about 4 s. Note if it lingers (known risk: no SIGTERM on Windows) | |
| 1.6 | Windows: `dir %TEMP%\queravue-*`; Linux: `ls /tmp/queravue-*` | No leftover socket directory after a clean close | |
| 1.7 | Kill the app from Task Manager / `kill -9 <app pid>`, then check the core | `queravued` exits by itself (stdin EOF) within a few seconds | |
| 1.8 | Window scaling at 150 % (Windows) / 200 % HiDPI (Linux) | Text sharp, layout not clipped | |

## 2. AF_UNIX connect

The app connects to the core over `AF_UNIX`; CI already probes this on the runners (see the PR), this confirms it on a real desktop and as a normal user.

| # | Step | Expected | Observed |
|---|---|---|---|
| 2.1 | Step 1.2 passed (that is the AF_UNIX connect) | Connected | |
| 2.2 | Windows PowerShell while the app runs: `Get-ChildItem $env:TEMP -Filter queravue-* -Recurse -Depth 1` | A `core.sock` file in a `queravue-*` folder | |
| 2.3 | Windows: temp path length. `echo $env:TEMP` | Under about 80 chars (AF_UNIX path limit 108). If the user name is very long, note it | |
| 2.4 | Linux: `ss -xl \| grep queravue` | One listening socket under `/tmp/queravue-*/core.sock` | |
| 2.5 | Linux: `stat -c '%a %U' /tmp/queravue-*/core.sock` | `600` (or `755` dir / socket owned by you) and your user | |
| 2.6 | Set `QUERAVUE_CORE_BIN` to a wrong path and start the app | Clear error message, not a crash | |

## 3. PostgreSQL connection and query

Docker: Windows needs Docker Desktop (WSL2) or run PostgreSQL natively; Ubuntu: `sudo apt install docker.io` then add yourself to `docker`. Or point at any reachable PostgreSQL and note which.

```bash
docker run -d --name s1-pg -e POSTGRES_USER=queravue -e POSTGRES_PASSWORD=queravue -e POSTGRES_DB=queravue -p 127.0.0.1:5432:5432 postgres:17
```

| # | Step | Expected | Observed |
|---|---|---|---|
| 3.1 | New connection: PostgreSQL, host `127.0.0.1`, port 5432, user/password/db `queravue`. Test | "Connection OK" with server version | |
| 3.2 | Save the connection (untick "save password" first), reopen the app | Connection listed again | |
| 3.3 | Open an editor, run `select generate_series(1, 100000) as n, now()` | Rows stream into the grid, scrolling smooth, status shows 100000 rows | |
| 3.4 | Cancel a long query: `select pg_sleep(30)`, press cancel | Stops within a second, no hang | |
| 3.5 | Editor typing: type 3 lines of SQL, select, copy, paste, undo, redo (Ctrl on both OSes) | Vendored `re_editor` behaves: caret, selection, IME-free typing, shortcuts, syntax colours | |
| 3.6 | Keyboard shortcuts: open command palette | Opens with Ctrl+Shift+P or the shown Windows/Linux shortcut (note what the UI shows: any "Cmd" text is a finding) | |
| 3.7 | Text with non-ASCII in a query result: `select 'żółć ñ 日本語 😀'` | Rendered, no tofu boxes | |

## 4. Clipboard image copy

Where there is a "Copy as image" action (dashboard tile or chart). The code path is a platform channel `queravue/clipboard` that exists only in the macOS runner, so the expected result is a graceful no-op.

| # | Step | Expected | Observed |
|---|---|---|---|
| 4.1 | Dashboard, add a tile with a chart, use "Copy as image" | Predicted: nothing is copied and no crash (the app gets `false`); note any message shown | |
| 4.2 | Paste into Paint / an image editor (Windows) or GIMP / `xclip -selection clipboard -t image/png -o \| file -` (Linux) | Predicted: no image. If an image appears, the path works and the prediction is wrong | |
| 4.3 | Text copy from the grid (select cells, Ctrl+C) and paste in Notepad / a text editor | Tab separated text | |

## 5. File picker

| # | Step | Expected | Observed |
|---|---|---|---|
| 5.1 | Any "Open file" action (import, SQL file open) | Native dialog (Windows common dialog, Linux GTK portal or GTK dialog) opens | |
| 5.2 | Pick a file, confirm | File loaded | |
| 5.3 | Any "Save as" / export action | Native save dialog, file written to the chosen path | |
| 5.4 | Choose a folder (export root) | Folder dialog works; path with a space and non-ASCII name | |
| 5.5 | Cancel a dialog | App continues, no error | |
| 5.6 | Linux on Wayland: repeat 5.1 | Dialog appears. Note the session type | |
| 5.7 | Open a PDF from GridFS preview, or Settings → open logs folder | `explorer` / `xdg-open` opens the viewer or folder (note: Explorer returns exit code 1 even on success, so an error message here may be a false alarm) | |

## 6. Saving a password (keychain)

Run on the **desktop** VM first.

| # | Step | Expected | Observed |
|---|---|---|---|
| 6.1 | Windows: edit the connection from 3.1, tick "save password", save, restart the app, connect | Connects without asking for the password | |
| 6.2 | Windows: Control Panel → Credential Manager → Windows Credentials | An entry for `Queravue` (target looks like `ref@Queravue`) | |
| 6.3 | Windows: delete the connection | The credential entry is removed | |
| 6.4 | Ubuntu desktop: same as 6.1 | Connects without asking. First use may show a "create keyring" / unlock prompt; note it | |
| 6.5 | Ubuntu desktop: `secret-tool search service Queravue` (package `libsecret-tools`) or Seahorse | One item per saved password | |
| 6.6 | Ubuntu desktop: lock the keyring in Seahorse (right click login → Lock), connect again | A prompt, or a clear typed error, never a hang beyond about 10 s | |

**Headless Ubuntu 24.04** (server image or `ssh` into a VM with no desktop session and no keyring daemon):

```bash
mkdir -p ~/spike && unzip queravue-Linux.zip -d ~/spike/queravue && chmod +x ~/spike/queravue/queravued
cd ~/spike/queravue
export QUERAVUE_TOKEN=spike QUERAVUE_SOCKET=/tmp/s1.sock
./queravued --exit-on-stdin-eof < <(sleep 600) &
echo "DBUS: $DBUS_SESSION_BUS_ADDRESS"; busctl --user list 2>&1 | head -3
```

| # | Step | Expected | Observed |
|---|---|---|---|
| 6.7 | Core starts with no `DBUS_SESSION_BUS_ADDRESS`, no display | Core runs; no crash at startup | |
| 6.8 | `secret-tool store --label=t service s1 k v` (to confirm there is no Secret Service) | Fails: no bus or no provider | |
| 6.9 | From a desktop-less client: save a connection password through the app on a machine whose keyring is absent (or run the core tests: `cd core && go test ./internal/secrets/...`, needs Go) | The save is refused with a clear message, no plaintext fallback, no hang over 10 s | |
| 6.10 | `ls ~/.config/queravue ~/.local/state/Queravue 2>/dev/null; grep -ril "queravue" ~/.config 2>/dev/null` after 6.9 | No file contains the password | |
| 6.11 | Optional: install `gnome-keyring` and `dbus-user-session`, log in over a console, repeat 6.9 | Password stored (SSH sessions often lack the unlocked collection; note result) | |

## 7. Agent: register, run, unregister

The agent keeps `queravued` running without the UI. Use the core CLI directly, then the Settings → Agent screen.

Windows (PowerShell, in the bundle folder):

```powershell
.\queravued.exe agent install
.\queravued.exe agent status
schtasks /Query /TN QueravueAgent /V /FO LIST
```

Linux:

```bash
./queravued agent install
./queravued agent status
systemctl --user status queravue-agent.service
journalctl --user -u queravue-agent -n 30
```

| # | Step | Expected | Observed |
|---|---|---|---|
| 7.1 | `agent install` | Exit 0, message about registration | |
| 7.2 | Windows: `schtasks /Query` shows the task, trigger "At log on", Run As your user, "Run only when user is logged on" | Matches | |
| 7.3 | Linux: unit is `enabled` and `active (running)` under `systemctl --user` | Matches. Needs a user systemd session (`systemctl --user` works over `ssh`? note) | |
| 7.4 | `agent status` | `running: pid ...`, protocol, socket path | |
| 7.5 | Windows: socket under `%LOCALAPPDATA%\Queravue\run`; Linux: under `$XDG_RUNTIME_DIR/queravue` | Exists; Linux dir mode 700 (`stat -c %a`) | |
| 7.6 | Start the app: it attaches to the running agent instead of spawning a second core | Only one `queravued`; core status shows agent mode | |
| 7.7 | Close the app | The agent keeps running (process still there) | |
| 7.8 | Log out and in again (Windows), or reboot (Linux: also try `loginctl enable-linger $USER` then reboot without logging in) | Windows: agent back after logon. Linux with linger: agent running with no login | |
| 7.9 | Windows: sign out, check Task Manager before and after on a real logon | Task starts at logon (this was not verified in CI) | |
| 7.10 | `agent uninstall` | Exit 0, process stops, task / unit removed (`schtasks /Query /TN QueravueAgent` and `systemctl --user list-unit-files 'queravue*'` return nothing) | |
| 7.11 | After uninstall, files left behind | List `%LOCALAPPDATA%\Queravue` / `~/.local/state/Queravue` and `~/.config/systemd/user` | |
| 7.12 | Settings → Agent screen: install, status, remove through the UI | Same results as the CLI | |

## 8. Desktop notification

Create a task (Tasks → New job, e.g. `select 1`, "Run now") with the **Desktop** notification channel on completion; if the UI has no such option, note it and skip.

| # | Step | Expected | Observed |
|---|---|---|---|
| 8.1 | Windows: run with the app open | A toast "Queravue" appears (in Action Center too) | |
| 8.2 | Windows: with focus assist / Do not disturb on | Toast silently goes to Action Center | |
| 8.3 | Ubuntu GNOME: run with the app open | A notification bubble appears via `org.freedesktop.Notifications` | |
| 8.4 | Ubuntu: same run from the agent (app closed, section 7) | Notification still appears (agent in `systemd --user` has the session bus) | |
| 8.5 | Windows: same run from the agent (app closed) | Notification appears, or the failure is logged with a typed error | |
| 8.6 | Headless Ubuntu | Run does not fail; notification error is logged only | |

## 9. Report back

- Total OK / DIFF / SKIP per OS: ____
- Anything not on this list that looked wrong (fonts, window chrome, tray, shortcuts showing "Cmd"): ____
- Screenshots or logs attached for each DIFF: ____
