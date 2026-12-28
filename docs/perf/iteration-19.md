# Iteration 19 measurements and spikes

## S1 — Windows and Linux app

Spike S1 of [iteration 19](../plans/iteration-19.md). Findings only: no change to `app/lib`. The spike's throwaway workflow and helper scripts (a generated-runners copy, a Dart `AF_UNIX` probe, smoke launches, a CI-only patched Windows build) are removed; the run links below are the evidence and GitHub keeps their logs for a limited time. Fixes landed in #223 (launch, runners, embedded core) and #224 (tests).

### Method
- A script copied `app/`, ran `flutter create --platforms=windows,linux` and removed the generated `widget_test.dart`. The generated runners need no hand edits to build.
- CI on `windows-latest` and `ubuntu-latest` (Flutter 3.50.3): build `queravued`, add runners, `flutter analyze`, `flutter build`, `flutter test`, a Dart probe of the launcher steps against the real core, a smoke launch of the built app with the core embedded (Linux under xvfb), and an upload of the bundle with `queravued` next to the executable (artifacts `queravue-Windows`, `queravue-Linux`, 14 days).
- A third job patches the two Windows launch breaks (W1, W2) in its CI checkout only, to see what comes after them.
- Runs: [build, test, probe](https://github.com/doubledare704/queravue/actions/runs/49853389847), [Linux smoke](https://github.com/doubledare704/queravue/actions/runs/49856677046), [Windows smoke with `QUERAVUE_CORE_BIN`](https://github.com/doubledare704/queravue/actions/runs/49859935093), [Windows patched probe](https://github.com/doubledare704/queravue/actions/runs/49863143099).

### What works with no change
- **Build:** `flutter build windows --release` and `flutter build linux --release` succeed on a stock runner, with the vendored `re_editor`, `material_ui`, `file_selector` (endorsed `file_selector_windows` / `_linux` resolve) and `grpc`. `flutter analyze` is clean on both. Bundle sizes: Windows 68 MB, Linux 66 MB zipped (default core, no DuckDB).
- **`AF_UNIX` from Dart on both OSes** ([Windows probe](https://github.com/doubledare704/queravue/actions/runs/49853389847/job/153618555565), [Linux probe](https://github.com/doubledare704/queravue/actions/runs/49853389847/job/153618555953)): `FileSystemEntity.typeSync` reports `unixDomainSock`, `Socket.connect(InternetAddress(path, type: unix))` succeeds, socket path is 64 chars on Windows (limit 108) and 30 on Linux. This confirms ADR 0029 §3 for the launcher's own socket.
- **Linux app launch under xvfb** ([job](https://github.com/doubledare704/queravue/actions/runs/49856677046/job/153630169543)): the app starts the embedded core, which listens on `/tmp/queravue-*/core.sock`; `queravued` is gone 5 s after the app is terminated; second launch sweeps the stale spool dir. Only xvfb noise (AT-SPI, DRI3).
- **Windows with W1 and W2 patched** ([job](https://github.com/doubledare704/queravue/actions/runs/49863143099/job/153653057070)): the core starts from `queravued.exe`, the app stays up with no `core lost` line for 25 s, and `queravued` is gone after the app is stopped. So the app-to-core connection over `AF_UNIX` works end to end once the two breaks are fixed.

### Breaks found
Sizes are for one developer including tests, in working days.

| # | Break | Cause | Evidence | Size | Status |
|---|---|---|---|---|---|
| W1 | Windows: the app never finds the core ("core binary not found") | `ProcessCoreLauncher.resolveBinary` returns `$exeDir/queravued` ([core_launcher.dart:73](https://github.com/doubledare704/queravue/blob/main/app/lib/core_client/core_launcher.dart)); the file is `queravued.exe` and the path is joined with `/`. `ProcessAgentCli` and `bundledBinary` use the same method, so agent registration would point at a missing file too | [smoke](https://github.com/doubledare704/queravue/actions/runs/49859935093/job/153641710820) before the patch | 0.25 (use `package:path`, add `.exe` on Windows, test) | Fixed, #223 |
| W2 | Windows: the core starts but the app throws "Windows core endpoint must be a loopback host:port address" in a restart loop | `CoreEndpoint.parse` rejects every path on Windows ([grpc_stream.dart:90](https://github.com/doubledare704/queravue/blob/main/app/lib/core_client/grpc_stream.dart)), contrary to ADR 0029 §3 (`AF_UNIX`). Windows paths contain `\` so they reach that branch | [smoke](https://github.com/doubledare704/queravue/actions/runs/49859935093/job/153641710820) | 0.25 (drop the throw, keep TCP parsing, update the endpoint tests) | Fixed, #223 |
| W3 | Windows: no graceful core shutdown | `_ProcessCoreHandle.shutdown` sends `ProcessSignal.sigterm`; on Windows Dart maps it to `TerminateProcess`: `kill` returns true, the core exits with -1 at once, no cleanup, no 3 s wait | [probe](https://github.com/doubledare704/queravue/actions/runs/49853389847/job/153618555565): `exit after sigterm: -1` | 0.5 (close stdin, which the core already treats as shutdown, then wait; test) | Fixed, #223 |
| W4 | Image clipboard does nothing on Windows and Linux, silently | `PlatformImageClipboard` talks to the method channel `queravue/clipboard`, implemented only in [MainFlutterWindow.swift](https://github.com/doubledare704/queravue/blob/main/app/macos/Runner/MainFlutterWindow.swift); elsewhere `MissingPluginException` becomes `false` | static | 1.5 to 2 (Win32 clipboard in the runner and GTK `gtk_clipboard_set_image`, or a plugin; a dependency decision for the PR) | Fixed, PR 6c (native clipboard code in both runners, no new dependency; Linux round trip run, Windows read back in CI, manual Paint paste still to do) |
| W5 | `flutter test`: 90 failures on each OS, all golden pixel diffs in 24 test files | Goldens were recorded on macOS; text and shape rendering differ on the other OSes (worst diff 2.97 %, 27,403 px). No other Linux failure | [Linux](https://github.com/doubledare704/queravue/actions/runs/49853389847/job/153618555953), [Windows](https://github.com/doubledare704/queravue/actions/runs/49853389847/job/153618555565) | 1 (decide: macOS-only goldens with `skip` elsewhere, or a per-OS golden directory; the first is cheapest) | Fixed, #224 (goldens render, compared on macOS only) |
| W6 | `flutter test` on Windows: `gridfs_upload_test` 2 cases fail with `HTTP/2 ... Stream was terminated by peer (errorCode: 8)` where the test expects `UNAUTHENTICATED` or an early in-band response | Probably the in-test server closing a loopback socket while the client still writes (TCP reset on Windows); not shown to be an app bug | [Windows](https://github.com/doubledare704/queravue/actions/runs/49853389847/job/153618555565) | 0.5 (investigate; fix the fixture or the client) | Fixed, #224 (test server no longer resets after the response) |
| W7 | `flutter test` on Windows: `export_controller_test` expects `people.csv`, gets the full temp path | Test lists the directory and compares full paths against a bare name; Windows path separators and 8.3 temp names | same job | 0.1 | Fixed, #224 |
| W8 | The bundle has no core | macOS embeds `queravued` with an Xcode build phase ([dev/embed-queravued.sh](https://github.com/doubledare704/queravue/blob/main/dev/embed-queravued.sh)); the generated Windows and Linux runners have no equivalent. The spike copied the file by hand | static | 1 (CMake `install` rule per runner; DuckDB variant needs a C toolchain on each runner: MinGW on Windows) | Fixed, #223 |
| W9 | Hard-coded macOS shortcut text and binding | `connection_dialog.dart:105` uses `meta: true` (Cmd+Enter) instead of `primaryShortcut`; user-visible `⌘` in `dashboard_actions.dart:110,119`, `connection_details.dart:30`, `connection_sidebar.dart:42` | static (grep) | 0.5 | Fixed, #223 (the connection dialog already bound Ctrl+Enter) |
| W10 | Runner identity | Generated runners carry the `dev.queravue` org default, a generic `Runner.rc` (company, product, icon) and window title; no minimum window size | static | 0.5 (icon work waits for the installer PR 8) | Fixed in #223 except icons (PR 8) |

Total for PR 6 from this list: about 6 to 7 days, plus whatever the VM run finds (reserve 1 to 2 days). W1, W2 and W8 are the blockers for "launch and query"; W3 and W4 are the visible behaviour gaps; W5 to W7 are what `flutter test` needs to go green on both OSes in CI (the PR 6 done-when).

After 6a, 6b and 6c nothing from this list is open, only whatever the VM run finds.

### Not verified in CI (pending owner input)
The CI runners have no real logon session, desktop, clipboard, keyring prompter or file dialogs. The manual checklist is [dev/spikes/release/s1-vm-checklist.md](https://github.com/doubledare704/queravue/blob/main/dev/spikes/release/s1-vm-checklist.md) (Windows 11 x64, Ubuntu 24.04 desktop, one headless Ubuntu). It covers: launch with the embedded core, `AF_UNIX` on a real desktop, PostgreSQL connection and query, clipboard image, file picker, saving a password (Credential Manager, Secret Service present and absent), agent register, run and unregister (Task Scheduler logon task, `systemd --user`), desktop notification, and the `re_editor` and shortcut behaviour. **Status: not run.** Windows needs W1 and W2 fixed (or `QUERAVUE_CORE_BIN` plus a patched build from the CI job) before most steps can pass; the checklist says what to expect on an unpatched build.

Static findings still to confirm in the VMs:
- **Keychain:** `go-keyring` runs on Windows (Credential Manager) and Linux (Secret Service over D-Bus) in the core; the core logs `secrets: keychain` on both runners. Only macOS has a deadline-killable read (`GetContext`). Windows credential size limits and the Linux prompter case are unmeasured (ADR 0029 §5 lists them as unverified).
- **Desktop notification:** core has `notify/desktop_windows.go` and `desktop_linux.go` (D-Bus `org.freedesktop.Notifications`); nothing exercised them here.
- **Agent registration:** golden-tested only (`core/internal/agent/service`); the existing `agent-windows` CI job covers Task Scheduler create and delete. A real logon and linger run is in the checklist.
- **Linux Wayland and HiDPI file dialogs**, and Explorer returning exit code 1 on success (`agent_log_reveal.dart` ignores the result, `pdf_previewer.dart` throws on non-zero for `rundll32`).

## S2 — macOS self-signing

2026-12-23, macOS 27.3.1 arm64, Xcode 27.3. A release build with a universal DuckDB core, signed with a throwaway self-signed certificate in a temporary keychain. No Apple account was used and no certificate was marked as trusted. No change to `app/` or `core/`.

| Check | Result |
|---|---|
| Universal core with DuckDB, cross-built on arm64 (`clang -arch x86_64`) and joined with `lipo` | Builds, 291 MB. The x64 half was not run |
| `codesign` with an untrusted self-signed certificate | Works; `codesign --verify --deep --strict` passes, also for the app inside the DMG |
| Launch, no hardened runtime | App and embedded core start |
| Launch, hardened runtime, no extra entitlement | **Crashes at start:** dyld refuses `FlutterMacOS.framework` ("different Team IDs"; a self-signed certificate has none) |
| Launch, hardened runtime and `disable-library-validation` | App and embedded core start |
| DuckDB under hardened runtime without that entitlement | The 9 Parquet tests of `internal/api` and the `internal/engine/duckdb` tests pass |
| LaunchAgent from the signed bundle (own label) | Registers and runs; the process carries the certificate's identity; uninstall leaves no job, plist or process |
| Bundle replaced while the agent runs, same certificate | The agent keeps running the old binary; after stop and start it runs the new one |
| Keychain | The agent reports the secret store reachable, without a prompt |
| DMG (`hdiutil`, ULFO) | 114 MB, app 349 MB |
| `spctl` on the app and on the DMG | Rejected, as expected without notarization |

### Findings
- **`get-task-allow` is in today's Release build.** `flutter build macos --release` with ad hoc signing leaves this debugging entitlement in; signing again with `Release.entitlements` removes it.
- **Keychain access does not depend on the app's signature.** Reads and writes go through `/usr/bin/security` (ADR 0029), so a new certificate or an update should not cause Keychain prompts.
- **Agent path.** `agent install` records the path of the running binary, and nothing checks that it is a stable one. Started from the quarantined DMG, macOS runs the app from a random `/private/var/folders/.../AppTranslocation/` path (seen in this run). An agent registered from there would point at a path that goes away, so it would break later. PR 7 should refuse and ask the user to move the app to Applications.
- **A self-signed DMG is itself blocked.** Opening the quarantined DMG shows "Not Opened: Apple could not verify ... is free of malware", before the user ever sees the app. The same DMG without its own signature opens, so only the app needs approval. Do not sign the DMG.
- **App icon.** The macOS app uses the Queravue icon. Windows still needs an icon in PR 8 (W10).

### First launch by hand
Same Mac, quarantined DMG without its own signature:
1. The DMG opens with no block. Started from its window, the app is refused ("Queravue Not Opened"); only **Done** is offered.
2. After dragging it to Applications, the first launch is refused the same way.
3. System Settings, Privacy & Security, **Open Anyway** starts the app and its embedded core from `/Applications/Queravue.app`, not from a translocated path.

The install page needs these steps with pictures: the refusal does not mention Open Anyway.

Not tested: macOS 15 (the exit-test version), an Intel Mac, and updating an approved app.

## S3 — Update with the agent running (macOS)

2026-12-28, the same Mac family as S2 (arm64), Sparkle 2.11.1. Two release builds (build 1 and 2, core versions 0.0.1 and 0.0.2, no DuckDB), self-signed with a throwaway certificate, own bundle id, agent label and config directory. The update was served as a DMG with an EdDSA-signed appcast from `127.0.0.1` and installed unattended. Spike code is not kept. The Windows half is not run.

| Check | Result |
|---|---|
| Sparkle update of a self-signed app with no Team ID | Downloads, installs and relaunches with no prompt; `codesign --verify --deep --strict` passes afterwards |
| Agent left running during the swap | The bundle is replaced; the **old agent keeps running** (same pid, 0.0.1) and the new app attaches to it |
| `queravued agent stop` before the install block | The old agent stops; after relaunch the app starts the new one (0.0.2) |
| Time until the new agent ran | 18 s, because launchd throttles a restart within 30 s of the previous start (`ThrottleInterval`) |

### Findings
- **Library: call Sparkle from a small platform channel.** `auto_updater` 2.0.0 needs Dart 3.14 (the project has 3.13.7). The channel needs the updater delegate, which is where the agent is stopped. `auto_updater` 1.0.0 was not tried.
- **The app must compare versions, not only protocols.** It restarts the agent only on a protocol difference, so an update with the same protocol keeps the old binary. A stop hook does not cover a manual DMG install. Fixed after the spike: the app now compares the agent's version with the bundled core's.
- **The app's protocol constant is stale** (`appProtocolVersion` 16, core 19). With a registered agent, `v0.9.0-rc.1` code stops the agent instead of attaching: it was started three times in 66 s and ended stopped. The test builds used 19. Fixed in #247.
- **`dev/package-macos.sh` needs Sparkle's nested code signed first** (`Installer.xpc`, `Downloader.xpc`, `Autoupdate`, `Updater.app`). The spike signed them before running the script; signing without that step was not tried.

Not tested: the interactive update window (`willInstallUpdateOnQuit` covers automatic installs only, so PR 9 must stop the agent on that path too), an agent with a job running, a quarantined app approved with "Open Anyway", a bad signature, a changed certificate, macOS 15 and Intel.
