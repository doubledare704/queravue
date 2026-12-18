# MongoDB users and roles (ADR 0043)

`mongo.Conn` implements `engine.UserManager` (capability `user_manager`) for MongoDB, Amazon DocumentDB and Azure Cosmos DB for MongoDB. DocumentDB and Cosmos DB are read-only: `BuildChange` and `ApplyChange` return `unsupported`.

## Principal identity
- `PrincipalRef.Database` is the authentication database (for users) or definition database (for roles). `PrincipalRef.Name` is the user or role name. `PrincipalRef.Host` is always empty.
- Because MongoDB allows a user and a role to share the same `(database, name)`, `DescribePrincipal` and `ListGrants` check `usersInfo` first and fall back to `rolesInfo`.
- `BuiltIn` is `true` for roles where `isBuiltin` is `true` (`read`, `readWrite`, `dbAdmin`, `userAdmin`, `clusterAdmin`, `root`, `backup`, `restore`, ...). Built-in roles are listed and locked against edits (`engine.ErrBuiltIn`). Users are never built-in.
- `IsSessionLogin` is set from `connectionStatus` (`authInfo.authenticatedUsers`).
- Memberships come from the principal's `roles` array with `Admin = false`, `Inherit = nil`, and `Set = nil` (MongoDB has no membership options).

## User attributes
| Key | Format | Notes |
| --- | --- | --- |
| `mechanisms` | Comma-joined sorted names (`SCRAM-SHA-1,SCRAM-SHA-256`) | Accepted on `createUser` and `updateUser`. |
| `authentication_restrictions` | Compact JSON array of `{"clientSource":[...],"serverAddress":[...]}` | Pass `[]` on `updateUser` to clear restrictions. |
| `user_id` | UUID string | Read-only (from BSON binary UUID `userId`). |

`customData` and `credentials` are never exposed (`showCredentials: false` is always sent, and both keys are stripped before fingerprinting).

## Resource mapping
| MongoDB resource | `engine.GrantObject` |
| --- | --- |
| `{db: "app", collection: "orders"}` | `GrantCollection`, `["app", "orders"]` |
| `{db: "app", collection: ""}` | `GrantDatabase`, `["app"]` |
| `{db: "", collection: ""}` | `GrantDatabase`, `["*"]` |
| `{db: "", collection: "orders"}` | `GrantCollection`, `["*", "orders"]` |
| `{cluster: true}` | `GrantGlobal`, `[]` |
| `{anyResource: true}` | `GrantGlobal`, `["anyResource"]` |

`ListGrants` by object returns exact matches plus covering db-wide, collection-wildcard, all-database and `anyResource` grants. Each returned `Grant.Object` keeps the actual resource it was granted on, so covering grants are distinguishable from exact matches.

## Privileges only through roles
- MongoDB attaches privileges only to roles, never directly to users. `GrantPrivileges` and `RevokePrivileges` reject user grantees with a validation error explaining that privileges are granted through roles.
- Privilege action names are validated against an allowlist of MongoDB actions before any command is built or previewed.
- For a principal's grants, core walks the role graph breadth-first (depth cap 16, node cap 512, cycle-safe) using batched `rolesInfo` commands on `admin` (up to 100 role specs per call). Direct privileges of a role have `InheritedFrom = nil`; inherited privileges attribute `InheritedFrom` to the role that defines them. Unattributed entries reported in `inheritedPrivileges` (for example beyond the depth cap) fall back to `InheritedFrom = nil`.
- `DefaultPrivileges` always returns an empty slice.

## Pagination limits
MongoDB `usersInfo` (`{forAllDBs: true}`) and `rolesInfo` (`1` per database) do not support server-side `skip`, `limit`, `sort`, or name filtering. Core decodes each command reply incrementally into a bounded top-(size+1) heap (default and max page size 500) using a stable sort key and an opaque base64url page token. The server still returns the full command document per database in one reply.

## Changes and previews
Each `engine.PrincipalChange` maps to exactly one MongoDB command; user management commands are not transactional:
- Create: `createUser` / `createRole` on `Ref.Database` (`$external` users must omit a password).
- Alter: `updateUser` (`mechanisms`, `authentication_restrictions`). `updateRole` has no alterable attributes and returns a validation error.
- Drop: `dropUser` / `dropRole`.
- SetPassword: `updateUser` with `pwd`.
- SetMembership: `grantRolesToUser`, `revokeRolesFromUser`, `grantRolesToRole`, `revokeRolesFromRole`. `Admin = true` and non-nil `Inherit` / `Set` are rejected.
- GrantPrivileges / RevokePrivileges (roles only): `grantPrivilegesToRole` / `revokePrivilegesFromRole`. `GrantOption = true` is rejected.

`ChangePlan.Script` renders the command as deterministic mongosh text via `RelaxedEJSON` with fixed field order, for example:

```js
db.getSiblingDB("app").runCommand({"createUser":"rbac_e2e","pwd":"********","roles":[]})
```

`ChangePlan.Fingerprint` hashes the target principal's `usersInfo` or `rolesInfo` document (without `credentials` or `customData`). For `Grant`/`Revoke` it requests `showPrivileges: true` so privilege edits change the fingerprint; for `SetMembership` it also hashes the referenced role.

## Passwords and redaction
- `pwd` exists only in the BSON command document sent to `RunCommand`.
- `ChangePlan.Script` always shows `"********"`.
- Errors drop the driver cause chain, strip trailing `full response:` payloads, and redact secrets via `engine.Redact`.
- `mongo.Conn` installs neither a `CommandMonitor` nor a driver logger. `go.mongodb.org/mongo-driver/v2` also treats `createUser` and `updateUser` as security-sensitive: it omits them from monitoring events and disables wire compression for them.

## Self-lockout warnings
`BuildChange` emits `engine.WarnSelfLockout` when a change:
- drops a user in `authInfo.authenticatedUsers`,
- drops or revokes a role in `authInfo.authenticatedUserRoles` (transitively) that is named `userAdmin`, `userAdminAnyDatabase` or `root`, or that carries user-management privilege actions,
- changes the session user's own password (the current session stays valid, but reconnects need the new password),
- revokes `changeOwnPassword`, `grantRole`, or `revokeRole` from a role the session holds (transitively).

## DocumentDB and Cosmos DB limits
- Both variants are read-only (`BuildChange` and `ApplyChange` return `unsupported`).
- **Amazon DocumentDB / DocumentDB Local (`documentdb`):** Verified against DocumentDB Local `pg17-1.0.0` (`buildInfo` `7.0.0`):
  - `usersInfo` works when `showCredentials` is omitted (DocumentDB Local rejects `showCredentials: false` with `BadValue` code 2, so core sends `showCredentials: false` only on `mongodb`). `userId` is returned as a string (e.g. `"admin.queravue"`) instead of a BSON binary UUID.
  - `connectionStatus` (`showPrivileges: true`) works and populates `IsSessionLogin`.
  - `usersInfo` with `showPrivileges: true` returns `inheritedPrivileges`.
  - `rolesInfo` returns `CommandNotSupported` (code 115); core degrades gracefully by returning users without roles and attributing `inheritedPrivileges` with `InheritedFrom = nil` (including in `ListGrants` by object).
  - Amazon DocumentDB (AWS) was not tested (no AWS account used); see [documentdb.md](documentdb.md).
- **Azure Cosmos DB for MongoDB (`cosmosdb-mongo`):** RU accounts do not support `usersInfo`, `rolesInfo`, or `connectionStatus` over the wire (RBAC is managed through the Azure control plane). When the server rejects them, core returns a typed `unsupported` error rather than a raw driver error. vCore clusters share the DocumentDB engine. See [cosmosdb.md](cosmosdb.md).

## Integration testing
`dev/docker-compose.yml` starts `mongo` without `--auth`. `TestIntegrationRbacMongo` and `TestIntegrationRbacMongoPaging` therefore start a temporary `--auth` container from `MONGO_IMAGE` (default `mongo:8.0.34`) unless `MONGO_AUTH_URI` is set, and remove it in `t.Cleanup`. `TestIntegrationRbacDocumentDBReadOnly` runs when `QV_DOCDB_URI` is set (for example via `make test-docdb`).
