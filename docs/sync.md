# Real-time sync

One-way, continuous replication from a source to a target: PostgreSQL logical replication to PostgreSQL, and MongoDB change streams to MongoDB. Nothing else is supported as a source or target; mixed engines are refused ("sync requires two PostgreSQL or two MongoDB connections").

Decisions: [ADR 0036](adr/0036-real-time-sync.md), [plan](plans/iteration-16.md). Spike findings: [compare spike](compare-spike.md). Lost history and the rollover tests: [data sync](engines/data-sync.md#continuous-sync-lost-history). Measurements: [Iteration 16](perf/iteration-16.md). The one-off row reconciliation that sync can use for its initial copy is described in [compare](compare.md).

## How it runs

A sync is a `SYNC` job. It is continuous: no run timeout, restarted with backoff and no attempt cap after a failure, and it ends only on pause, delete, `NEEDS_ATTENTION` or a failure that cannot be retried. It runs in whichever process holds the scheduler: the background agent when installed, otherwise the app's own core, so it replicates only while that process is up. It opens its own connections to both sides.

Job settings (Job editor, "Sync" section): source and target connection (distinct, both PostgreSQL or both MongoDB), 1 to 200 table or collection pairs with column mapping and ignored columns on each side, initial copy mode, "Pause when the source retains more than (MiB)", and "Replay deletes and truncates on the target". The capabilities `sync_pg` and `sync_mongo` gate the feature in the app.

Task manager status panel (live, one update per second): state (Checking, Copying, Streaming, Paused, Needs attention), copy progress, rate in changes per second, lag in seconds from source commit to target commit, retained WAL, time of the last checkpoint, "Target has extra rows" with the count of skipped deletes, the last error, and **Drop slot…**. Retained WAL is 0 for MongoDB.

## Preflight

Run it in the job editor before saving. It changes nothing on either server and lists what it will create on the source. Each check is OK, a warning or a failure with a fix; "Accept the failures and continue" lets a failed preflight through, and the job then may not start. If the sync changes after a preflight, the editor says "Run it again".

**PostgreSQL** checks:

| Check | Fails or warns when |
|---|---|
| `replication_connection` | the replication protocol cannot be opened; a pooler (PgBouncer, RDS Proxy, Supavisor, Neon `-pooler`) gets a provider-specific fix |
| `wal_level` | not `logical`; fix text for RDS (`rds.logical_replication` and reboot), Cloud SQL, Azure, Neon and self-hosted |
| `replication_role` | the role lacks `REPLICATION` (or `rds_replication`, or superuser) |
| `replication_slots` | no free slots (`max_replication_slots`) |
| `max_wal_senders` | no free senders |
| `max_slot_wal_keep_size` | warning when unlimited or unreadable: an idle slot can fill the source disk while Queravue is stopped. Saving the job then needs "Let the slot keep unlimited WAL on the source" (`allow_unbounded_wal`); a new slot is not created without it (`NEEDS_ATTENTION`, `unbounded_wal`) |
| `publication_privilege` | the role lacks `CREATE` on the database |
| `replica_identity:<table>` | the table is missing, or has `REPLICA IDENTITY DEFAULT` without a primary key, or `NOTHING`; `FULL` and index identities pass |
| `mapping` | a pair fails the mapping rules: key columns, unmapped columns (a column on one side only must be mapped or ignored), target-only `NOT NULL` columns without a default |
| `foreign_keys` | the target's foreign-key order cannot be resolved (a cycle needs `DEFERRABLE` constraints) |
| `target_set_null:<table>`, `target_triggers:<table>` | warnings: target `SET NULL` actions and user triggers can change synced rows without the stream knowing |

Queravue never changes roles, parameter groups or server settings itself. "On the source this will create" lists a publication and a logical replication slot, both named `queravue_<job id>`.

**MongoDB** checks: `replica_set` (change streams need one), a warning that `find` and `changeStream` privileges are needed, and, when Reconcile with replay deletes is chosen, `reconcile_version` (MongoDB 6.0 or later on the source).

## Initial copy

| Mode | Does |
|---|---|
| Copy all rows | Copies every row; PostgreSQL reads under the slot's exported snapshot, then streaming starts at the slot's consistent point, so nothing is lost or applied twice |
| Reconcile with a diff | For a target that already has rows: stages the snapshot and makes the target match it; target-only rows are deleted only when replay deletes is on |
| Skip | No copy; the target is assumed to match |

PostgreSQL copies tables in the target's foreign-key order. Target sequences are moved past the copied ids after the copy and when the job stops. MongoDB records the change-stream resume token before copying and follows the stream from it.

## Streaming and the apply rules

- Changes are applied in source commit order, in batches of up to 1,000 changes or 250 ms, and never reordered across tables.
- Apply is idempotent by key: insert is an upsert, update is by key, delete is by key.
- The checkpoint (an LSN, or a resume token) is stored after the target commit that completes a source transaction and is acknowledged to the source after that. A crash replays from the last checkpoint, which is safe because of the idempotent apply. A source transaction is applied in batches but the checkpoint moves only at its commit.
- **Replay deletes and truncates** (off by default) is one switch for row deletes, `TRUNCATE` and the deletes of a reconcile. Off: they are skipped and counted, and the panel shows "Target has extra rows". If an extra row then blocks a later insert on a unique column, the job stops in `NEEDS_ATTENTION` ("turn on replay deletes, or run a data diff with deletes"); the sync never removes the extra row itself.
- Unchanged TOAST columns are left alone on update; if the target row is missing and those columns are absent, the row is fetched from the source by key.
- DDL is never mirrored. A PostgreSQL relation that no longer matches the mapping, or a MongoDB drop, rename, `dropDatabase` or invalidate event, stops the job in `NEEDS_ATTENTION` with "source schema changed; run a schema diff and re-copy".
- MongoDB streams use `fullDocument: updateLookup`; an update whose document is already gone is skipped because its delete follows.

## Slot ownership and hygiene

An idle slot makes the source keep WAL until its disk fills. This is the most dangerous failure of the feature, so:

- **Ownership.** Core records the slot before creating it (`sync_slots` in `tasks.db`); a slot belongs to one job and one source connection.
- **Threshold.** The guard samples retained WAL once a second and compares it with the job's limit, 1 GiB when unset. Above it the job stops in `NEEDS_ATTENTION` ("retained WAL exceeded the limit; drop the slot and re-copy"), is disabled and the job's failure notification goes out. The same limit applies during the initial copy. The guard runs only while the hosting process runs, which is why preflight also warns about a missing `max_slot_wal_keep_size`.
- **Lag.** If the oldest change waiting on the target is older than the job's lag limit (default 30 minutes, from 1 minute to 24 hours; changing it keeps the checkpoint) the job stops in `NEEDS_ATTENTION` ("target lag exceeded the limit; check the target and resume sync") and keeps its checkpoint.
- **Disabled jobs** keep their slot; it still holds WAL until you drop it or delete the job. The status panel shows that WAL ("Slot holds 3.0 GiB of WAL on the source, read …"), read from the source at most every 30 seconds with a 3-second timeout; when the source cannot be read it shows Unknown, never 0. The job list marks such a job with a slot icon.
- **Reminders.** Every 5 minutes core reads the slots of disabled jobs. Above the job's limit it sends a failure notification ("slot still holds WAL") the first time, then again each time the slot has grown by another limit or a day has passed, never more than once an hour. The guard's own stop counts as the first notice. Editing the job starts the reminders over.
- **Delete.** Deleting a job drops its slot and publication first, after a confirmation that says so. If the source cannot be reached the app asks "Delete anyway?"; the job is then deleted, the slot is recorded as an orphan and a warning is logged, and the slot stays on the source until you drop it there.
- **Orphans.** Preflight lists slots and publications named `queravue_*` that no job owns, with retained size, and the slots recorded by earlier deletes that could not reach the source. **Drop…** next to each one (or `DropOrphan` with `confirmed`) drops the slot and publication: the first call only reports the state, the confirmed call drops them, and on a source flagged production a second confirmation (`production_confirmed`) is needed. Only `queravue_*` names that no job here owns are accepted, and a slot that is in use (another Queravue streaming from it, for example) is refused with CONFLICT. Each response carries a `source_revision`; a confirmation sent for another revision (the connection was edited in between) is refused with CONFLICT and nothing is dropped. Only what the inspection found is dropped, and the slot only in the connected database. When the source holds nothing under the name the response says `missing` and the record stays, since the connection may now point at another server; `forget_missing` with the revision removes the record without touching the source. Anything else needs SQL on the source (`pg_drop_replication_slot`, `DROP PUBLICATION`).
- **Drop slot…** (status panel, or `DropSlot` with `confirmed`): the first call only reports the state. After confirmation core pauses the job, disables it, drops the slot and publication on the source and resets its checkpoint, so the next start copies again. If core cannot confirm the removal it says so ("Retry cleanup or delete the job anyway"); the job is already disabled by then.

## Lag, thresholds and measured numbers

| Setting | Value |
|---|---|
| Retained WAL limit | job setting, default 1 GiB |
| Lag limit | job setting, default 30 minutes, 1 minute to 24 hours; the editor takes minutes or `m:ss` |
| Batch | 1,000 changes or 250 ms |
| Source transaction buffer | Raw messages, in memory up to 4 MiB, then a temporary file; 4 GiB per transaction, a larger one stops the job in `NEEDS_ATTENTION` ("sync mapping or transaction requires attention; run preflight") |

From [Iteration 16 performance](perf/iteration-16.md), PostgreSQL to PostgreSQL on a laptop: 5,000 changes/s sustained with p95 lag 145 ms; 1,000 changes/s for 10 minutes with p95 lag 271 ms; core RSS +7 to +9 MiB while streaming in 1,000-change transactions; retained WAL about 141 bytes per change while the target is paused (8 to 9 MiB per minute at 1,000 changes/s). A single 200,000-change source transaction (about 320-byte rows) is spilled to a temporary file and applied in 1,000-change chunks: RSS +31.3 MiB (three runs), the target hash matches, and the checkpoint moves only at the source commit. Before the spill the same transaction with narrow rows raised RSS by 269 to 311 MiB. A crash can leave a `queravue-sync-tx-*.spill` file in the system temporary directory.

## Recovery and re-copy

| State | Cause | Do |
|---|---|---|
| `NEEDS_ATTENTION`, `recopy_required` | MongoDB resume token rolled off the oplog, or a PostgreSQL slot is missing or invalidated (`wal_status=lost`), or the mapping changed since the checkpoint | **Drop slot…**, then choose Reconcile with replay deletes on if the target must match exactly, then enable the job. Message: "checkpoint unavailable or sync mapping changed; re-copy required" |
| `NEEDS_ATTENTION`, `schema_drift` | DDL on the source, or a Mongo drop or rename | Run a schema diff, apply it to the target, then re-copy as above |
| `NEEDS_ATTENTION`, `retained_wal_limit` | retained WAL threshold above | Fix the target or source, then drop the slot and re-copy; raise the limit only if the source disk fits it |
| `NEEDS_ATTENTION`, `lag_limit` | the oldest change waiting on the target passed the lag limit | Fix what blocks the target (a lock, a full disk, an unreachable server), or raise the job's lag limit, then enable the job: it resumes from its checkpoint while the slot is valid. Re-copy only if the job then reports `recopy_required` |
| `NEEDS_ATTENTION`, `unique_violation_replay_off` | a skipped delete left a row whose unique value the source reused | Turn on replay deletes, or run a data diff with deletes |
| `NEEDS_ATTENTION`, no reason code | source transaction over 4 GiB, or a mapping that no longer validates; message "sync mapping or transaction requires attention; run preflight" | Run preflight; for a transaction over 4 GiB, re-copy after the bulk write completes |
| `NEEDS_ATTENTION` after an interrupted PostgreSQL initial copy with replay deletes on | the copy was cut part-way | Drop the slot and re-copy in Reconcile mode |
| Failure with a retryable cause (network, tunnel lost, timeout, server error, locked keychain) | transient | Retried with backoff; resumes from the checkpoint |

A killed agent needs no action: restart it and the job resumes from its checkpoint (`make test-e2e-sync` does exactly this at 20,000 of 50,000 changes).

## Production and confirmation

Saving or enabling any SYNC job needs confirmation, production or not: the dialog says it will create and retain a publication and slot (or open a change stream) and apply changes to the target. The confirmation is pinned to the job's settings; changing them asks again, and a job whose pin does not match refuses to run ("confirm the sync preflight and save or enable the job again"). Secrets, tunnels and TLS follow the other jobs. Row values never reach logs, notifications or errors.

## Verification and limits

- **End to end:** `make test-e2e-sync` ([dev/e2e/README.md](https://github.com/doubledare704/queravue/blob/main/dev/e2e/README.md)) runs PostgreSQL and MongoDB sync jobs on an isolated agent: initial copy, 50,000 mixed changes (update, insert, delete, truncate) with replay on, `kill -9` of the agent at 20,000 changes, restart, equal hashes, retained WAL under 64 MiB, no duplicate keys, and the slot and publication gone after the job is deleted. It runs the two engines one after the other, only on macOS, and needs `make db-postgres-logical-up` (the `postgres-logical` compose service with `wal_level=logical`, port 5434).
- **Lost-history tests** are in [data sync](engines/data-sync.md#continuous-sync-lost-history): the Mongo oplog rollover test and the PostgreSQL dropped-slot and `wal_status=lost` recovery test each start their own disposable server (Docker) and run in CI.
- **SSH tunnels (run locally):** `go test -tags integration ./internal/synctunnel/` (in `core/`) starts its own compose project (`dev/docker-compose.sync-tunnel.yml`: two PostgreSQL 17 servers, a single-node MongoDB 7 replica set and the `ssh-bastion` image, random host ports, `docker compose down -v` on test end, SIGINT and SIGTERM). Both saved connections reach their server only through the bastion (the hostnames `pg-src` and `mongo` resolve only there). PostgreSQL: the replication-protocol connection, slot and publication creation, the initial copy snapshot, 300 streamed inserts plus updates and deletes (equal md5 hashes) and the slot and publication gone after the job is deleted all work through the tunnel. MongoDB: the change stream works through the tunnel when the replica set advertises a member name the bastion can resolve (`mongo:27017` here); the driver dials every member through the tunnel. Not tested: a replica set that advertises a name only its own network resolves, a jump host, key or agent auth, TLS plus tunnel, and a tunnel that drops mid-stream. `pg_hba.conf` must allow `replication` from the bastion's address (the test uses `host replication all all scram-sha-256`).
- **Managed-service preflight (unit tests only):** `internal/engine/postgres/logical/preflight_provider_test.go` feeds simulated server answers (hostnames, `wal_level`, role membership, probe results for `rds.logical_replication` and `cloudsql.logical_decoding`, pooler error text) for RDS, Cloud SQL, Azure, Neon, Supabase and self-hosted and asserts the exact fix text and blocking versus warning status. No managed service was contacted. See the checklist below for what a person with an account still has to verify.
- **Not covered:** MySQL binlog, SQL Server, Oracle and other sources; row filters; mirroring DDL; the e2e and perf runs use docker PostgreSQL and MongoDB only; no run against a real RDS, Cloud SQL, Azure, Neon or Supabase server, so the fix texts are unverified against those services' current consoles.

## Managed services: manual checklist (NOT run by us)

Nobody on the project has run these. Someone with an account should do them against a scratch instance (never a production one), compare the result with the preflight, and file differences as bugs. The preflight reads `wal_level`, role privileges, slots, WAL senders, the publication privilege and replica identities; it never changes a parameter group.

| Provider | Detection | Verify by hand |
|---|---|---|
| **Amazon RDS / Aurora** | host contains `.rds.amazonaws.com`, or the `rds_replication` role or `rds.logical_replication` setting exists | With `rds.logical_replication = 0` the `wal_level` check must fail with the parameter-group fix; after setting it to 1 and rebooting it must pass. A user without `rds_replication` must fail `replication_role` with `GRANT rds_replication TO <user>`; after the grant it passes. An RDS Proxy endpoint must fail `replication_connection` with the "direct endpoint" fix. Check `max_slot_wal_keep_size` default and that Aurora's parameter group name matches the text. |
| **Google Cloud SQL** | the `cloudsql.logical_decoding` setting exists (no hostname rule) | Without the flag the `wal_level` check must fail with the `cloudsql.logical_decoding = on` fix; after enabling it and restarting it passes. Confirm the connecting user can get `REPLICATION` (`ALTER ROLE ... WITH REPLICATION`, since Cloud SQL has no superuser) and that the Cloud SQL Auth Proxy does not change the verdict. |
| **Azure Database for PostgreSQL** | host contains `.database.azure.com` | The preflight prints `azure.replication_support = LOGICAL`, the Single Server name. Flexible Server uses `wal_level = logical` (and `azure.extensions` for extensions); check which text a Flexible Server needs and fix the message if it differs. Confirm `REPLICATION` can be granted to the admin user and that a PgBouncer-enabled port fails `replication_connection`. |
| **Neon** | host contains `.neon.tech` | With logical replication off the check must fail with the Settings > Logical Replication fix; on, it passes. The `-pooler` hostname must fail `replication_connection` with the direct-endpoint fix. Check the slot name rules and that a suspended compute resumes before the first check. |
| **Supabase** | host contains `.supabase.co` or `.supabase.com` | `wal_level` is already `logical`, so confirm that and that `replication_role` passes for the `postgres` user. The Supavisor pooler host must fail `replication_connection` with the direct-host fix. Known text gap: a failing `wal_level` on Supabase gets the generic `ALTER SYSTEM` fix, which Supabase does not allow. |

For each: run the preflight, start a job, make a few hundred changes, compare hashes, delete the job and confirm the slot and publication are gone.
