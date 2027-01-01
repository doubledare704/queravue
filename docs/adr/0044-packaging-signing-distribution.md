# ADR 0044 — Packaging, signing and distribution

**Status:** Proposed · 2026-12-16 · Owner signed off iteration 19 D1 to D4 (option a each) on 2026-12-16 and changed D2 to self-signed on 2026-12-23. Details marked "to confirm" wait for spikes S1 and S2. Plan: `docs/plans/iteration-19.md`. Related: ADR 0019 (DuckDB cgo), 0028 (agent lifecycle), 0029 (agent security).

## Context
There is no release pipeline: macOS builds are signed ad hoc with the sandbox off, the app is macOS-only, versions are `0.1.0+1` and `0.1.0-dev`. A 1.0 release must install on macOS, Windows and Linux; on macOS after one manual approval (D2).

## Decision

1. **Platforms (D1).** macOS universal (arm64 + x64), Windows x64, Linux x64. Release cores are built natively per OS and arch in CI with the `duckdb` tag (except macOS arm64, cross-built on an Intel runner since 2026-12-29 because GitHub often has no free arm64 Mac), so Parquet works in the shipped binary.
2. **macOS (D2, changed by the owner on 2026-12-23).** A self-signed DMG outside the Mac App Store, not notarized: a Developer ID needs the paid Apple Developer Program. The first launch is blocked by Gatekeeper and the user approves it once in System Settings, Privacy & Security, "Open Anyway"; the install page says so. The app sandbox stays off, because the app spawns `queravued`, registers a LaunchAgent and opens Unix sockets (ADR 0028).
    - One long-lived self-signed certificate signs every release, so the app keeps the same designated requirement. It is a CI secret; the owner keeps an offline backup.
    - Hardened runtime is on, with `com.apple.security.cs.disable-library-validation`: a self-signed certificate has no Team ID, and without the entitlement the app cannot load `FlutterMacOS.framework` (S2). DuckDB does not need it.
    - The release workflow signs the frameworks, then `queravued`, then the app, after `flutter build`. That also drops `get-task-allow`, which the ad hoc Release build carries. The DMG itself is left unsigned: Gatekeeper refuses to open a self-signed one (S2).
    - Moving to Developer ID later means a new certificate, no library-validation entitlement, and a notarize and staple step. It changes the app's identity, so test that update.
3. **Windows (D3).** A per-user Inno Setup installer into `%LocalAppData%\Programs\Queravue`, no admin rights, signed with Azure Trusted Signing (an OV certificate if validation fails). The installer registers and removes the agent logon task and sets the ACL on `run\` (ADR 0029). MSIX is rejected: its versioned `WindowsApps` path changes on each update and breaks the logon task's program path.
4. **Linux (D4).** AppImage and `.deb` (Ubuntu 22.04+, Debian 12+). Packages are unsigned; a minisign-signed `SHA256SUMS` is published. `.deb` installs to `/opt/queravue`; the AppImage registers the `systemd --user` unit from its stable `$APPIMAGE` path. Secret Service is required: without it the app says so and refuses to save passwords, with no plaintext fallback. Flatpak and Snap are a 1.x question because sandboxing conflicts with the agent unit.
5. **Names and versions.** Artifacts are `Queravue-<version>-<os>-<arch>.<ext>`. The git tag is the version source; CI passes it to `flutter build` (`--build-name` gets `MAJOR.MINOR.PATCH`, a `--dart-define` the full version) and to the core `-ldflags`; `pubspec.yaml` is not edited. The appcast and `SHA256SUMS` are attached to the same GitHub Release.
6. **Release workflow.** A tag `v*` triggers a workflow that builds, signs and publishes. Secrets live in GitHub Actions secrets of a protected `release` environment; a dry run on a test tag precedes `v1.0.0-rc.1`.
7. **Build tools** (not shipped as libraries): Inno Setup, `appimagetool`, `dpkg-deb`, `minisign`, `create-dmg` or `hdiutil`. Licences are checked in the PR that adds each.

## To confirm
Windows and Linux app gaps (S1).

Linux paths (PR 8): the `.deb` installs `/opt/queravue` with links in `/usr/bin`, and its unit runs `/opt/queravue/queravued`. The AppImage's unit runs the AppImage file itself, which passes `agent` and `mcp` on to `queravued`. Removing the `.deb` removes every user's unit that points into `/opt/queravue`; an AppImage has no uninstall hook, so the agent is turned off in the app before the file is deleted.

## Consequences
- The Windows half of PR 8 blocks on the owner's signing account; macOS and Linux do not.
- Some users will stop at the Gatekeeper block, and managed Macs may not allow "Open Anyway".
- A Mac App Store build is out of scope.
