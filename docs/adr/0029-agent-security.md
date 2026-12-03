# ADR 0029 — Agent security: transport, token, secrets without a UI

**Status:** Accepted · 2026-12-03

## Context
A core that keeps running with no UI lengthens the time credentials are reachable and must reach the keychain with no person present. Related: ADR 0001 (stack), 0011 (workspace path rules), 0018 (network paths), 0024 (import and export), 0028 (agent lifecycle).

## Decision

1. **Threat model.** Today the token lives only in the UI's and core's process environments, which other processes of the same user can generally read. The agent does not add a new class of attacker. It lengthens the window from "while the UI is open" to "while the user is logged in", and it keeps credential access alive without a person present. We say so in the ADR, and we add no listener that other users can reach.
2. **Run dir and token (D2).** `run/` is created 0700 in the state dir (`$XDG_RUNTIME_DIR/queravue` on Linux when set, else under the state dir). The socket stays 0600. A new random token (at least 128 bits) is written to `run/agent.token` (0600, atomic rename) at every agent start and is required on every request, as now. The UI reads it on each attach. A fixed or long-lived token is rejected.
3. **Windows (D3).** `AF_UNIX` in `%LocalAppData%\Queravue\run\` (the profile directory is user-only by default; the installer sets an explicit ACL on `run\`). No persistent loopback port. Spike S1 confirmed that both a Go gRPC server and a Dart client work over `AF_UNIX` on Windows (build 26100), so the loopback fallback is not needed. Older Windows builds were not tested.
4. **Peer check (Unix).** On accept, compare the peer uid (`SO_PEERCRED` on Linux, `LOCAL_PEERCRED` on macOS, through `x/sys/unix`) with the agent's uid. Defence in depth behind the 0600 socket.
5. **Secrets with no UI (D4).** All reads go through `internal/secrets` with a deadline (10 s). A timeout, a locked store or a missing provider is `SECRETS_LOCKED`, which is a typed run error, retryable, never a hang and never a prompt. Behaviour per OS, as measured by spike S1:
   - macOS: items made through `/usr/bin/security` are trusted by `security`, so any of our binaries reading through it does not prompt as long as the login keychain is unlocked. If the keychain is locked the read **blocks on a system dialog until the process is killed**. A deadline alone is not enough: the secret read must run in a child process (`security`) that the deadline kills, and the `SecurityAgent` dialog stays on screen after the kill. The timeout then gives `SECRETS_LOCKED`, and the dialog text tells the user which keychain to unlock.
   - Linux: Secret Service over the user's D-Bus (`systemd --user` provides the session bus). The login collection is unlocked by PAM at graphical login; with linger and no login it is locked or absent, which gives `SECRETS_LOCKED`. On a headless runner without a prompter the read fails in about 23 ms; on a desktop with a prompter it may block on a dialog (not verified), so the deadline stays.
   - Windows: Credential Manager is per user and available to a task running in the interactive logon session; it has no locked state.
   - No file vault, no passphrase held in memory, no copy of a secret into a job file. Rejected: a vault would need a passphrase after every reboot, which defeats an unattended nightly run.
6. **SSH.** Agent auth needs `SSH_AUTH_SOCK`. Spike S1 found it in a macOS LaunchAgent and in a `systemd --user` unit on the tested Ubuntu image, but not in a Windows logon task, which has none of `SSH_AUTH_SOCK`, `TMPDIR`, `DBUS_SESSION_BUS_ADDRESS` or `XDG_RUNTIME_DIR`. On Windows the agent uses the OpenSSH agent's named pipe (ADR 0018 §4), and no path of the agent is derived from environment variables. A missing agent socket is `SSH_AGENT_UNAVAILABLE`. An unknown or changed host key cannot be answered with no UI, so the run fails with `SSH_HOST_KEY_UNKNOWN` or `_CHANGED` (ADR 0018 §3; there is no ignore path). The job editor's "Run now" is the place to trust a host while the user is present.
7. **Output roots (D5).** The user approves directories (default `~/Queravue/exports`; the list is core settings, like workspace roots). A job's output or input is `root_id` plus a relative path or template. The ADR 0011 §4 rules apply: cleaned, `..` rejected, symlinks resolved and rejected when they leave the root, error `PATH_ESCAPES_ROOT`. Output is written to a temp file in the same directory and renamed, as the app does today. Core never opens a path that is not under an approved root.
8. **The agent adds no inbound network surface and no download of code.** Outbound traffic is the databases, SSH, and notification webhooks. Logging follows AGENTS.md: no credentials, DSNs, webhook URLs or row data.

## Not verified by spike S1
A real logon session (as opposed to a CI session), logged-out and lingering runs, a Linux desktop with a Secret Service prompter, a real locked login keychain (a separate keychain was used on purpose) and keychain lock on sleep. Findings are in `docs/agent-spike.md`.

## Deviations from the proposal
- §5 and §6 were amended after spike S1 (see above); the amendments stand.
- Tests use `QUERAVUE_SECRETS=memory`. The fail-closed path (`SECRETS_LOCKED`) is covered by core tests; the real locked login keychain, keychain lock on sleep, a real logon, lingering runs and a Linux Secret Service prompter stay unverified (list at the end of this ADR).
- The exit test (`make test-e2e-agent`) exercises the descriptor, token and peer check only through a normal attach.
