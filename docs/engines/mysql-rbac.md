# MySQL, MariaDB and TiDB users and roles (ADR 0043)

`mysql.Conn` implements `engine.UserManager` (capability `user_manager`) for MySQL 8, MariaDB 10.6+ and TiDB. TiDB is read-only: list, describe and grants work, every change returns `unsupported`.

## Principals
- Source: `mysql.user` (on MariaDB 11 a view over `mysql.global_priv`), paged by `(User, Host)`, searched by user name (case-insensitive).
- A user is `user@host`. `PrincipalRef.Name` is the user, `PrincipalRef.Host` the host pattern. Hosts are required for users; a MariaDB role has an empty host; a MySQL role created without a host gets `'%'`.
- **Role heuristic, MySQL and TiDB:** roles are rows in `mysql.user`. An account is a role when it is the `FROM` side of a `mysql.role_edges` row, or when it is locked with an empty `authentication_string` (what `CREATE ROLE` writes, and no account that can log in has it). A role that nobody holds and that someone unlocked or gave a password shows as a user.
- **MariaDB:** `mysql.user.is_role = 'Y'`.
- Built-in (shown, locked against edits, `engine.ErrBuiltIn`): MySQL `mysql.sys`, `mysql.session`, `mysql.infoschema`; MariaDB `mariadb.sys` and `PUBLIC`. `root` is not built-in. TiDB has none.
- `IsSessionLogin` compares with `CURRENT_USER()`, the account the server matched, not `USER()`.
- Memberships: `mysql.role_edges` (`WITH_ADMIN_OPTION` is `Admin`) or MariaDB `mysql.roles_mapping` (`Admin_option`). `Inherit` and `Set` stay nil.

### Attributes
Keys are stable; a key is absent when the server does not store it (TiDB has no resource limits or `ssl_type`).

| Key | Value |
|---|---|
| `account_locked` | `true` or `false` (MariaDB: from `global_priv` JSON) |
| `password_expired` | `true` or `false` |
| `password_lifetime` | days, or `default` when unset (`0` means never) |
| `max_user_connections`, `max_connections_per_hour`, `max_queries_per_hour`, `max_updates_per_hour` | number, `0` is unlimited |
| `plugin` | authentication plugin, read-only |
| `require_ssl` | `true` when `ssl_type` is `ANY`, `X509` or `SPECIFIED` |
| `default_roles` | comma list, `role@host` on MySQL, role name on MariaDB, read-only |
| `partial_revokes` | MySQL only, present when the account has restrictions, read-only (below) |

`Alter` accepts `account_locked`, `password_expired` (only `true`; a new password clears it), `password_lifetime` (`default`, `never` or days), the four limits and `require_ssl`.

## Grants
Read from the grant tables, not by parsing `SHOW GRANTS`: global from `mysql.user` privilege columns plus `mysql.global_grants` (MySQL 8 dynamic privileges, TiDB), database from `mysql.db`, table from `mysql.tables_priv`, column from `mysql.columns_priv`, routine from `mysql.procs_priv` (not on TiDB). Proxy grants (`mysql.proxies_priv`) are skipped. MariaDB 10.5+ granular global privileges that live only in the `global_priv` access bitmask (for example `BINLOG ADMIN`) are not listed.

- `GrantOption` comes from `Grant_priv` or the `Grant` set member. The global level has one flag for all static privileges; dynamic privileges carry their own.
- A grant with only the grant option lists no privileges (table level) or `USAGE` (global).
- **Wildcards:** a database-level `Path` is the pattern text stored in `mysql.db`, for example `qv\_it\_%`. It is not expanded or unescaped. When writing, pass the pattern as MySQL expects it: `my\_db` for the literal name, `my_db` is a pattern.
- Effective grants: role edges are followed transitively (depth 16, 256 roles, cycle-safe), one query per level, and the grant tables are read once for all holders. Inherited entries carry `InheritedFrom`, the role that holds the privilege. Roles count whether or not they are active in a session.
- `DefaultPrivileges` returns an empty list: MySQL has none.

### Partial revokes
With `@@partial_revokes = ON` (MySQL 8), restrictions live in `mysql.user.User_attributes` under `Restrictions`. They are reported as the read-only attribute `partial_revokes`, for example `mysql(INSERT,UPDATE); pr(SELECT)`, and not as negative grants. This PR builds no partial-revoke DDL: `REVOKE ... ON db.*` runs as written, and the server decides whether it becomes a restriction.

## Changes
Core renders one statement per change with `sqldialect.MySQL` identifier quoting and string-literal quoting for accounts. Privilege names are checked against a per-variant allowlist (the list comes from the UI). `Inherit`/`Set` memberships are rejected. Routine grants look up whether the name is a procedure or a function in `information_schema.ROUTINES` and refuse a name that is both.

- Create: `CREATE USER ... IDENTIFIED BY ... [REQUIRE] [WITH limits] [PASSWORD EXPIRE] [ACCOUNT LOCK]`, `CREATE ROLE`.
- Alter: `ALTER USER`. Set password: `ALTER USER ... IDENTIFIED BY` on both MySQL and MariaDB.
- Drop: `DROP USER`, or `DROP ROLE` for a role.
- Grant/revoke: `GRANT priv[, ...] [(col)] ON db.tbl | db.* | *.* | PROCEDURE|FUNCTION db.r TO acct [WITH GRANT OPTION]`; `GRANT role TO acct [WITH ADMIN OPTION]`. `GRANT OPTION` is accepted as a privilege name in revokes only.

### Not transactional
Account statements commit implicitly, so there is no transaction and no rollback. Every change is one statement. If a change ever needs several, they run in order and stop at the first failure with an error naming the failed step and how many ran.

## Passwords
`IDENTIFIED BY` cannot take a bound parameter, so the literal is built in core for the executed statement only. Backslashes are doubled unless `@@sql_mode` has `NO_BACKSLASH_ESCAPES` (read on every plan); quotes are always doubled; NUL is refused. `ChangePlan.Script` shows `'********'`, errors drop the driver cause chain, and the password is removed from error text as typed and as the server echoes it after escaping.

## Self-lockout
A change is flagged (`WarnSelfLockout`) when it drops the session account or a role it holds, locks it, expires its password or puts a lifetime on it, removes a role it holds (granted, active or default) from it, or revokes from it or from a role it holds a global privilege, `GRANT OPTION`, `CREATE USER` or `ALL`.

## Preview fingerprint
`ChangePlan.Fingerprint` hashes the account rows, role edges and, for grants and revokes, the grant-table rows on the object. PR 4 recomputes it at apply time to answer `PREVIEW_STALE`.

## TiDB
List, describe and grants read `mysql.user`, `mysql.role_edges`, `mysql.default_roles`, `mysql.global_grants`, `mysql.db`, `mysql.tables_priv` and `mysql.columns_priv`. Missing on v8.5: `mysql.procs_priv` (no routine grants), the resource-limit and `ssl_type` columns. Roles use the same heuristic as MySQL. Changes return `unsupported`.

## MariaDB differences
Roles have no host. Role membership is `mysql.roles_mapping`, the default role is a column of `mysql.user`, and the lock and password lifetime come from `mysql.global_priv` JSON because the `mysql.user` view lacks them. Granular global privileges differ (see the allowlist).
