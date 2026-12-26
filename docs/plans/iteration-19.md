# Iteration 19 plan — RBAC dashboard + release hardening

**Status:** Approved · 2026-12-16 · Protocol version 19 · ADRs 0043 to 0046 (proposed in PR 0). Owner signed off D1 to D10 on 2026-12-16, all as recommended (option a; D9: Apache-2.0). Done: PR 0 (#219), S1 (#222), PR 6a (#223), PR 6b (#224), PR 11 (#221), PR 13 (#218, #220), CI fixes (#226, #227, #228), PR 1 (#229), PR 2 (#230), PR 3 (#231), PR 4 (#232), PR 5 (#233), PR 10 (#234), PR 6c (#235), CI fixes (#236, #237). D2 changed on 2026-12-23: the macOS 1.0 is self-signed, with no paid Apple account (ADR 0044). S2 is done (findings in `docs/perf/iteration-19.md`). PR 7 (self-signed macOS pipeline, #239) is merged, and its dry run from `main` passed. The certificate and the `release` environment are set up; the `v0.9.0-rc.1` tag built a signed DMG and a draft release, and that app installs and opens on the owner's Mac. A manual UI check of that build on five engines led to the fixes in #241; the MySQL reconnect still needs a re-check on the next build. Next: PR 8 Linux can start; PR 8 Windows and the Windows half of S3 wait on the signing certificate and a Windows VM.

## Goal (from ROADMAP)
- Users/roles/grants view and editor (Postgres, MySQL, Mongo).
- Packaging: self-signed macOS DMG (D2 as changed on 2026-12-23; the ROADMAP asked for notarized), Windows MSIX/installer, Linux AppImage/deb; auto-update.
- Performance pass against the PRD budgets; accessibility; docs site.
- **Done when:** a v1.0 release candidate installs cleanly on all three OSes.

The exit criterion as a test (PR 14, details under "Exit test"):
- A tag `v1.0.0-rc.1` makes CI build, sign and publish the macOS DMG, the Windows installer, and the Linux AppImage and `.deb`.
- Each installs on a clean machine (macOS 15 arm64, Windows 11 x64, Ubuntu 24.04 x64) without a SmartScreen block or a manual `chmod` (macOS: after the documented one-time "Open Anyway", D2), opens a connection to a docker database and runs a query in under 5 s from launch (PRD §3.4).
- `v1.0.0-rc.2` reaches an rc.1 install through the in-app update on macOS and Windows, with the background agent running, and the agent comes back on the new binary.
- Uninstall leaves no agent registration (LaunchAgent, logon task, systemd unit) and no running process.

Added exit criteria:
- RBAC: on docker PostgreSQL, MySQL, MariaDB and MongoDB the app lists users and roles, shows effective grants, creates a user, grants and revokes, and drops it. Every change is previewed as DDL (or Mongo commands) before it runs. A password never reaches history, logs, the audit log or the preview text (canary test).
- RBAC changes are never reachable over MCP, and on a production connection each change needs the typed confirmation the editor already uses.
- Accessibility: every main screen passes Flutter's `textContrastGuideline` and `labeledTapTargetGuideline` checks in both themes, is fully keyboard-operable, and was smoke-tested once with VoiceOver, Narrator and Orca.
- Budgets hold (see "Budgets").

## What the code says today (it shapes the plan)
- **It. 18 is done** (2026-12-16, protocol 18, ADRs 0040 to 0042). The last ADR is 0042, so this plan takes protocol 19 and ADRs 0043 to 0046.
- **No user management exists.** `UserManager` is named as a planned capability in AGENTS.md rule 3, but no interface, proto or engine code exists. `monitor.proto` reports the session user and missing grants (`pg_read_all_stats` hints) only.
- **The app is macOS-only.** `app/` has a `macos/` runner and no `windows/` or `linux/`. Core already builds and tests on all three (CI matrix `Core + DuckDB`), the agent registers as a Windows logon task and a `systemd --user` unit (golden-tested only), and `zalando/go-keyring` covers Credential Manager and Secret Service. ADR 0029 settled the Windows transport: `AF_UNIX`, confirmed from Go and Dart on Windows build 26100. AGENTS.md "Security" still says "loopback + random token" on Windows; PR 0 fixes that line.
- **macOS signing is ad hoc.** `CODE_SIGN_IDENTITY = "-"`, the app sandbox is off with a comment "Revisit before distribution (It. 19)", no hardened runtime, no notarization. `queravued` is copied into the bundle by `dev/embed-queravued.sh`; the LaunchAgent plist points at that embedded path (ADR 0028).
- **No release pipeline.** No GitHub release exists, no tag workflow, no update feed. Versions are `0.1.0+1` (app) and `0.1.0-dev` (core, set by `-ldflags`).
- **The repository is public and has no licence file.** PRD §10 lists the licence as open. A public 1.0 release needs one (D9).
- **Release builds and DuckDB:** the default core build does not link DuckDB; `embed-queravued.sh` embeds a DuckDB build only if one exists. Parquet import and export (PRD §6.4) need it in the shipped binary.
- **Accessibility:** 39 `Semantics(` uses in `app/lib`; no semantics or contrast guideline tests.
- **Performance:** idle app plus core is 210.8 MiB and the agent 43.5 MiB after the It. 18 re-baseline (ADRs 0028 and 0041); the PRD's 150 MB idle target has been unmet since It. 10. Cold start was last measured in It. 8 (289 ms to core socket open, macOS). Nothing was ever measured on Windows or Linux.
- **Existing safety paths to reuse:** the editor's production confirmation for destructive statements, `explain.ClassifySQL`, `sqldialect.For` quoting and `ddlProfile` (table designer, It. 10), `internal/redact`, history `source` (It. 18), `readonly` policy (RBAC is never read-only, so MCP never sees it).

Carry-forward gaps this iteration meets:
| Gap | What it means here |
|---|---|
| PRD idle target 150 MB unmet (It. 10 onward; re-baselined It. 18) | D8: decide whether 1.0 ships against the re-baselined numbers. |
| Agent registration real only on macOS (It. 15) | PR 8 and the exit run register, run and remove it for real on Windows and Linux. |
| Linux and Windows desktop notifications never run (It. 15) | Exit run sends one on each. |
| DuckDB RSS on Linux and Windows not measured (It. 11) | PR 12 measures it. |
| Manual Claude Code and Cursor MCP run pending (It. 18) | Folded into the exit run on the macOS RC build. |
| No live Anthropic/OpenAI run (It. 18) | Exit run, if the owner sets a key; otherwise stays a gap. |
| `run_query` allocations and the bridge goleak flake (It. 18) | Being fixed in the It. 18 carry-overs PR; not repeated here. |

## Owner decisions
Signed off by the owner on 2026-12-16: D1 to D10 as recommended (option a in each row). D2 was changed on 2026-12-23. Windows signing (D3) has lead time measured in days to weeks.

| # | Decision | Recommendation |
|---|---|---|
| D1 | Platforms for 1.0 | (a) All three, as the ROADMAP says: macOS universal (arm64 + x64), Windows x64, Linux x64. Release cores are built natively per OS and arch in CI with the `duckdb` tag. (b) macOS 1.0, Windows and Linux as public betas: cuts PRs 6 and 8 from the exit, but contradicts the ROADMAP exit. ADR 0044. |
| D2 | macOS distribution | **Changed by the owner on 2026-12-23: (c).** (c) Self-signed DMG outside the Mac App Store, not notarized, free. Users approve the first launch once in System Settings, Privacy & Security, "Open Anyway". One long-lived certificate, kept as a CI secret with an offline backup. App sandbox stays off (ADR 0028). Was: (a) Developer ID, hardened runtime, notarized and stapled DMG; needs the paid Apple Developer Program and stays possible later. (b) Mac App Store: needs the sandbox and an XPC helper instead of the agent; out of scope. ADR 0044. |
| D3 | Windows packaging and signing | (a) A per-user installer (Inno Setup, free and permissively licensed) into `%LocalAppData%\Programs\Queravue`, no admin rights, signed with Azure Trusted Signing (cheapest current option that clears SmartScreen reputation; identity validation takes days) or an OV certificate. The installer registers and removes the agent logon task and sets the ACL on `run\` (ADR 0029). (b) MSIX: installs to a versioned `WindowsApps` path that changes on each update, which breaks the logon task's program path, and restricts spawning helpers; not recommended for 1.0. ADR 0044. |
| D4 | Linux packaging | (a) AppImage and `.deb` (Ubuntu 22.04+, Debian 12+), unsigned packages with a signed `SHA256SUMS` (minisign). `.deb` installs to `/opt/queravue`; AppImage registers the `systemd --user` unit from its stable `$APPIMAGE` path. Secret Service is required; without it the app says so and refuses to save passwords (no plaintext fallback). (b) Also Flatpak/Snap: sandboxing conflicts with the agent unit; a 1.x question. ADR 0044. |
| D5 | Updates | (a) In-app updates on macOS (Sparkle 2) and Windows (WinSparkle), fed by an EdDSA-signed appcast attached to GitHub Releases. The updater stops the agent, swaps the bundle, and the new app restarts the agent; a protocol mismatch between a new app and an old agent already makes the app restart it (ADR 0028). Linux: check-only, links to the release page. One check a day, never on the start path. Adds the `auto_updater` Flutter plugin (MIT) or a thin platform channel, decided in S3. (b) Check-only on all three: simpler, but the ROADMAP asks for auto-update. ADR 0045. |
| D6 | Network calls and privacy | (a) The update check is the only call the app makes on its own. First launch asks once ("Check for updates daily? It sends only the app version and OS."), default Yes, changeable in Settings. No telemetry, no analytics (PRD §7). (b) Updates on with no prompt: conflicts with "no telemetry by default" for users who read the version ping as telemetry. ADR 0045. |
| D7 | Crash reporting (PRD §6.4, opt-in) | (a) Local only: core already recovers panics; the app and core write a crash report (stack, versions, OS, no SQL, no row data, run through `internal/redact`) to the logs folder, and on next launch offer "Copy report" or "Open a GitHub issue" with the report pre-filled. Nothing is uploaded by Queravue. (b) Opt-in upload to Sentry: a third-party processor and a new dependency for a free local-first tool. ADR 0045. |
| D8 | PRD performance budgets for 1.0 | (a) Ship 1.0 against the re-baselined idle numbers (app + core 210.8 MiB, agent 43.5 MiB, ADRs 0028 and 0041), measure Windows and Linux, fix the cheap wins found in PR 12, and amend PRD §7 to the measured numbers with the reason (SDKs, Flutter engine baseline). Cold start ≤ 1.5 s and the 1M-row +200 MB budgets stay as they are. (b) Hold 1.0 until 150 MB: needs a structural change (lazy-loaded core features in a separate process, or dropping SDKs), an iteration of its own. ADR 0046. |
| D9 | Licence | (a) Apache-2.0 for the whole repository: permissive, explicit patent grant, compatible with every current dependency (the Go and Dart dependencies are MIT, BSD or Apache; `re_editor` vendored under its own licence, kept). Adds `LICENSE`, `NOTICE` and a third-party licence list generated in CI and shown in About. (b) MIT: shorter, no patent grant. (c) Source-available (for example BSL): limits commercial reuse; not "free" in the PRD §1 sense. Owner's call; PR 0 records it. |
| D10 | RBAC scope | (a) PostgreSQL (and CockroachDB where its `SHOW GRANTS`/`pg_roles` subset works; otherwise read-only), MySQL 8 and MariaDB 10.6+ (TiDB read-only), MongoDB (users, built-in and custom roles; DocumentDB and Cosmos read-only with their limits). Operations: list users and roles, memberships, attributes (login, superuser, connection limit, valid until, host patterns), effective grants per object, create/alter/drop user and role, grant/revoke, change password. Every change is previewed and applied in one transaction where the engine allows it. Changes to the session's own login or to a role it depends on need an extra confirmation ("you may lock yourself out"). SQL Server, Oracle, ClickHouse, SQLite, DuckDB, Redis: not in 1.0. (b) Read-only RBAC for 1.0: halves the core work but drops the "editor" from the ROADMAP item. ADR 0043. |

## Product defaults (not decisions, change if you disagree)
- RBAC list pages of 500 principals; the grants matrix loads per object type on demand. Built-in roles (`pg_*`, MySQL `mysql.*` system users, Mongo built-ins) are shown but grouped and locked against edits.
- Passwords go from the UI to core in a dedicated field that is excluded from history, logs, previews (shown as `********`) and audit, then into the statement as a bound parameter where the engine allows it (Mongo, MySQL `IDENTIFIED BY` needs a literal: built in core, never returned).
- RBAC writes are recorded in history with source `rbac` and the redacted statement.
- Release artifacts are named `Queravue-<version>-<os>-<arch>.<ext>`; the appcast and `SHA256SUMS` are attached to the same GitHub Release.
- Version source of truth is the git tag; CI writes it into `pubspec.yaml` build name and core `-ldflags`.
- Accessibility target: WCAG 2.2 AA contrast in both themes, 200 % text scale without clipped controls on the main screens, visible focus everywhere, every icon button labelled.

## What we build on
- `sqldialect.For`, `ddlProfile` and the table designer's preview-then-apply flow (It. 10) for RBAC DDL; the editor's production confirmation dialog.
- `explain.ClassifySQL` to keep RBAC statements out of read-only paths (MCP refuses them already).
- `internal/redact`, history `source` (It. 18), `internal/secrets` (Credential Manager / Secret Service via `go-keyring`).
- Agent registration code for launchd, logon task and `systemd --user` (It. 15), and the app's agent launcher and supervisor.
- Perf scripts in `dev/perf-*.sh` and the It. 18 harnesses (`make perf-idle-agent`, `perf-mcp`).

## Decisions to record (PR 0)
- **ADR 0043 — Users and roles capability.** `engine.UserManager` (list principals, describe, effective grants, build change script, apply); per-engine notes; self-lockout guard; password handling; production confirmation; never exposed over MCP.
- **ADR 0044 — Packaging, signing and distribution.** D1 to D4, the CI release workflow, where secrets live, artifact names, the macOS entitlements (hardened runtime, no sandbox, `com.apple.security.cs.disable-library-validation` only if S2 shows DuckDB needs it), Windows install path and ACL, Linux paths.
- **ADR 0045 — Updates, network calls and crash reports.** D5 to D7, appcast signing key custody, agent restart on update, the first-launch prompt.
- **ADR 0046 — 1.0 performance budgets.** D8, measured numbers per OS, PRD §7 amendment.

## Spikes (findings only, in `dev/spikes/release/`, results in `docs/perf/iteration-19.md`)
- **S1 — Windows and Linux app.** `flutter create --platforms=windows,linux` in a scratch copy; build and launch with the embedded core; check `re_editor` (vendored), `material_ui`, `file_selector`, the clipboard image path, the agent launcher, `AF_UNIX` from Dart on Windows 11 and Ubuntu, Secret Service on a desktop Ubuntu and a headless one. List every break.
- **S2 — macOS self-signing.** Sign `queravued` and the app with a self-signed certificate, build a DMG, launch it from quarantine, register the LaunchAgent, confirm the agent runs the signed embedded binary, check Keychain access. Notarization is out (D2).
- **S3 — Update with the agent running.** Sparkle 2 and WinSparkle through `auto_updater` or a platform channel: replace a running bundle while the agent holds `queravued` open (Windows file locks), confirm the agent restarts on the new binary and the app reattaches.

## The app (PRs 5, 6, 10)
- `features/rbac/`: principals list (virtualized, search, built-ins grouped), principal detail (attributes, memberships, effective grants by object with inherited-from), editor (create, alter, grant/revoke matrix, change password), preview pane with the generated script, apply with production confirmation and self-lockout warning. Palette entries and shortcuts for each action. Shown only when Hello reports `user_manager` for the connection's engine.
- `features/settings/`: Updates (on/off, check now, channel), Crash reports (open folder), About (version, licences).
- Accessibility work touches every feature folder (PR 10).

## Contract (PR 0)
- `rbac.proto`: `RbacService` with `ListPrincipals` (paged), `DescribePrincipal`, `ListGrants` (by principal or by object, paged), `PreviewChange` (returns the script, redacted, plus warnings: production, self-lockout, built-in), `ApplyChange` (needs the preview token; production needs `confirmed`), typed `RbacErrorKind` (`UNSUPPORTED`, `PERMISSION_DENIED` with the missing privilege as hint, `PREVIEW_STALE`, `CONFIRMATION_REQUIRED`, `SELF_LOCKOUT_CONFIRMATION_REQUIRED`, `BUILT_IN`).
- `RbacChange` is structured (create/alter/drop principal, grant/revoke on object, set membership, set password), never raw SQL from the UI; core builds the statements.
- `history.proto`: no change (source `rbac` is a new value of the existing string).
- Capability `user_manager` per engine in Hello. Protocol 19.
- No update or crash RPCs: both live in the app and the installers.

## Dependencies
- Flutter: `auto_updater` (MIT) for Sparkle 2 / WinSparkle, if S3 confirms it; otherwise a small platform channel and Sparkle via Swift Package Manager.
- Build tools only (not shipped as libraries): Inno Setup (Windows installer), `appimagetool`, `dpkg-deb`, `minisign`, `create-dmg` or `hdiutil`. Licences checked in the PR.
- No new Go dependency planned.

## Budgets
| What | Budget |
|---|---|
| Idle app + core, each OS | ≤ D8 number (macOS 210.8 MiB); Windows and Linux measured and recorded, not over macOS by more than 15 % |
| Idle agent | ≤ 43.5 MiB (ADR 0028 as re-baselined) |
| Cold start to usable window, release build, each OS | ≤ 1.5 s |
| Open a connection and run a query from launch (PRD §3.4) | < 5 s |
| RBAC: list 5,000 principals | first page ≤ 300 ms, scroll frame p95 ≤ 16 ms |
| RBAC: effective grants of one role over 500 tables | ≤ 500 ms |
| Update check | never on the start path; ≤ 1 per day |
| DMG / installer / AppImage size | recorded; no budget |

## PRs and lanes
Lanes: **C** core, **A** app, **P** platform and release.

| PR | Lane | Scope | Done when |
|---|---|---|---|
| S1 | P | Windows and Linux app spike | findings list in `docs/perf/iteration-19.md` |
| S2 | P | macOS self-signing spike | a self-signed DMG launches from quarantine after "Open Anyway" and registers the agent; findings recorded |
| S3 | P | Update with a running agent spike | update swaps the bundle and the agent restarts on the new binary on macOS and Windows; library choice recorded |
| 0 | — | ADRs 0043 to 0046, licence files (D9), `rbac.proto`, Go stubs, capability `user_manager`, protocol 19, AGENTS.md Windows transport line | owner signed off D1 to D10; `buf lint` and `buf breaking` clean; Hello reports 19 |
| 1 | C | `engine.UserManager` and PostgreSQL (CockroachDB read-only check): principals, attributes, memberships, effective grants incl. default privileges, change script via `sqldialect`, apply in a transaction | integration tests on docker PostgreSQL and CockroachDB; self-lockout detection test; password canary |
| 2 | C | MySQL 8 and MariaDB: users@host, roles, global/db/table/column/routine grants from `mysql.*`/`information_schema` (not `SHOW GRANTS` text parsing), partial revokes, change script | integration tests on docker MySQL, MariaDB; TiDB read-only |
| 3 | C | MongoDB: `usersInfo`, `rolesInfo` with privileges, custom roles, `createUser`/`grantRolesToUser`/`updateUser`; DocumentDB and Cosmos read-only | integration tests on docker Mongo; command preview redacts passwords |
| 4 | C | `RbacService`: preview token, production confirmation, self-lockout confirmation, history source `rbac`, redaction, MCP never routes here | api tests; canary over history, logs and preview; production refusal without `confirmed` |
| 5 | A | RBAC dashboard UI (list, detail, editor, preview, apply) | widget tests on fakes; goldens light and dark; e2e on docker PostgreSQL |
| 6 | P | Windows and Linux runners for the app: launcher and agent paths, keychain behaviour, platform gaps from S1; CI builds and unit tests on `windows-latest` and `ubuntu-latest` | app builds and `flutter test` passes on both in CI; manual launch and query on each |
| 7 | P | macOS release pipeline: universal core with DuckDB per arch, hardened runtime and entitlements as in ADR 0044, self-sign, DMG, refuse agent registration outside a stable path; install instructions; tag-triggered workflow with secrets | a test tag produces a self-signed DMG that installs with the documented steps |
| 8 | P | Windows installer (signed, per-user, agent task and ACL, clean uninstall) and Linux AppImage and `.deb` (systemd unit, desktop file, signed checksums) | install, run, uninstall on Windows 11 and Ubuntu 24.04 leave nothing behind |
| 9 | P | Updates: appcast generation and signing in the release workflow, in-app check and install (macOS, Windows), check-only on Linux, first-launch prompt, Settings | rc.1 → rc.2 update on macOS and Windows with the agent running |
| 10 | A | Accessibility pass: semantics labels, focus order and traversal, contrast in both themes, 200 % text scale, guideline tests for main screens | guideline tests green; VoiceOver, Narrator and Orca smoke run recorded |
| 11 | A | Crash reports (D7): app and core writers, redaction, next-launch prompt, "Open a GitHub issue" | a forced panic and a forced Dart error each produce a redacted report; canary test |
| 12 | C/A | Performance pass: idle, cold start and query-from-launch on all three OSes from release builds, DuckDB RSS on Linux and Windows, cheap fixes, PRD §7 amendment (D8) | `docs/perf/iteration-19.md` numbers per OS; budgets met or amended with ADR 0046 |
| 13 | — | Docs site: user docs from `docs/` (guides, engine notes, MCP, assistant) built with MkDocs Material on GitHub Pages, published by CI on `main`; internal docs (plans, ADRs, perf) linked, not themed | site builds in CI and publishes; broken-link check |
| 14 | — | Exit: RC tags, clean-machine install, update and uninstall runs on all three OSes, MCP manual run, release notes, ROADMAP, ADR status | exit criteria recorded and green |

Order: S1 to S3 run while PR 0 is drafted (ADR 0044 and 0045 wait on them). After PR 0: PRs 1, 2, 3 and 6 start together; PR 11 and PR 13 any time. PR 4 needs 1 (2 and 3 plug in). PR 5 needs PR 0 stubs (fakes first) and 4 for its e2e. PR 7 needs S2. PR 8 needs 6 and the D3 certificate. PR 9 needs 7 and 8. PR 10 after PR 5 lands (it covers the RBAC screens too). PR 12 needs 6 and 7. PR 14 needs everything.

## Testing
- RBAC: table-driven unit tests for script generation per engine (quoting, host patterns, partial revokes, default privileges); integration tests behind `//go:build integration` on docker PostgreSQL, CockroachDB, MySQL, MariaDB, TiDB, MongoDB; a test that logs in as the created user to prove the grant works and that revoke removes it.
- Canary: a seeded password and a seeded row value must not appear in history, core logs, the audit log, preview text or crash reports.
- Platform: CI builds the app on macOS, Windows and Linux; `flutter test` on all three; agent registration golden tests stay, and the exit run does it for real.
- Release workflow dry run on a test tag before `v1.0.0-rc.1`.
- Accessibility: `meetsGuideline` tests per main screen, both themes.

## Exit test (PR 14)
`make test-e2e-rbac` (docker PostgreSQL, MySQL, MariaDB, MongoDB):
1. List principals; the seeded app user and built-ins appear, built-ins locked.
2. Create user `rbac_e2e` with a password; preview shows `********`; apply.
3. Grant `SELECT` on `orders` (Mongo: `read` on the seeded database); log in as `rbac_e2e` and read; a write is refused by the server.
4. Revoke; the read now fails. Drop the user.
5. On a production-flagged connection, apply without confirmation returns `CONFIRMATION_REQUIRED`; with it, it applies.
6. Revoking a grant the session's own login depends on returns `SELF_LOCKOUT_CONFIRMATION_REQUIRED`.
7. Canary: the password appears nowhere in history, logs, audit or preview.

Release run, by hand, recorded in `docs/perf/iteration-19-release-run.md`:
1. Tag `v1.0.0-rc.1`; CI publishes all artifacts, the appcast and signed checksums.
2. Clean macOS 15 arm64 (and one Intel Mac or Rosetta-free x64 VM if available), Windows 11 x64, Ubuntu 24.04 x64: download, install, launch with no security block, connect to a docker PostgreSQL and run a query; time launch-to-result.
3. Enable the agent, schedule a job, log out and in, the job runs; a desktop notification shows on each OS.
4. Tag `v1.0.0-rc.2`; macOS and Windows update in app with the agent running; Linux shows the update notice.
5. Uninstall; no agent registration, process or `run/` socket remains (config and keychain entries stay, as documented).
6. On the macOS RC build: the It. 18 manual Claude Code (and Cursor, if available) MCP run.

## Measurements for `docs/perf/iteration-19.md`
S1 to S3 findings; idle app, core and agent memory, cold start and query-from-launch per OS from release builds; DuckDB RSS on Linux and Windows; RBAC list and grants timings; artifact sizes; update download size and install time.

## Risks
- **Certificates and accounts take time.** Windows signing identity validation can take days to weeks and needs the owner; the Windows half of PR 8 blocks on it. macOS no longer does (D2).
- **Flutter plugins on Windows and Linux.** The vendored `re_editor` and `material_ui` may have desktop gaps; S1 finds them before PR 6 is sized.
- **Updating a running agent.** Windows locks a running `queravued.exe`; the updater must stop the agent first and the agent must not restart from the old path mid-update. S3 proves the order.
- **Self-lockout and destructive RBAC changes.** A revoke or drop can lock the user, or others, out of a production database. Preview, production confirmation, self-lockout detection and no MCP access are the mitigations; there is no undo, and the docs say so.
- **Engine differences.** PostgreSQL 16 changed role membership grants (`ADMIN`, `INHERIT`, `SET` options); MySQL 8 and MariaDB roles differ; partial revokes are MySQL-only. Integration tests pin versions from `dev/docker-compose.yml`.
- **Linux keyring.** No Secret Service on headless or minimal desktops; the app refuses to store passwords rather than fall back to plaintext, which some users will hit.
- **Scope.** This is the largest iteration so far (three lanes, 15 PRs plus spikes). If time runs short, cut in this order: Linux in-app update notice, docs site polish, CockroachDB/TiDB read-only RBAC, Mongo custom-role editing.

## Open questions
- Q1. Homebrew cask, winget and Flathub listings for 1.0, or after? Recommend after 1.0, once the release workflow is stable.
- Q2. SQL Server and Oracle RBAC in 1.x? Recommend 1.x, driven by demand.
- Q3. Windows ARM64 and Linux ARM64 builds? Recommend 1.x; Go and Flutter support both, DuckDB cgo needs native runners.
- Q4. Beta update channel in addition to stable? Recommend yes in the appcast (two feeds), off by default.
