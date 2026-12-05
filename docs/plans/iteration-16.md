# Iteration 16 plan — Data compare + real-time sync

**Status:** Proposed · 2026-12-05 · Protocol version 16 · ADRs 0034 to 0036. Needs owner sign-off on D1 to D6 before PR 0. ADR 0036 changes the security model (replication privileges, slots on source servers) and adds a dependency, so AGENTS.md "Ask before" applies.

## Goal (from ROADMAP)
- Schema diff (SQL, plus Mongo validators and indexes) → migration script.
- Data diff by key with a summary and a row-level view → sync script.
- Real-time one-way sync (Postgres logical replication, Mongo change streams → target).
- **Done when:** two databases diverged by a test script are reconciled exactly.

The exit criterion as a test (PR 13, details under "Exit test"):
- Two docker PostgreSQL databases start identical. A divergence script changes the source: new table, added and dropped columns, a changed type and nullability, a dropped index, a new check constraint, and in the data 500 inserts, 300 deletes and 700 updates among 100,000 rows, including NULL against empty string, trailing-zero decimals, time zones and non-ASCII text.
- Through the app: schema diff, apply the migration to the target, schema diff again → **zero** differences. Data diff → counts equal the script's counts exactly (500 / 300 / 700), apply the sync, data diff again → zero differences.
- An independent check, not our own differ: both tables hash to the same value (`md5(string_agg(...))` ordered by key).
- The same on a Mongo replica set: validators, indexes, documents.

Added exit criteria (gated separately, see D1):
- **Real-time sync** PostgreSQL → PostgreSQL and Mongo → Mongo: initial copy plus stream, 50,000 mixed changes while it runs, then, with "replay deletes and truncates" on, the target equals the source after the source goes quiet (with it off, every source row is present and extra target rows are kept). Killing the agent mid-stream and restarting loses and duplicates nothing.
- A sync cannot silently fill the source's disk, in two layers: while the hosting process runs, retained WAL above the threshold pauses the job and notifies (slot drop on delete included); and preflight warns about a missing `max_slot_wal_keep_size` on the source as the server-side limit.
- Row values never reach logs, notifications or error messages (canary test, as ADR 0033).

## What the code says today (it shapes the plan)
- **No compare code exists.** `JOB_KIND_COMPARE` is a reserved enum value and a reserved `oneof` field number in `tasks.proto` (ADR 0030 §2); the runner registry takes a new kind without touching the scheduler.
- **Schema reading.** `SchemaInspector.DescribeTable` returns columns, indexes and foreign keys per table, with identity, collation and referential actions since ADR 0013 §7. `RelationLister` reads a whole schema's keys in bulk for diagrams (ADR 0017), and `ColumnLister` lists columns in bulk. Whether check and unique **constraints** are read is to be verified in PR 1; if not, additive model growth as in ADR 0013 §7.
- **Schema writing.** `sqldialect.BuildDDL` turns `SchemaChange` steps into per-dialect DDL with `destructive` flags and `UNSUPPORTED` reasons; `diagram_ddl.go` already orders multi-table changes (tables first, foreign keys after) and SQLite's rebuild path exists (ADR 0014). `SchemaDesignService` has preview, apply, production confirmation, history and cache invalidation. A migration is therefore a list of `SchemaChange` steps, never SQL assembled in the differ.
- **Mongo.** `IndexManager`/`IndexWriter` (ADR 0012) and `ValidationManager` (ADR 0013 §6) read and write indexes and `$jsonSchema` validators.
- **Loading is append-only.** `RowLoader` and `DocumentLoader` insert; there is no upsert, delete or update-by-key in `sqldialect` or the engines (checked). The sync script and the stream applier need new dialect builders (`Insert`, `Update`, `Delete`, `Upsert`) and a Mongo bulk-write path.
- **Row access.** `engine.Executor` streams rows into a `RowSink`; `sqlutil.ToArgs`, `RowBatcher`, `RunTransaction` and `RollbackWithTimeout` are the shared primitives. `Value`/`ValueKind` is the cross-engine cell model.
- **Cross-engine values differ** (decimal text, timestamp precision, bool as 0/1, JSON key order). A data diff that compares engines needs one canonical form.
- **Streaming sources are absent.** `pgx/v5` is in `go.mod` but not `pglogrepl`; `mongo-driver/v2` already supports change streams. `dev/docker-compose.yml` runs PostgreSQL with `wal_level=replica` and `max_replication_slots=10`, so logical decoding needs `wal_level=logical`. The matrix compose files already run Mongo as replica set `rs0`; whether the main compose does is to be checked in S1.
- **Long-running work.** ADR 0030 runners are run-to-completion with a per-run timeout of at most 24 h. A continuous sync needs a supervised, restartable runner kind.
- **Unattended secrets and production rules exist** (ADR 0029, 0031): jobs on production connections need a save-time confirmation and pin; a sync target is a write target.
- Idle budgets and the `core` memory gates from It. 13 (60 MiB over baseline for transfers) are the reference for memory here.

Carry-forward gaps this iteration meets:
| Gap | What it means here |
|---|---|
| Plan compare, side by side (It. 14 "belongs to It. 16") | PR 12 builds the view over saved `*.plan.json`; small, app-only, last, droppable. |
| `COMPARE` job reserved (It. 15) | PR 8 adds the runner: scheduled drift check, summary only, notify when differences exceed a threshold. |
| No `single_transaction` import (It. 13) | Not needed: sync apply uses its own transactions and is idempotent by key. |
| No cancel RPC for transfers (It. 13) | Diff and apply are cancellable calls with committed counts in the summary, as in jobs. |
| Metric history (ADR 0027 §4) | Sync lag and rate are reported live and kept in the run log only; no history store. |

## Decisions that need the owner
| # | Decision | Recommendation |
|---|---|---|
| D1 | Scope and gates. The roadmap bundles three large features | One iteration, two gates. **Gate 1** (schema diff, data diff, sync script and apply, COMPARE job) is the "Done when" and closes the iteration. **Gate 2** (real-time sync) has its own exit test and ships in the same release if ready, otherwise right after. Nothing in Gate 1 depends on Gate 2. |
| D2 | Cross-engine support | **Schema diff and migration: same dialect family only** (PostgreSQL ↔ PostgreSQL and CockroachDB, MySQL ↔ MariaDB/TiDB, and so on); a type map across engines is a trap. **Data diff: any two engines** with a compatible key, through the canonical value form (ADR 0035). **Real-time sync: PostgreSQL → PostgreSQL and Mongo → Mongo**; table and column renames and ignored columns via mapping; other targets are later. |
| D3 | How a data diff holds state without unbounded memory or collation bugs | Spill to an on-disk SQLite index of (key, row hash) per side and join there. Merge-join on `ORDER BY` is rejected: PostgreSQL, MySQL and SQL Server order text differently, so two sorted streams disagree. ADR 0035. |
| D4 | Applying a sync to the target | Core applies **parameterised** statements in batched transactions, not generated script text; the script is a dated preview of the plan (values as read at preview time) for review and export. Deletes are off until the user turns them on for the run. A target flagged production needs confirmation, as in ADR 0013 §5. |
| D5 | Security model of real-time sync (ask-first) | The user supplies a role with `REPLICATION` (PostgreSQL) or `changeStream` (Mongo). Core creates a publication and a logical slot, or opens a change stream, only after a preflight the user confirms; the slot belongs to the job, is dropped when the job is deleted (or reported as orphaned if the source was unreachable), and a lag threshold (default 1 GiB retained WAL, 30 min) pauses the job and notifies, because an idle slot makes the source retain WAL until its disk fills. Creating a slot on a source flagged production needs the same confirmation as a write. ADR 0036. |
| D6 | New dependency | `github.com/jackc/pglogrepl` (MIT, same maintainer as `pgx`, pure Go) for the replication protocol. No cgo. Reason goes in the PR description. |

Product defaults I chose; say if you disagree:
- Direction: **source → target** is the only reconciling direction; "swap" is one click, never bidirectional merge.
- Scope of schema diff v1: tables, columns (type, nullability, default, identity, collation), primary and unique keys, check constraints, foreign keys, indexes. Mongo: collections, indexes, validators. **Out:** view definitions and view DDL (views are reported by name, see ADR 0034 §8), sequences, functions, triggers, partitions, grants, extensions. The result lists counts of objects it did not compare, so silence is never mistaken for equality.
- No rename detection in v1. A dropped and an added column of the same type at the same position show a "possible rename" hint, never an automatic `RENAME`.
- Data key: the primary key, else a user-chosen unique column set; no key, no diff (the UI says why). Mongo key: `_id`.
- Row hash covers all mapped columns except ones the user ignores; floats compare exactly unless the user sets a tolerance per column.
- Limits: 200 table pairs per run; disk spill capped at 2 GiB (setting), at most 2 diffs at once; diff files are deleted on close and swept at start. Scans run in read-only transactions with a statement timeout, one scan per connection, and a rows-per-second throttle that is on by default for production connections; pairing against a replica means choosing the replica connection.
- Large tables: no sampling; an exact diff or a clear "stopped at cap" result.
- Sync batches: 1,000 changes or 250 ms, whichever first; target lag budget below.

## What we build on
| Need | Existing piece | ADR |
|---|---|---|
| Describe tables, bulk keys and columns | `SchemaInspector`, `RelationLister`, `ColumnLister` | 0007, 0017 |
| DDL from structured changes, ordering, rebuilds | `sqldialect.BuildDDL`, `diagram_ddl.go`, `sqlite_rebuild.go` | 0013, 0014, 0017 |
| Preview, apply, confirm, history | `SchemaDesignService` | 0013 |
| Mongo indexes and validators | `IndexManager`, `IndexWriter`, `ValidationManager` | 0012, 0013 |
| Row streaming, args, batches, transactions | `Executor`, `sqlutil.*` | 0006 |
| Cross-engine cell model | `Value`, `ValueKind` | 0004 |
| Bulk copy for the initial snapshot | `transfer` export and `RowLoader`, `DocumentLoader` | 0024 |
| Jobs, retries, notifications, unattended secrets | `internal/tasks`, `notify` | 0028 to 0033 |
| Production rules for jobs | `tasks.ClassifyScript`, pins | 0031 |
| Replication status and topology | `monitor`, `TopologyInspector` | 0027 |
| Tunnelled connections | `netpath` | 0018 |
| Plan files | `*.plan.json` | 0026 |
| Capped local SQLite store idiom | `internal/history`, `tasks.db` | — |

## Decisions to record (PR 0)

### ADR 0034 — Schema diff and migration generation
1. A schema **snapshot** is a normalised, engine-neutral value: tables with columns, keys, constraints, indexes; names are matched case-insensitively where the dialect folds case. Snapshots are built from bulk catalog reads (one query per kind of object), never one call per table (ADR 0017 §1).
2. `Diff(source, target)` is a **pure function** returning typed changes (`CREATE_TABLE`, `DROP_TABLE`, `ADD_COLUMN`, `DROP_COLUMN`, `ALTER_COLUMN` with the changed properties, key, constraint and index changes), each with a stable id, a risk (`SAFE`, `DESTRUCTIVE`, `LOSSY` for narrowing type changes, `UNSUPPORTED` with the reason), and the objects it was not able to compare. Table-driven tests per dialect.
3. A **migration** is the chosen changes turned into `SchemaChange` steps and given to the existing DDL builder, so the preview equals what runs (ADR 0013 §4). Ordering: drops of foreign keys, drops, alters, creates, adds of foreign keys (reusing the diagram ordering); transactionality is reported as in ADR 0013 §4 (MySQL family, CockroachDB, partial runs).
4. Same dialect family only (D2). Different families are refused with `UNSUPPORTED` and the reason.
5. Mongo: collection set, `listIndexes` specs compared by key and options, validators compared as canonical EJSON plus level and action. The migration is shell text and is applied through `IndexWriter` and `SetValidation`.
6. Equality is semantic where the server normalises (PostgreSQL defaults, `varchar(255)` spellings); each dialect has a `Normalize` that is covered by round-trip tests: apply the migration, re-diff, expect zero.
7. Selecting a subset of changes pulls in the changes they depend on (a foreign key needs its table) and says so.
8. **Views.** Definitions are not compared and no view DDL is generated. One bulk catalog read per dialect lists views present on only one side, shown as "not migrated". Mongo view-type collections (`listCollections` type `view`) get the same treatment and are skipped by the index and validator diffs. A selected change that would break a target view (dropping or altering a column or table it uses) is flagged "breaks view X" and apply needs an acknowledgement; the migration never drops or recreates the view. Dependencies come from `pg_depend`, `VIEW_COLUMN_USAGE` and `sys.sql_expression_dependencies`; on SQLite they are matched best-effort with `sqlsplit.Tokenize` and the warning says "may break". Full view diff is a later ADR.

### ADR 0035 — Data diff, canonical values, sync plan and apply
1. **Pairs.** A pair is (source table, target table, key columns, column mapping, ignored columns, per-column tolerance). Defaults come from names and the schema diff. A column that exists on only one side must be mapped or listed in `ignored` before the diff runs, otherwise it is refused with `UNMAPPED_COLUMNS`; the UI offers "ignore all unmatched". The decision is stored with the pair (so a saved `COMPARE` job carries it) and the result says "equal on N of M columns" and names the ignored ones.
2. **Canonical form.** Each cell becomes bytes by kind: integers as decimal text, decimals normalised (no trailing zeros), floats by IEEE bits unless a tolerance is set, booleans 0/1, text as NFC-preserved UTF-8 (no normalisation; trailing spaces kept unless the column is `CHAR`), timestamps as UTC microseconds, bytes raw, UUIDs lower case, JSON canonicalised (sorted keys, normalised numbers), arrays element-wise. NULL is distinct from empty. Kinds that cannot meet are reported on the pair ("types not comparable") before any row is read. Cross-engine pairs with a text or composite-text key are refused the same way, because engines disagree on case and trailing-space rules for keys; integer, UUID and binary keys work. Composite keys use a length-prefixed byte encoding.
3. **Index.** Each side streams in key chunks (keyset pagination, never `OFFSET`) into an on-disk SQLite file under the state dir: `(key_bytes, row_hash)`. A SQL join then yields `ONLY_SOURCE`, `ONLY_TARGET`, `CHANGED`, `SAME` counts and fills a diff table. Memory is bounded by batch size; disk by the cap. Collation does not affect the join because keys compare as bytes; cross-engine text keys are refused (§2).
4. **Row view.** The UI pages the diff table (filter by kind, key search) and asks core for the two full rows of a page by key in one batch per side; the cells that differ are marked. Values are fetched on demand and never stored in the diff file.
5. **Sync plan.** From the user's selection (all, a kind, or checked rows) and direction (source → target by default) core builds inserts, updates (changed columns only) and deletes. The plan stores keys and changed column names, never values. Ordering respects foreign keys: inserts parent first, deletes child first, per the target's graph; a cycle is reported with a warning and runs with deferred constraints only where the engine can defer them.
6. **Script and apply share one plan.** `BuildSyncScript` reads the source values for the plan once and renders SQL (or shell text for Mongo) for review and export, labelled "values as read at HH:MM". `ApplySync` runs parameterised statements in transactions of N rows (default 1,000), stops at the first failing batch, reports committed counts and can resume, and checks that each updated or deleted target row still has the hash the diff stored; a mismatch is skipped, counted and listed as `CONFLICT`, never overwritten. Apply re-reads source values by key; a row whose source hash no longer matches the one the diff stored is skipped and reported as `CONFLICT` too, so the preview can differ from the run only in rows that are reported. `dry_run` returns counts only. Deletes need `include_deletes=true`.
7. **Dialect builders.** `sqldialect` gains `Insert`, `Update`, `Delete` and `Upsert` (`ON CONFLICT`, `ON DUPLICATE KEY UPDATE`, `MERGE` on SQL Server, Oracle and DuckDB). ClickHouse is compare-only (no safe row-level apply). Identity and serial columns are copied with their values (PostgreSQL `OVERRIDING SYSTEM VALUE` for `GENERATED ALWAYS`, SQL Server `IDENTITY_INSERT` per table; Oracle `GENERATED ALWAYS` is `UNSUPPORTED` with the fix shown), and the target's sequences are moved past the highest copied value after the apply (`setval`, `DBCC CHECKIDENT`). Only truly generated and computed columns are skipped and listed. A target-only `NOT NULL` column without a default fails before any statement runs.
8. **Safety.** Confirmation rules of ADR 0013 §5 apply to the target: production needs `confirmed=true`; deletes always need it. History records statement counts, never values.
9. **Redaction.** No row values in logs, history or error text (canary test); row values cross only the diff and script RPCs, in memory (an exported script is the user's own file).

### ADR 0036 — Real-time sync
1. **Job kind.** `SYNC` joins the registry as a **continuous** runner: it has no run timeout, is restarted with backoff by the scheduler on failure, honours the connection-wide "one run per connection" rule by using its own connections, and ends only on pause, delete, `NEEDS_ATTENTION` or an unrecoverable error. Its definition lives with other jobs; its checkpoint lives in `tasks.db`. The runner is core code; whichever process holds the scheduler runs it (the agent when installed, otherwise the app's core), so sync is continuous only while that process is up, and the UI says so when no agent is installed.
2. **PostgreSQL source.** Preflight checks `wal_level=logical`, a role with `REPLICATION`, free slots and `max_wal_senders`, every selected table's **replica identity** (a table with no primary key and `REPLICA IDENTITY DEFAULT` cannot carry updates or deletes and is refused with the fix shown), publication privileges. For managed services preflight detects the common cases (the `rds_replication` role, the `rds.logical_replication` flag plus reboot, a pooler that cannot carry `replication=database`) and shows a provider-specific fix; it never changes roles or parameter groups itself. Core creates `queravue_<job>` publication and slot (`pgoutput`, protocol v1) and records the slot's snapshot.
3. **Initial copy.** Under the slot's exported snapshot, tables are copied with the existing export and loader pipeline into the target (or reconciled with the data diff when the target already holds data, by user choice; the diff's deletes follow the job's "replay deletes and truncates" setting, so one switch governs deletes everywhere), then streaming starts at the slot's consistent point. No change is lost or applied twice. Tables are copied in the target's foreign-key order (parents first, dependent tables one after another, independent ones in parallel). A cycle or self-reference follows the rule of ADR 0035 §5: only `DEFERRABLE` constraints can be deferred, otherwise preflight fails with the fix (make the constraint `DEFERRABLE`). Target sequences are moved past the copied ids at the end of the copy and when the job stops or is deleted. The loader inserts identity values explicitly, as in ADR 0035 §7.
4. **Mongo source.** Needs a replica set. Core stores the cluster time resume token before the initial copy, copies, then follows the change stream from that token with `fullDocument: updateLookup`. A lost resume token (oplog rolled over) is a clear error with "re-copy" as the fix. A dropped or renamed collection, or an invalidated stream, stops the job in `NEEDS_ATTENTION` with a prefilled schema diff and "re-copy" offered; DDL is never mirrored. A null `updateLookup` (document already deleted) is skipped, since its delete event follows.
5. **Apply.** Idempotent by key: insert → upsert, update → update by key (upsert if missing), delete → delete by key (when replay is on). Batches of 1,000 changes or 250 ms in one target transaction; the checkpoint (LSN or resume token) is stored **after** the target commit that completes a source transaction and acknowledged to the source afterwards. At-least-once delivery plus idempotent apply gives an exact target when replay of deletes is on. Changes are applied in source commit order and never reordered or parallelised across tables, because that order is what keeps foreign keys satisfied; batching must preserve it. Preflight warns about target-side `SET NULL` actions and triggers, which can change data the stream does not know about. Row deletes and `TRUNCATE` of a synced table are replayed on the target in commit order only when the job's "replay deletes and truncates" setting is on (off by default); when off they are skipped and counted, and the status panel shows "target has extra rows". With replay off, a unique-constraint violation on the target (a skipped delete left a row whose unique value the source later reuses) stops the job in `NEEDS_ATTENTION` with "turn on replay deletes, or run a data diff with deletes"; the sync never overwrites or removes the extra row by itself. A source transaction larger than a batch is applied in 1,000-change batches and the checkpoint moves only at the source commit boundary; a crash replays it from its start, which is safe because apply is idempotent. Unchanged TOAST columns are left untouched on update, and a primary-key change uses the old key. If the target row is missing and unchanged columns are absent, the row is fetched from the source by key and upserted in full.
6. **Schema drift.** Logical replication does not carry DDL. A relation message that no longer matches the mapping stops the job in state `NEEDS_ATTENTION` with "run a schema diff", and the app opens it prefilled. DDL is never applied by the sync.
7. **Mapping.** Table rename, column rename, ignored columns; types must be canonical-compatible (ADR 0035 §2). Preflight applies the `UNMAPPED_COLUMNS` rule of ADR 0035 §1: a column on only one side must be mapped or ignored ("ignore all unmatched" is one click, stored in the `SyncSpec`), and a target-only `NOT NULL` column without a default fails preflight. Filters (row-level) are out.
8. **Slot hygiene (D5).** The job reports retained WAL per tick; above the threshold it pauses, notifies and offers "drop slot and re-copy". Deleting the job drops its slot and publication (a confirmation says so); if the source is unreachable the job is deleted anyway with a warning that a slot is left behind. Preflight scans for `queravue_*` slots and publications that no job owns and offers to drop them. A disabled job keeps its slot and says how much WAL it holds. The lag guard only works while the hosting process runs, so preflight also warns when the source has no `max_slot_wal_keep_size` (PostgreSQL 13+), the server-side backstop.
9. **Observability.** Rate, lag (source commit time to target commit), retained WAL, last checkpoint, error; streamed to the app, written as counts to the run log, never values.
10. **Security.** The replication connection uses the same secrets, tunnel and TLS rules as other jobs (ADR 0018, 0029). A target flagged production needs the save-time confirmation and pin of ADR 0031; a source flagged production needs it too for the slot creation. Preflight text lists exactly what will be created on the source.

## Contract (PR 0)
Additive, protocol version 16, `proto/queravue/v1/compare.proto` (new) and `tasks.proto` additions; contract first (AGENTS.md rule 2), `buf lint` and `buf breaking` clean.
- `CompareService` (schema): `StartSchemaDiff(source, target, scope, options)` → stream of progress and a final `SchemaDiff` summary; `GetSchemaDiff(diff_id, page_token)`; `BuildMigration(diff_id, selected_change_ids, direction)` → `DdlStatement`s and warnings (reuses `design.proto` types); `ApplyMigration(...)` with `confirmed` and `acknowledged_change_ids` (changes that break target views); `CloseDiff`.
- `CompareService` (data): `ProposeTablePairs(source, target)`; `StartDataDiff(pairs, options)` → progress stream with per-pair counts; `ListDiffRows(diff_id, pair, kind, key_filter, page_token)`; `GetRowPairs(diff_id, pair, keys)`; `BuildSyncScript(...)`; `ApplySync(...)` → progress stream (`dry_run`, `include_deletes`, `confirmed`); `CloseDiff`.
- `SyncService`: `Preflight(spec)` → checks with fixes; `GetSyncStatus(job_id)` stream; `DropSlot(job_id, confirmed)`.
- `tasks.proto`: `JOB_KIND_COMPARE` spec (`CompareSpec`: schema, data or both, pairs, threshold, notify on drift) and new `JOB_KIND_SYNC = 5` with `SyncSpec` (tables, mapping and ignored columns, initial copy mode, thresholds, `replay_deletes`); `TaskCapabilities` lists them.
- Capabilities in `Hello`: `compare_schema`, `compare_data`, `sync_pg`, `sync_mongo`; the UI gates on names only (AGENTS.md rule 3).
- Errors in-band: `CompareError{kind, message, hint}` with `INVALID`, `UNSUPPORTED`, `KEY_MISSING`, `TYPES_NOT_COMPARABLE`, `UNMAPPED_COLUMNS`, `TOO_LARGE` (disk cap), `CONFIRMATION_REQUIRED`, `CONFLICT`, `PREFLIGHT_FAILED`.

## The app (PRs 9 to 12)
`features/compare/` (feature-first, Riverpod notifiers, ADR 0002):
- **Compare tab.** Pick source and target (connection, database, schema); engine families that do not match show only the Data tab. Entry points: schema tree context "Compare with…", connection menu, palette, and "Compare" on an open diagram.
- **Schema.** Changes grouped by table with checkboxes and risk badges, a side-by-side column detail, the migration preview with the DDL (destructive statements marked, transactionality shown), copy, save as `.sql` to the workspace, "Swap sides", apply with the production dialog, then an automatic re-diff that shows the zero-difference proof.
- **Data.** Table pairs list with key picker, mapping and ignore, counts per pair as the run progresses and a cancel; a row view of two aligned virtualized panes with changed cells marked, filters (only source, only target, changed), select all in filter, direction, "include deletes", script preview, apply with progress and committed count.
- **Sync.** Job editor section for `SYNC`: tables, mapping, initial copy mode, thresholds, the preflight result as a checklist with fixes, then the live status panel in the Task manager (state, rate, lag, retained WAL, last checkpoint, "Drop slot").
- **Drift job.** "Schedule this compare…" prefills a `COMPARE` job.
- **Plan compare** (PR 12): two saved plans side by side with node alignment and cost delta.
- Everything virtualized; no widget per off-screen row (AGENTS.md). Keyboard: every action has a shortcut and a palette entry.

## Dependencies
- `github.com/jackc/pglogrepl` (D6). Nothing else in Go.
- Dart: none. The row view reuses the grid primitives from `features/grid`.

## Budgets
- **Data diff, 1,000,000 rows per side (PostgreSQL ↔ PostgreSQL, 10 columns):** core RSS at most +60 MiB over baseline (the It. 13 transfer gate); target wall time to be measured, goal under 60 s on the dev machine; spill file at most 120 bytes per row.
- **Data diff, 10,000,000 keys:** completes inside the disk cap with the same memory; time reported, no goal.
- **Schema diff, the 500-table seed (`dev/seed/postgres/large`):** under 3 s and a bounded number of catalog queries (independent of the table count).
- **Sync:** 5,000 changes per second sustained PostgreSQL → PostgreSQL on the dev machine; p95 lag under 2 s at 1,000 changes per second; core RSS at most +30 MiB over baseline while streaming; checkpoint after every target commit that ends a source transaction.
- **Row view:** 60 fps scrolling a 1,000,000-row diff; a page of rows comes back in under 200 ms.
- Idle app and core memory with no compare open: unchanged against main.

## PRs and lanes
S1 and PR 0 first. Lanes: **S** (schema), **D** (data), **R** (real-time), **J** (jobs), **A** (app). PR 13 closes.

| PR | Lane | Scope | Done when |
|---|---|---|---|
| S1 | R | Spike, findings only (`dev/spikes/sync/`): `pglogrepl` with `pgoutput` against docker PostgreSQL 16 at `wal_level=logical`, exported snapshot plus consistent point, replica identity cases, slot lag; Mongo change stream with resume token on a replica set; replication connection through an SSH tunnel; SQLite spill speed and size for 10M keys; the canonical value matrix across PostgreSQL, MySQL, SQL Server, SQLite | `docs/compare-spike.md` with a result per question; ADR 0035 §2 and ADR 0036 amended where an assumption failed; compose changes listed |
| 0 | — | ADRs 0034 to 0036, `compare.proto`, `tasks.proto` additions, Go interfaces and stubs, protocol version 16; `dev/docker-compose.yml` gets a logical-WAL PostgreSQL profile | owner signed off D1 to D6; `buf lint` and `buf breaking` clean; generated code committed; Hello reports 16 |
| 1 | S | Snapshot builders from bulk catalog reads (PostgreSQL, MySQL family, SQL Server, SQLite first; others behind the same interface), model growth for check and unique constraints if missing, the differ with risks and unsupported-object counts, views by name and the view-dependency warning (check first whether the SQLite rebuild path of ADR 0014 already drops views) | table tests per dialect; the 500-table seed under budget; `-race`; fuzz on name matching; views by name and the view-break warning |
| 2 | S | Migration builder through `BuildDDL` (ordering, selection closure, transactionality), Mongo diff and migration, schema RPCs including apply with confirmation, history, cache invalidation | apply-then-re-diff is empty on every dialect in the matrix; MySQL partial-run reporting; production and destructive confirmation matrix |
| 3 | D | Canonical value encoder and row hash, key resolution, mapping validation, on-disk diff store (create, sweep, caps) | encoder table tests across all `ValueKind`s and engine pairs; NULL vs empty; JSON order; decimal and time zone cases; store cap and sweep tests |
| 4 | D | Data diff engine: chunked keyset reads on both sides in parallel, spill, join, counts, progress, cancel, `ListDiffRows`, `GetRowPairs` | exact counts against a generated divergence on SQLite, PostgreSQL, MySQL, SQL Server and Mongo; cross-engine pair (PostgreSQL ↔ MySQL) with an integer key; text-key refusal across engines; `UNMAPPED_COLUMNS` refusal; read-only transaction and throttle on production; memory gate at 1M rows; cancel leaves no file |
| 5 | D | Dialect `Insert`, `Update`, `Delete`, `Upsert` builders, Mongo bulk writes, sync plan with foreign-key ordering, `BuildSyncScript`, `ApplySync` (batches, transactions, resume, dry run, deletes flag, production) | goldens per dialect; apply-then-re-diff is empty; cycle and generated-column cases; identity and sequence cases; `CONFLICT` on a changed target row; failure mid-run reports committed counts |
| 6 | R | `SyncService` preflight; PostgreSQL logical replication source (slot, publication, snapshot, decoder for `pgoutput`), applier with checkpoints | integration on docker PostgreSQL: initial copy plus 50,000 changes ends equal; replica identity refusal; schema drift stops the job; `TRUNCATE` and deletes gated by the setting; large-transaction crash replay; TOAST missing-row fetch; FK-ordered copy; unmapped column refusal; managed-service preflight messages; `-race` |
| 7 | R | Mongo change-stream source and applier; the `SYNC` runner in the registry (continuous, restart with backoff, lag and WAL thresholds, notifications, slot hygiene on delete) | kill-and-restart loses and duplicates nothing; slot dropped on delete; lag alert test with a paused target; resume-token-lost path; Mongo drop, rename and invalidate stop the job; orphan scan; delete-anyway with an unreachable source |
| 8 | J | `COMPARE` runner (schema, data or both; summary only; threshold notification) | scheduled drift job on SQLite and PostgreSQL; no values in logs or notifications (canary) |
| 9 | A | `features/compare` repository and controllers on fakes, compare tab shell, schema diff UI, migration preview and apply, re-diff proof | widget tests and goldens; selection closure messages; capability gating |
| 10 | A | Data diff UI: pairs, key and mapping editor, progress, row view with aligned panes, script preview, apply | a 1,000,000-row diff scrolls at 60 fps on a fake; keyboard paths; goldens |
| 11a | A | Gate 1: drift job entry points ("Schedule this compare…"), "Compare with…" everywhere | widget tests; entry points prefill |
| 11b | A | Gate 2: sync job editor, preflight checklist, live status panel, "Drop slot" | widget tests; preflight checklist and status panel on fakes |
| 12 | A | Plan compare view for two saved plans (droppable) | goldens; opens from two `*.plan.json` files |
| 13 | — | Exit e2e (Gate 1, then Gate 2), perf runs, docs (`docs/compare.md`, `docs/sync.md`), ROADMAP status and known gaps (the iteration closes on Gate 1; the ROADMAP wording says Gate 2 follows), ADR status, plan status | Gate 1 criteria recorded and green; Gate 2 recorded when shipped |

Order: S1 runs while PR 0 is drafted. After PR 0: lanes S (1 → 2), D (3 → 4 → 5), A (9 on fakes) start together. PR 6 and 7 follow S1 and PR 0 and may run in parallel with Gate 1 work once the `tasks` registry stub lands; PR 7 needs PR 6. PR 8 needs PR 1 and PR 4. PR 10 needs PR 9's shell; PR 11a needs PR 8 and PR 9; PR 11b needs PR 7. PR 5 and PR 2 share `sqldialect`; they touch different files (`ddl*` against a new `dml.go`) but must not merge the same day.

## Testing
- **Round trip is the main assertion:** diff → migration → apply → diff is empty, for every dialect in the matrix (below); data diff → sync → diff is empty.
- **Differ and encoder:** pure, table-driven, with a generated divergence harness (a seeded random mutator that also records the exact counts it produced), so exit counts are known by construction. Every mutated row must change at least one value, and updates never overlap deletes.
- **Independent oracle:** aggregate hashes computed by the database (`md5(string_agg(...))`, `CHECKSUM_AGG`, `GROUP_CONCAT` forms) compared on both sides after apply, so a bug in our canonical form cannot hide.
- **Edge data:** NULL vs empty, `-0.0` and `NaN`, decimals `1.0` vs `1.00`, timestamps across zones and precisions, 4-byte Unicode, trailing spaces in `CHAR`, huge text, binary keys, composite keys, keys that sort differently per collation (the case that rules out merge-join).
- **Failure paths:** target fails mid-apply (constraint), connection drops during a diff (cancel and clean files), disk cap hit, source mutates during the diff (the diff reports it as a snapshot of "as read"; the re-diff is the proof).
- **Sync:** crash at every step (after read, after apply before checkpoint, after checkpoint before ack), slot dropped by hand, source restarts, schema drift, replica identity refusal, WAL threshold, Mongo token rolled off, `TRUNCATE` and deletes with the setting on and off, a unique violation with the setting off, a large transaction crashed mid-way and replayed, a missing target row with absent TOAST columns, the foreign-key-ordered copy, orphan scan and delete-anyway with an unreachable source, unmapped column refusal.
- **Canary:** row values and secrets never in logs, history, notifications, errors or run logs.
- **App:** controllers on fakes, goldens, large-list scroll tests, capability gating, keyboard.
- **Round-trip matrix (must pass to close):** PostgreSQL, MySQL, SQL Server, SQLite, Mongo. Other engines share the interfaces and are labelled "not verified" in the UI and docs.
- **Integration (docker):** PostgreSQL, MySQL, SQL Server, Mongo replica set; SQLite in CI; DuckDB and the cgo build tag run the SQLite-shaped tests.

## Exit test (PR 13)
`make test-e2e-compare` (Gate 1) and `make test-e2e-sync` (Gate 2), orchestrated like `agentexit`:
1. Start docker PostgreSQL (two databases) with a seeded 100,000-row schema (`customers`, `orders` with a foreign key, an index, and a view, identical on both sides, that is *not* compared); start a Mongo replica set with the same shape in a collection set.
2. Apply the divergence script to the source and record its exact counts.
3. App flow (Flutter integration test): open Compare, choose source and target, run the schema diff, assert the listed changes equal the script's, apply the migration to the target, assert the re-diff is empty. Run the data diff, assert 500 / 300 / 700, apply the sync with deletes, assert the re-diff is empty.
4. Orchestrator: independent aggregate hashes of both databases equal; the same for Mongo.
5. Production variant: flag the target production, assert apply refuses without confirmation and nothing changed.
6. **Gate 2:** create a `SYNC` job PostgreSQL → PostgreSQL with the agent; wait for the initial copy; drive 50,000 mixed changes with a load tool (with "replay deletes and truncates" on); `kill -9` the agent mid-stream; restart; stop the load; assert hashes equal, retained WAL back under the threshold and no duplicate keys; repeat with Mongo; delete the job and assert the slot is gone.
7. Canary run over steps 3 and 6.

## Measurements for `docs/perf/iteration-16.md`
S1 numbers (spill, decoder throughput); data diff at 1M and 10M keys (time, core RSS, spill size, parallel reads); schema diff on the 500-table seed (queries, time); apply throughput; sync rate, lag and RSS over a 10-minute run; row view frame times; retained WAL during a paused target.

## Risks
- **Scope.** Three features in one iteration. Mitigation: D1 gates; Gate 1 alone satisfies the roadmap.
- **A forgotten slot fills the source's disk.** The most dangerous failure here. Mitigation: D5 thresholds, pause and notify, slot dropped on delete, retained WAL always on the status panel, preflight says so in plain words and checks `max_slot_wal_keep_size`, which protects the source while no process is watching.
- **Canonical form errors** make equal rows look different (or the reverse). Mitigation: independent oracle hashes, edge-data matrix, per-pair "types not comparable" before reading, tolerance settings.
- **Applying to the wrong side.** Mitigation: source and target labelled with colour and connection name everywhere, direction shown in the apply button, production confirmation, dry run first by default.
- **DDL differences per dialect** (MySQL implicit commit, SQLite rebuild, CockroachDB). Mitigation: reuse the DDL builder, report transactionality, partial runs, apply-then-re-diff in the matrix.
- **Normalisation of server defaults** produces noise diffs. Mitigation: per-dialect `Normalize` tested by round trip; "ignore defaults" and "ignore collation" options.
- **Cross-engine data diff** hides real type narrowing. Mitigation: kinds that cannot meet are refused, lossy ones warn.
- **Mongo oplog or token expiry** ends a stream. Mitigation: explicit state and a re-copy action.
- **Memory.** Row view and diff store must stay out of RAM; gated by the 1M and 10M tests.
- **Unattended sync and the keychain** (It. 15 risk): a locked keychain stops the job with `SECRETS_LOCKED`; it resumes from its checkpoint.
- **dev/compose changes** (`wal_level=logical`) affect other tests; they live in a profile.

## Open questions
- Q1. Answered: the iteration closes on Gate 1; Gate 2 ships in the same release if ready, otherwise right after. The PR 0 contract still includes sync.
- Q2. Answered: no view definition compare or DDL in v1. Views are reported by name, and a change that would break a target view needs an acknowledgement (ADR 0034 §8).
- Q3. Should the data diff offer a **fast path** with database-side range checksums to skip identical ranges (large, mostly-equal tables)? It needs per-dialect hash SQL and gives different results across engines; recommended: later, same-engine only.
- Q4. MySQL, SQL Server and Oracle as real-time sources (binlog, CDC, LogMiner)? Recommended: no; out of the roadmap's scope.
- Q5. Is plan compare (PR 12) wanted now, or should it wait for a later polish pass?
