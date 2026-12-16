# ADR 0044 — Packaging, signing and distribution

**Status:** Proposed · 2026-12-16 · Owner signed off iteration 19 D1 to D4 (option a each) on 2026-12-16. Details marked "to confirm" wait for spikes S1 and S2. Plan: `docs/plans/iteration-19.md`. Related: ADR 0019 (DuckDB cgo), 0028 (agent lifecycle), 0029 (agent security).

## Context
There is no release pipeline: macOS builds are signed ad hoc with the sandbox off, the app is macOS-only, versions are `0.1.0+1` and `0.1.0-dev`. A 1.0 release must install on macOS, Windows and Linux without security blocks.

## Decision

1. **Platforms (D1).** macOS universal (arm64 + x64), Windows x64, Linux x64. Release cores are built natively per OS and arch in CI with the `duckdb` tag, so Parquet works in the shipped binary.
2. **macOS (D2).** Developer ID outside the Mac App Store: hardened runtime, notarized and stapled DMG. The app sandbox stays off, because the app spawns `queravued`, registers a LaunchAgent and opens Unix sockets (ADR 0028). Entitlements: hardened runtime only; `com.apple.security.cs.disable-library-validation` is added only if S2 shows DuckDB needs it (to confirm in S2). The embedded `queravued` is signed with the app. The Apple Developer membership, the Developer ID Application certificate and an App Store Connect API key are CI secrets owned by the owner.
3. **Windows (D3).** A per-user Inno Setup installer into `%LocalAppData%\Programs\Queravue`, no admin rights, signed with Azure Trusted Signing (an OV certificate if validation fails). The installer registers and removes the agent logon task and sets the ACL on `run\` (ADR 0029). MSIX is rejected: its versioned `WindowsApps` path changes on each update and breaks the logon task's program path.
4. **Linux (D4).** AppImage and `.deb` (Ubuntu 22.04+, Debian 12+). Packages are unsigned; a minisign-signed `SHA256SUMS` is published. `.deb` installs to `/opt/queravue`; the AppImage registers the `systemd --user` unit from its stable `$APPIMAGE` path. Secret Service is required: without it the app says so and refuses to save passwords, with no plaintext fallback. Flatpak and Snap are a 1.x question because sandboxing conflicts with the agent unit.
5. **Names and versions.** Artifacts are `Queravue-<version>-<os>-<arch>.<ext>`. The git tag is the version source; CI writes it into the `pubspec.yaml` build name and the core `-ldflags`. The appcast and `SHA256SUMS` are attached to the same GitHub Release.
6. **Release workflow.** A tag `v*` triggers a workflow that builds, signs and publishes. Secrets live in GitHub Actions secrets of a protected `release` environment; a dry run on a test tag precedes `v1.0.0-rc.1`.
7. **Build tools** (not shipped as libraries): Inno Setup, `appimagetool`, `dpkg-deb`, `minisign`, `create-dmg` or `hdiutil`. Licences are checked in the PR that adds each.

## To confirm
Entitlements and notarization findings (S2); Windows and Linux app gaps (S1); the exact paths the Linux packages register.

## Consequences
- PR 7 (macOS) and PR 8 (Windows, Linux) block on the owner's signing accounts.
- A Mac App Store build is out of scope.
