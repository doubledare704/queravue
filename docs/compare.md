# Compare: schema diff, data diff, sync script, drift jobs, plan compare

Decisions: [ADR 0034](adr/0034-schema-diff-and-migration.md) (schema), [ADR 0035](adr/0035-data-diff-and-sync-plan.md) (data), [plan](plans/iteration-16.md). Row-level apply details: [data sync](engines/data-sync.md). Continuous replication is a different feature: [sync](sync.md). Measurements: [Iteration 16](perf/iteration-16.md). Spike findings behind the canonical value rules: [compare spike](compare-spike.md).

Everything runs in core behind `CompareService`; the app only drives it. The app shows the Schema and Data tabs when `Hello` reports `compare_schema` and `compare_data`.

## Using it

- **Open:** palette "Compare schemas…", "Compare with…" on a connection, a schema in the tree, or an open diagram. The first side picked becomes the source, later picks replace the target.
- **Direction:** the source holds the wanted state and the target is the side that changes. "Swap compare sides" exchanges them. Only source to target is built; a reverse request is refused with "swap the sides and run the diff again".
- Palette actions: Run comparison, Select all listed changes, Preview migration, Apply migration…, Start data diff, Cancel data diff, Next and Previous data difference, Toggle diff row selection, Preview sync script, Apply data sync…, Schedule this compare…. Each has a palette entry; the ids are in `app/lib/features/compare/application/compare_actions.dart`.

## Schema diff and migration

**Which engines.** PostgreSQL and CockroachDB, MySQL, MariaDB and TiDB, SQL Server and SQLite are read through bulk catalog queries (a fixed number of queries per side, 8 for PostgreSQL at 50 and at 500 tables). MongoDB is read through its collection, index and validator managers. Both sides must be the same family: `postgres` (PostgreSQL, CockroachDB), `mysql` (MySQL, MariaDB, TiDB), `mssql`, `sqlite`, `mongo`. Two families produce one `UNSUPPORTED` change with the reason, and a COMPARE job refuses them at save. Oracle, ClickHouse, DuckDB and Redis have no schema compare ("cannot be schema-compared yet").

**What is compared.**

- Tables: columns (type, nullability, default, identity, collation), primary and unique keys, check constraints, foreign keys, secondary indexes. The options can leave out indexes and constraints, or narrow to named tables.
- MongoDB: collections, indexes (by key and options) and `$jsonSchema` validators (level and action included).
- Equality is semantic where the server rewrites what you typed (defaults, `varchar` spellings); each dialect has a `Normalize` step covered by round-trip tests.

**What is not compared.** The result lists counts so silence is never read as equality.

- Views: only their names. A view on one side only is listed as "not migrated". Definitions are not compared and no view DDL is generated.
- Counted but not compared: triggers, routines and generated columns on every SQL family; materialized views and partitions on PostgreSQL; check constraints on SQLite; time-series collections and validators the diff cannot express on MongoDB (`validators`).
- Sequences, grants, extensions and anything else are neither compared nor counted.
- No rename detection. A renamed column is a drop plus an add. When a table drops one column and adds another with the same normalised type (compared exactly, so MySQL `ENUM` and `SET` labels keep their case) at the same position, both changes carry `possible_rename_with` (the id of the other) and the app shows a "Possible rename" badge on each. The hint never adds a `RENAME`: the two stay separate changes, selecting only the add keeps the old column and its values, and selecting the drop discards them. The detail panel says which of the two is selected.

**Risk grades.** Each change is `SAFE`, `DESTRUCTIVE` (drops data or structure), `LOSSY` (narrows a type) or `UNSUPPORTED` (cannot be migrated; the reason is shown). Selecting a subset pulls in what it depends on (a foreign key needs its table) and says so.

**Migration.** The chosen changes become `SchemaChange` steps given to the DDL builder, so the preview equals what runs. Order: foreign key drops, drops, alters, creates, foreign key adds. The result says whether the script is transactional; MySQL family servers commit DDL implicitly, so a failure part-way leaves a partial run and the response reports how many statements ran. On SQLite columns that cannot be altered are rebuilt ([ADR 0014](adr/0014-sqlite-column-alter-by-rebuild.md)). MongoDB migrations are shell text applied through the index and validation managers. Time-series collections are counted as unsupported and capped collections are graded `UNSUPPORTED`.

**Apply.** Before running, core re-reads the target and refuses with `CONFLICT` ("the target changed since the diff") if its changes no longer equal the diff. It then asks for:

- **an acknowledgement** of each selected change that would break a view (dependencies come from `pg_depend`, `VIEW_COLUMN_USAGE` and `sys.sql_expression_dependencies`; MySQL family and SQLite match view text best-effort and say "may break"). `confirmed` does not replace it, and the view is never dropped or recreated;
- **confirmation** (`confirmed=true`) when any selected change is `DESTRUCTIVE` or `LOSSY` (or, with none graded, a statement is marked destructive), or when the target connection is flagged production, even for safe changes.

After a successful apply the app diffs again; zero changes is the proof. History records the statements, and cached schema trees of the target are invalidated.

## Data diff

**Which engines.** Any two SQL engines with row access, or two document stores (MongoDB). A SQL side and a document side are refused (`UNSUPPORTED`). Pair up to 200 tables or collections per run.

**Pairs.** `ProposeTablePairs` matches equal names first, then names that differ only in case when unambiguous, maps case-only column names, and takes the key from the primary key or a non-null unique key. It proposes a pair only if the diff would accept it; the rest come back as refusals prefixed with the table. MongoDB collections match by exact name with `_id` as the key; views are skipped. More than 200 matches: the first 200 are proposed and the rest named in a refusal.

A pair carries key columns, a column mapping, ignored columns on each side, and an absolute numeric tolerance per column. The result says "equal on N of M columns" and names the ignored ones.

**How rows are compared.** Each cell becomes canonical bytes (integers as decimal text, decimals without trailing zeros, floats by IEEE bits unless a tolerance is set, booleans 0/1, text as exact UTF-8, timestamps as UTC cut to the pair's common precision, UUIDs as 16 bytes, JSON with sorted keys; NULL differs from empty string). A row is a key plus a hash of its compared columns. Both sides are read in key order by keyset pagination, never `OFFSET`, into an on-disk SQLite file under the state dir, and a SQL join yields only-source, only-target, changed and same counts. Memory stays bounded by batch size, disk by the cap (2 GiB by default, `disk_cap_bytes` per run). A run that would pass the cap stops with `TOO_LARGE`. Up to 32 diffs stay open at once (the oldest is closed beyond that), and diff files are swept at start.

The diff reads a live database, so it is a snapshot "as read" at one time. The re-diff after an apply is the proof, not the first counts.

**Refusals and what they mean.** Errors come back in-band with a kind and a hint:

| Kind | When |
|---|---|
| `KEY_MISSING` | No primary key or non-null unique key on the source, a key column that is not mapped, or mapped columns that are not a key on the target. Mongo: a document without `_id`. |
| `UNMAPPED_COLUMNS` | A column exists on one side only and is neither mapped nor ignored. Map the column or list it under the ignored columns of its own side in the pair editor (it also edits keys and tolerances). |
| `TYPES_NOT_COMPARABLE` | Two columns whose kinds cannot meet, a float key column, or a key rule below. Raised before any row is read. |
| `TOO_LARGE` | The diff file would pass its disk cap. |
| `UNSUPPORTED` | An engine that cannot do it, for example ClickHouse sync. |
| `INVALID` | Bad request, a connection that cannot be opened, or a read failure. Driver text is not passed on, because it can quote key values. |
| `CONFIRMATION_REQUIRED`, `CONFLICT` | Apply guards, below. |
| `PREFLIGHT_FAILED` | Sync preflight, see [sync](sync.md). |

**Cross-engine rules.** Different engines can be compared with integer keys only. Text, UUID and binary keys across engines are refused as `TYPES_NOT_COMPARABLE`, because engines order and collate them differently (SQL Server orders `uniqueidentifier` its own way; MySQL and SQL Server match text keys case-insensitively with trailing spaces ignored). On one engine, text keys rely on both databases using the same collation. A MongoDB collection needs one `_id` type, because range reads only match the same BSON type. `CHAR(n)` is right-trimmed on both sides, -0 folds to 0, and NaN has no counterpart in MySQL, SQL Server or SQLite (a warning on the pair).

**Reading the result.** Counts per pair stream while the run progresses and can be cancelled; cancelling leaves no file. `ListDiffRows` pages the differing keys (filter by kind, key search) into a virtualized list. `GetRowPairs` fetches the aligned source and target rows of a page on demand into a bounded cache; values are never written to the diff file, logs or history.

## Sync script and apply

The plan comes from a selection (all, a kind, or checked rows) and a direction. Inserts, updates (changed columns only) and deletes are ordered by the target's foreign keys: parents first for inserts, children first for deletes. A cycle is a warning, run in a deferred transaction where the engine can defer constraints.

- **Preview.** `BuildSyncScript` renders SQL (shell text for MongoDB) labelled "Values as read at HH:MM", for review and export.
- **Apply.** `ApplySync` runs parameterised statements in transactions of 1,000 rows. It re-reads both sides by key first: an updated or deleted row whose hash no longer matches the diff is skipped, counted and listed as `CONFLICT`, never overwritten. Committed keys are remembered, so a failed run resumes without repeating them. `dry_run` returns counts only. Direction can be reversed.
- **Guards.** Deletes need `include_deletes=true`, and a delete (or any write to a production-flagged target) needs `confirmed=true`; otherwise the call returns `CONFIRMATION_REQUIRED`.
- **Engines.** Insert, update, delete and upsert builders exist for PostgreSQL, SQLite, MySQL family, SQL Server, Oracle and DuckDB; ClickHouse is compare-only. Identity, generated column and sequence handling and the list of verified engines are in [data sync](engines/data-sync.md); Oracle, DuckDB and CockroachDB sync are not verified against live servers.
- **History.** Statement counts only, as `APPLY SYNC ins=… upd=… del=… conflicts=…`.

## COMPARE drift jobs

"Schedule this compare…" prefills a `COMPARE` job from the open comparison. The job runs on the scheduler like other jobs (so it runs in the agent when installed) and is read-only:

- Settings: source and target connection and database, schema, data or both, up to 200 table pairs, a drift threshold and "notify on drift".
- Schema compare needs the same family on both sides; data compare needs two SQL connections or two document stores. A job cannot compare a connection and database with itself, nor a table with itself.
- The run's result is a count of differences: schema changes plus differing rows. It notifies only when notify is on and the total is above the threshold; at or below it the notification is suppressed.
- The run log holds counts by kind and risk and per-pair row counts. It never holds row values (canary test in [Iteration 16 e2e](https://github.com/doubledare704/queravue/blob/main/dev/e2e/README.md)).
- A COMPARE job writes nothing, so saving it asks for no production confirmation. A production-flagged side is scanned at 20,000 rows per second and, on PostgreSQL and MySQL, in a read-only transaction.

## Production behaviour

| Action | Production-flagged connection |
|---|---|
| Schema apply (target) | Confirmation required, also for safe changes |
| Data diff (either side) | Reads in `BEGIN READ ONLY` (PostgreSQL) or `START TRANSACTION READ ONLY` (MySQL family), throttled to 20,000 rows per second per side unless the request sets a rate; other engines rely on `SELECT` being read-only |
| Data sync apply (target) | Confirmation required |
| COMPARE job | Throttled and read-only as above; no confirmation |
| SYNC job | See [sync](sync.md#production-and-confirmation) |

`make test-e2e-compare` checks the first and third rows: with the target flagged production, apply without confirmation is refused for PostgreSQL and MongoDB and the target is verified unchanged.

## Plan compare

Not part of the Compare tab. "Compare with another plan…" in the plan viewer (it saves an unsaved plan first) and the palette command "Compare plans…" open two saved `*.plan.json` files side by side. The alignment runs in the app, in Dart. Plans of different engines are refused with the reason. Matching rules, deltas and keys are in [explain](explain.md#plan-files).

## What is verified

- **Go tests:** schema apply-then-re-diff against PostgreSQL, MySQL, MariaDB and SQL Server and MongoDB (docker, `integration` tag), SQLite in unit tests; data diff exact counts per engine, PostgreSQL to MySQL with an integer key, text-key refusal, unmapped columns, production read-only; data sync round trips and an independent hash oracle for SQL and MongoDB; a PostgreSQL COMPARE job.
- **End to end:** `make test-e2e-compare` drives the real app through schema diff, migration, data diff 500 / 300 / 700 and sync with deletes on PostgreSQL and MongoDB, with equal independent hashes at the end. See [dev/e2e/README.md](https://github.com/doubledare704/queravue/blob/main/dev/e2e/README.md).
- **Budgets:** [Iteration 16 performance](perf/iteration-16.md).
- **Not verified:** engines other than PostgreSQL, MySQL, SQL Server, SQLite and MongoDB are labelled so in the data-sync doc; the e2e runs cover PostgreSQL and MongoDB only and ran on macOS only.
