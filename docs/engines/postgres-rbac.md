# PostgreSQL users and roles (ADR 0043)

`postgres.Conn` implements `engine.UserManager` (capability `user_manager`) for PostgreSQL and CockroachDB.

## What it reads
- Principals: `pg_roles`, paged by role name. Built-in means `pg_*` or an oid below 16384 (CockroachDB: `admin`, `root`, `node`).
- Memberships: `pg_auth_members`. PostgreSQL 16 adds the `ADMIN`, `INHERIT` and `SET` options; older servers report only the admin option.
- Grants: explicit ACL entries (`aclexplode`) on tables, views, sequences, columns, schemas, the current database and routines, in one query. For a principal the query walks memberships that inherit (per-membership on 16+, `rolinherit` before) and sets `InheritedFrom` to the role holding the grant. Owner-implicit privileges and `PUBLIC` are not listed.
- Default privileges: `pg_default_acl`.
- CockroachDB: list, describe and grants (`SHOW GRANTS`, direct only). Every change returns `unsupported`.

## What it changes
Changes are structured (`engine.PrincipalChange`); core renders the SQL with the PostgreSQL dialect quoting. Privilege names are checked against a per-object allowlist because they are not quoted. `ApplyChange` runs the statements inside `sqlutil.RunTransaction`. Routine grants use the plain name, which works only when the name is not overloaded.

## Passwords
PostgreSQL utility statements cannot take bind parameters, so the password is rendered as an `E'...'` literal (backslash and quote doubled, correct under any `standard_conforming_strings`). The literal exists only in the executed step. The returned script shows `PASSWORD '********'`, `engine.Secret` never prints, and errors drop their cause and redact the password.

## Self-lockout
A change is flagged when it drops or removes a membership the session login reaches, sets the session login to `NOLOGIN`, a zero connection limit, an expired `VALID UNTIL`, no superuser or no inheritance, or revokes `CONNECT` from a role it reaches. The caller (PR 4) asks for confirmation.

## Preview fingerprint
`ChangePlan.Fingerprint` hashes the role rows, memberships and object ACL the change depends on. Apply recomputes it so PR 4 can answer `PREVIEW_STALE`.
