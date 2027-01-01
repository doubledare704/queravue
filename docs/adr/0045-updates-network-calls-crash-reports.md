# ADR 0045 — Updates, network calls and crash reports

**Status:** Proposed · 2026-12-16 · Owner signed off iteration 19 D5 to D7 (option a each) on 2026-12-16. The updater library is confirmed for macOS in S3, not yet for Windows. Plan: `docs/plans/iteration-19.md`. Related: ADR 0028 (agent lifecycle), 0044 (packaging), PRD §7.

## Context
The ROADMAP asks for auto-update, the PRD forbids telemetry by default, and an update must work while the background agent holds `queravued` open (Windows locks a running executable).

## Decision

1. **In-app updates (D5).** macOS uses Sparkle 2 and Windows WinSparkle, fed by an EdDSA-signed appcast attached to the GitHub Release. On Windows the updater stops the agent before swapping files. On macOS the bundle is swapped under the running agent and the new app restarts it, so jobs in progress are not cut off; updates install only after a click. A protocol mismatch between a new app and an old agent already makes the app restart it (ADR 0028), and so does an agent version that differs from the bundled core. Linux is check-only and links to the release page. S3 (macOS) chose a thin platform channel over the `auto_updater` plugin; Windows is still to confirm ([findings](../perf/iteration-19.md#s3--update-with-the-agent-running-macos)).
2. **When to check.** At most once a day, never on the start path. A beta channel is a second appcast feed, off by default: the asset of a rolling `beta-feed` release, replaced on every publish, because GitHub has no stable URL for the newest prerelease.
3. **Appcast key custody.** The EdDSA private key is a CI secret in the protected `release` environment; the public key is compiled into the app. Losing the key means shipping a new app by hand, so the owner keeps an offline backup.
4. **Network calls (D6).** The update check is the only call the app makes on its own; it sends the app version and OS only. The first launch asks once ("Check for updates daily? It sends only the app version and OS."), default Yes, changeable in Settings. No telemetry and no analytics.
5. **Crash reports (D7).** Local only. Core already recovers panics; the app and core write a crash report (stack, versions, OS, no SQL, no row data, passed through `internal/redact`) to the logs folder. The next launch offers "Copy report" or "Open a GitHub issue" with the report pre-filled. Queravue uploads nothing.
6. **No contract change.** There are no update or crash RPCs; both live in the app and the installers.

## Consequences
- The updater must prove in S3 that it stops the agent before swapping files and that the agent does not restart from the old path mid-update.
- Users who read the version ping as telemetry can turn it off in Settings or at the first prompt.
