# Task notifications

Core sends the outcome of every job run to the channels named in the job's rules (ADR 0032). It does so with the UI closed.

## Code
- `core/internal/notify`: channel store, dispatcher (`Service.Emit`, bound as the scheduler's `RunSink`), outbox worker (`Service.Run`), senders.
- `core/internal/redact`: the message redactor the scheduler applies to every runner error and the webhook applies to the optional error message.
- `core/internal/api/task_channels.go`: `ListChannels`, `SaveChannel`, `DeleteChannel`, `TestChannel`.
- Outbox rows live in the `outbox` table of `tasks.db` (`tasks/outbox.go`).

## Storage
- `channels.json` in the config dir holds names, kinds and the `has_*` flags. URL, headers and signing secret are keychain entries `task-channel:<id>:url|headers|signing`.
- First start creates one `Desktop` channel. Deleting a channel removes its secrets, its queued deliveries and the job rules that point at it.
- Secret reads go through `secrets.WithDeadline`: on macOS the keychain read runs in the killable `security` child, a locked store makes the delivery retry instead of prompting.

## Delivery
- One outbox row per (notification, channel). Up to 5 attempts, 10 s doubling to 10 min, expiry after 24 h, at most 1,000 rows (finished rows go first). `Idempotency-Key` is the row's delivery id and stays the same across attempts.
- 2xx is delivered. 408, 429 and 5xx retry (429 waits at least `Retry-After`, at most 1 h). Any other status, including a redirect, is final. The response body is read up to 4 KiB and dropped.
- `FAILURE` is sent at most once per job and channel per 15 minutes; the next one that goes out carries `held_back`. Suppressed notifications show as `SUPPRESSED` in the run detail. The counter is in memory and starts again after a restart. `SUCCESS` and `MISSED` are never limited.
- Webhook and Slack URLs must be `https`; a webhook may use `http` for `localhost`, `127.0.0.0/8` and `::1`. Slack must be `https://hooks.slack.com/...`. The scheme and host are checked again at send time.

## Desktop
- macOS: `/usr/bin/osascript` with the text passed as argv items. The notification shows under the sender "Script Editor" until a signed helper exists (spike S1, iteration 19).
- Linux: `org.freedesktop.Notifications` over the session bus with `godbus`. A core without a session bus fails the delivery.
- Windows: a PowerShell toast; title and body travel in environment variables, never in the script.

## What never leaves core
Row data, SQL text, credentials, connection strings, absolute paths. The webhook body has the error kind and a fixed sentence; the engine message is added only on channels with "include error message", redacted and cut at 300 characters. `TestCanaryNeverLeavesCore` runs the real scheduler, dispatcher and outbox and checks run logs, the agent log, webhook, Slack and desktop text.
