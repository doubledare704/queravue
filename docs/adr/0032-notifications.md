# ADR 0032 — Notifications

**Status:** Accepted · 2026-12-03

## Context
Run results must reach the user when the UI is closed, through the OS, a webhook or Slack, without leaking row data or credentials. Related: ADR 0003 (message redaction), 0018 (secret refs), 0024 §10, 0029, 0030.

## Decision

1. **Channels** are defined once, per user: `DESKTOP`, `WEBHOOK`, `SLACK`. Definitions (name, kind, non-secret options) are a JSON file; the URL, headers and signing secret are in the keychain under refs, and never come back from the API (`has_*` flags, as in ADR 0018).
2. **Rules per job:** (channel, events). Events: `FAILURE` (failed, timed out, interrupted), `SUCCESS`, `MISSED`; "always" is all three. New jobs get desktop on failure. A `FAILURE` rule sends at most one notification per (job, channel) per 15 minutes and reports how many it held back, so a failing every-minute job does not flood. `SUCCESS` is never rate limited.
3. **Who shows desktop notifications.** Core, always, so it works with the UI closed and does not double up with the UI (the UI only shows a status-bar badge). A `Notifier` interface with one implementation per OS, no new dependency: macOS `osascript` (`display notification`; spike S1 found it is delivered from a LaunchAgent but shows under the sender "Script Editor", not a generic one, until a signed helper exists, It. 19), Linux D-Bus `org.freedesktop.Notifications` through `godbus` (already in the graph), Windows a PowerShell toast. A notification is title (job name), the status and the duration; no actions.
4. **Webhook.** `POST` JSON, `schema: queravue.run.v1`, event name, job id, name and kind, run id, status, attempt, trigger (`cron`, `interval`, `once`, `catch_up`, `manual`), timestamps, duration, error **kind** and a fixed text for that kind, and a summary of counts (rows, bytes, output path **relative to its root**). The error message from the engine is included only when the channel has "include error message" on (default off), then redacted and cut at 300 characters. Never row data, credentials, absolute paths, connection strings or SQL text.
   - Optional signature: `X-Queravue-Signature: sha256=<hmac>` over `timestamp.body` with the channel secret, and `X-Queravue-Timestamp`.
   - `https` only, except loopback. Timeout 10 s, redirects not followed, response body read up to 4 KiB and dropped.
5. **Slack.** An incoming-webhook URL, `https` and host `hooks.slack.com`; a short text plus one block (job, status, duration, relative output). No bot tokens and no OAuth in this iteration.
6. **Delivery.** Each notification is a row in the `tasks.db` outbox with a delivery id (sent as `Idempotency-Key`). At-least-once: up to 5 attempts, 10 s doubling to 10 min, and 24 h expiry. 4xx is final except 408 and 429 (429 honours `Retry-After`). The outbox survives restarts and is capped at 1,000 rows. A failing channel never fails or delays the run; its delivery results show in the run detail. `TestChannel` sends a sample event.

## Deviations from the proposal
- Spike S1 amendment (osascript shows the sender "Script Editor") is in the Decision text above.
- Desktop notifications: only macOS was run for real; Linux D-Bus and the Windows PowerShell toast are built and unit-tested, not run on those systems.
- The exit test checks a signed webhook (HMAC over `timestamp.body`) to a loopback `http` receiver and that the body carries no row data. Slack was not sent to a real workspace.
