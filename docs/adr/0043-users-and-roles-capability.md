# ADR 0043 — Users and roles capability

**Status:** Accepted · 2026-12-17 · Owner signed off iteration 19 D10 (option a) on 2026-12-16. Plan: `docs/plans/iteration-19.md`. Related: ADR 0003 (engine interface), 0008 (SQL dialect layer), 0013 (DDL), 0042 (MCP access policy).

## Context
AGENTS.md rule 3 names `UserManager` as a planned capability, but no interface, proto or engine code exists. The ROADMAP asks for a users, roles and grants view and editor for PostgreSQL, MySQL and MongoDB. Changes are destructive and have no undo, and a revoke can lock the session's own login out.

## Decision

1. **Capability.** `engine.CapUserManager` (`user_manager`) is backed by the optional interface `engine.UserManager`: list principals, describe, list grants (by principal or object), build a change script, apply it. An engine declares the capability only when it implements the interface. In protocol 19 no engine declares it yet; PRs 1 to 3 add PostgreSQL, MySQL/MariaDB and MongoDB. The UI shows RBAC only when Hello reports `user_manager` for the connection's engine.
2. **Scope (D10).** PostgreSQL (CockroachDB read-only where its subset works), MySQL 8 and MariaDB 10.6+ (TiDB read-only), MongoDB (DocumentDB and Cosmos read-only). SQL Server, Oracle, ClickHouse, SQLite, DuckDB and Redis are not in 1.0.
3. **Structured changes.** `RbacService` (`proto/queravue/v1/rbac.proto`) takes a structured `RbacChange`, never SQL from the UI. Core builds statements through `sqldialect.For` and `ddlProfile`, and Mongo commands directly. Applying runs in one transaction where the engine allows it.
4. **Preview then apply.** `PreviewChange` returns the redacted script, warnings (production, self-lockout, built-in) and a preview token. `ApplyChange` takes the token and the same change; the token is bound to the change and to the server state it was built from, otherwise `PREVIEW_STALE`.
5. **Confirmations.** A production connection needs `confirmed` (`CONFIRMATION_REQUIRED` otherwise). A change that may lock out the session's own login or a role it depends on needs `confirmed_self_lockout` (`SELF_LOCKOUT_CONFIRMATION_REQUIRED`). Built-in principals refuse edits (`BUILT_IN`). Core enforces all three; the UI only reflects.
6. **Passwords.** A password travels only in the `password` fields of `CreatePrincipal` and `SetPassword`. It is bound as a parameter where the engine allows it; where it needs a literal (MySQL `IDENTIFIED BY`) core builds it and never returns it. Previews show `********`. History, logs, the audit log and crash reports never receive it; a canary test covers each.
7. **History.** Applied changes are recorded with source `rbac` and the redacted script. `history.proto` is unchanged.
8. **Never over MCP.** RBAC changes are not read-only, so the `readonly` policy keeps them out of MCP tools. No MCP tool wraps `RbacService`.
9. **Errors.** Typed in-band `RbacError` (`UNSUPPORTED`, `PERMISSION_DENIED` with the missing privilege as hint, `PREVIEW_STALE`, `CONFIRMATION_REQUIRED`, `SELF_LOCKOUT_CONFIRMATION_REQUIRED`, `BUILT_IN`), as for `MonitorError`.

## Consequences
- Protocol 19. `RbacService` is registered in PR 0 as a stub that returns `UNSUPPORTED`, so the app can build against fakes before the engines land.
- There is no undo; the user docs say so.
- Per-engine notes (PostgreSQL 16 membership options, MySQL host patterns and partial revokes, Mongo custom roles) go to `docs/engines/` with PRs 1 to 3.
