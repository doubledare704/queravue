# Queravue — Roadmap (first 20 iterations)

Each iteration ≈ 1–2 weeks part-time and ends with a runnable app plus green tests.
"Done when" is the exit criterion: don't start the next iteration until it holds.

## Phase A — Foundations (it. 0–3)

### It. 0 — Skeleton & plumbing
- Monorepo: `app/` (Flutter), `core/` (Go), `proto/` (buf), `dev/docker-compose.yml` (Postgres, MySQL, MongoDB replica set, Redis, SQL Server, ClickHouse).
- Core sidecar lifecycle: UI spawns core, handshake (socket path + token), health ping, auto-restart, clean shutdown.
- CI (GitHub Actions): `go test`, `golangci-lint`, `flutter analyze`, `flutter test`, `buf lint`.
- **Done when:** the app launches, shows "Core connected vX.Y", and survives `kill -9` of the core.

### It. 1 — Connection manager + first two engines
- `Engine` interface + registry; Postgres (pgx) and SQLite drivers.
- Connection CRUD, groups, colors; secrets in the OS keychain; "Test connection".
- **Done when:** you can save, test and reconnect a Postgres and a SQLite connection across restarts; no plaintext passwords on disk.

### It. 2 — SQL editor + streaming result grid (spike: grid & editor choice)
- Spike 2–3 days: grid candidates on a 1M-row result (FPS, memory). Write the decision as an ADR.
- Editor with highlighting, run statement/selection, cancel.
- Server-streamed row batches, virtualized grid, column resize/sort, copy as CSV/JSON.
- **Done when:** `SELECT * FROM generate_series(1,1000000)` scrolls smoothly, memory stays within budget, and cancel works.

### It. 3 — Schema browser & table data view
- Tree: databases → schemas → tables/views → columns/indexes/FKs.
- Table view: pagination, filter builder, sort, inline edit with pending-changes + commit/rollback.
- Query history and multiple editor tabs.
- **Done when:** you can browse, filter and edit a table without writing SQL.

## Phase B — Engine breadth & Mongo (it. 4–7)

### It. 4 — More SQL engines
- MySQL/MariaDB (+TiDB), CockroachDB (via pgx), SQL Server.
- Shared SQL-dialect layer (quoting, pagination, introspection queries).
- **Done when:** It. 1–3 features pass integration tests on all of them.

### It. 5 — MongoDB core
- Connections (SRV, replica set, TLS); databases/collections tree.
- Document views: JSON, tree, table; filter/sort/projection bar; insert/edit/delete documents.
- Cosmos DB and DocumentDB smoke-tested.
- **Done when:** day-to-day Mongo browsing works without a shell.

### It. 6 — Mongo shell + saved queries ✅ done
- ✅ goja-based shell with a mongosh-like API subset (`db.coll.find/aggregate/updateMany...`, cursors, `printjson`).
- ✅ Saved queries & scripts as files in a workspace folder (Git-friendly), with folders and search.
- ✅ **Done when:** common mongosh snippets run unchanged.

**Status:** merged in PRs #14–#18 (ADRs 0010 and 0011), CI green on each. Perf results in `docs/perf/iteration-6.md`.
- Core: `internal/shell` (goja runtime, cancellable, no gRPC dependency), `ShellService`, `WorkspaceService`.
- UI: shell tabs with an output pane, workspace file tree with saved queries and scripts.

### It. 7 — Indexes, stats, validation, table management ✅ done
- ✅ Index manager (SQL + Mongo): list, create, drop, usage stats. Usage and size show "n/a" where a server keeps none.
- ✅ Collection/table statistics.
- ✅ Mongo `$jsonSchema` validation editor.
- ✅ SQL table designer: create/alter tables, columns and constraints (foreign keys, unique, check) → preview DDL → apply.
- ✅ **Done when:** schema changes can be made visually with a DDL preview.

**Status:** merged in PRs #19–#24 (ADRs 0012 and 0013, protocol version 7), CI green on each.
- Core: `IndexService`, `StatsService`, `ValidationService`, `SchemaDesignService`; DDL builders per dialect with golden tests.
- Live-server tests pass on PostgreSQL, CockroachDB, MySQL, MariaDB, TiDB, SQL Server, MongoDB and DocumentDB Local (shared `IndexLifecycle`, `TableStats`, `DDLRoundTrip` suites, Mongo validation tests).
- UI: Indexes, Stats and Validation sections on table and collection tabs, gated by capability; designer tab. Widget tests plus the macOS end-to-end test `make test-e2e-designer` (real app and core, SQLite).

**Known gaps (carry forward):**
- Amazon DocumentDB and Cosmos DB for MongoDB are unverified; unsupported calls map to `UNSUPPORTED`.
- SQLite constraint changes on an existing table are unsupported; a column alter is a table rebuild that must be applied on its own (ADR 0014).
- The Indexes, Stats and Validation panels have no end-to-end test against a running core; the designer on engines other than SQLite is untested end to end.

## Phase C — Productivity (it. 8–12)

### It. 8 — Editor intelligence & layout ✅ done
- Schema-aware autocomplete (tables, columns, aliases, Mongo fields from sampled schema).
- Formatter, snippets, command palette, shortcuts.
- Split panels / detachable panes.
- **Done when:** autocomplete is useful on a 500-table schema and stays under 50 ms.

**Status:** done in six PRs (#32 to #37): ADR 0015 and the completion contract; SQL completion in core; SQL formatter and Mongo completion; completion popup, snippets and format shortcut (keystroke to popup p95 19.4 ms first character, 25.1 ms narrowing, on 500 tables); action registry, palette and user keybindings; split editor groups with a persisted layout (ADR 0016).

A follow-up closed the layout gaps: tabs drag between groups, `⌘1` to `⌘4` focus a group, the focused group maximizes in the window, and the sidebar and the results/output pane resize, collapse and persist. Palette prefixes now follow the brief (`@` objects, `#` files; `:` is tabs), actions have an enabled-when predicate, the core completion budget runs in CI, and the keystroke-to-popup test runs there against a looser 150 ms limit because shared runners are slower (the 50 ms budget is still checked locally). Cold start (289 ms to core socket) and idle memory (107 MB footprint) were measured on the release build (`docs/perf/iteration-8.md`).

**Known gaps (carry forward):**
- Detached OS windows are not built and the spike was desk research without a prototype: Flutter's windowing API is still experimental (ADR 0016). Maximize in the window stands in.
- Table, collection and designer tabs are not restored after a restart.
- Bulk introspection on a 500-table schema was measured on PostgreSQL only.

### It. 9 — ER diagrams + materialize ✅ done
- Auto-generated ER diagram from schema (auto-layout, zoom, export SVG/PNG).
- Design mode: draw tables/relations → generate DDL → apply.
- Mongo: inferred schema diagram from sampling.
- **Done when:** a 100-table schema renders readably, and a designed diagram creates real tables.

**Status:** done in six PRs (#40 to #45): ADR 0017 and the `DiagramService` contract (protocol version 9); the schema graph loaded in bulk for the SQL engines (500 tables in 27 ms p95 on PostgreSQL); a read-only diagram with automatic layout, pan and zoom (500 tables open in 0.14 s, pan frames under 4 ms); SVG and PNG export and saved diagrams in the workspace; design mode, where drafted tables and relations become ordered DDL that is reviewed and applied (end-to-end on SQLite and PostgreSQL, integration-tested on every docker SQL engine); and a Mongo diagram inferred from sampled documents, with guessed relations marked, faded by confidence and hideable (the seeded database loads in 3 ms p50).

**Known gaps (carry forward):**
- Mongo relations are guesses checked against sampled values: they still miss references named unlike their collection.

### It. 10 — Remaining engines + connectivity ✅ done
- Oracle (go-ora), ClickHouse, DuckDB.
- Redis: key browser (SCAN), all types, TTL, CLI, pub/sub viewer.
- SSH tunnels (password/key/agent) and TLS for network engines. SQLite and DuckDB use local files.
- **Done when:** a CI matrix connects every engine in PRD §5 over direct, TLS and SSH, and each new engine passes the shared `enginetest` suites.

**Status:** done in PRs #51 to #59 (protocol version 10): ADRs 0018 (tunnels and TLS), 0019 (DuckDB behind the `duckdb` build tag) and 0020 (key-value model) with the additive contract (#51); Oracle (#53) and ClickHouse (#52); the SSH tunnel and shared TLS core with host-key checking (#54); the Redis and Valkey engine with `KeyValueService` (#55) and DuckDB behind its tag (#56); the Redis workspace in the app (#57); descriptor-driven connection settings, host-key dialogs, staged test results, a tunnel indicator in the status bar and the connectivity matrix (#58); and native bounded DuckDB streaming on a pinned driver fork (#59). On #59 every hosted check passed: the full direct/TLS/SSH matrix (Cosmos DB skipped, as it needs an account), DuckDB on macOS, Linux and Windows, and the Flutter and end-to-end jobs. Measurements are in `docs/perf/iteration-10.md`: a 1M-row or 1M-key stream keeps live heap flat on Oracle, ClickHouse and Redis, a DuckDB 10M-row `SELECT` peaks at 76 MiB RSS (296 MiB on the upstream driver), idle core memory with a tunnel open is 23.6 MB, and the release build used 139.4 MiB combined RSS idle (116.5 MiB in the Lane E measurement; budget 150 MB).

**Known gaps (carry forward):**
- DuckDB uses a pinned personal fork of the driver (`replace` in `core/go.mod`) for native streaming; it must go back to the upstream module when streaming lands there. A C++ crash in the library still takes core down (ADR 0019 keeps the helper process as the fallback).
- Oracle: TCPS and wallets are passed through but untested (no TCPS listener in the dev image); cancel does not interrupt `DBMS_SESSION.SLEEP`; LOB cells are cut to 1 MiB.
- ClickHouse: the designer and schema plan report `UNSUPPORTED` (table engine clauses need their own design); engine, sorting key and partition key are not shown in the UI because the proto has no field for them.
- Redis: Sentinel is covered by configuration tests only; on Cluster only database 0 exists and `Subscribe` uses one node; only ReJSON is supported among modules, untested against a server with the module; no keyspace notifications.
- The status bar reacts to tunnel loss reported by SQL execution. Idle tunnel loss and loss reported only through document or key-value RPCs still need session-health reporting.
- Cosmos DB for MongoDB keeps its opt-in smoke test; it has not run against a real account.
- Not measured: app-side memory while paging a full Redis keyspace or under high-volume pub/sub, combined app and core memory with a live tunnel, a cold-start time to the completed Hello, and DuckDB RSS on Linux and Windows.

### It. 11 — Visual builders
- Aggregation pipeline builder: stage cards, per-stage preview, export to code.
- Visual query builder: tables + joins + filters (SQL); filter/projection builder (Mongo).
- **Done when:** builder ↔ code round-trip works for typical queries.

**Closed in Iteration 12:** The Mongo filter builder has a dedicated capped, cancellable preview (ADR 0021 §5).

### It. 12 — SQL Mode for Mongo + GridFS
- SQL → MQL translator (SELECT/WHERE/ORDER/LIMIT/GROUP BY/JOIN→$lookup); show generated MQL.
- GridFS viewer: browse buckets, preview images/text/PDF, upload/download.
- **Done when:** the translator passes a test corpus of 100+ queries.

**Plan:** `docs/plans/iteration-12.md`. Decisions in ADRs 0022 (SQL mode) and 0023 (GridFS); the additive contract (`TranslateMongoSql`, `GridFsService`, protocol version 12) landed in PR 0.

**Known gaps (carry forward):**

- **App idle memory remains over budget.** A release build idles at about 154–164 MiB app RSS plus 33 MiB sidecar RSS 30 s after launch, against the 150 MB combined budget. This has not regressed: release builds of the It. 10 close-out and of main idle within 3 MiB of each other. The earlier 185.1 MiB sample was taken while macOS reallocated the window's drawables, and the It. 10 figure of 139.4 MiB does not reproduce at its own commit. Next: one sampling method (footprint with categories, several launches, untouched window) and a profile of the ~325 MB launch-time peak. PR #76 fixed the core GridFS memory issue: sidecar RSS fell from 258.1 MiB to 87.7 MiB at the 20 s checkpoint after closing GridFS and disconnecting, and 1 GiB round trips peak at about 50–55 MiB core RSS with upload at about 205 MiB/s. See [app idle memory, It. 10 vs main](docs/perf/iteration-12-app-idle.md) and [Iteration 12 measurements](docs/perf/iteration-12.md).

## Phase D — Data tooling (it. 13–16)

### It. 13 — Import/export + mock data ✅ done
- ✅ Import/export CSV, TSV, JSON/NDJSON, SQL dump, Parquet (DuckDB).
- ✅ Mock data generator: per-column faker rules, FK-aware, bulk insert with progress.
- ✅ **Done when:** you can generate 1M realistic rows into Postgres and Mongo in reasonable time. 1M orders with a foreign key load into PostgreSQL in about 5.5 s and 1M documents into MongoDB in about 15.7 s, with core RSS at most 12 MiB over its baseline.

**Status:** done in PRs #81 to #91 (ADRs 0024 and 0025, protocol version 13): the contract; `dataformat`; bulk loaders on every SQL engine and the Mongo family; the generator; `TransferService`; the import/export UI and the mock data designer; this close-out. Plan: `docs/plans/iteration-13.md`. Behaviour: [import and export](docs/import-export.md), [mock data (core)](docs/mock-data.md), [mock data designer (app)](docs/mock-data-app.md), [bulk loading](docs/engines/bulk-loading.md). Measurements: [Iteration 13](docs/perf/iteration-13.md).

**Known gaps (carry forward):**

- **Parquet export misses the core memory gate.** The peak is 63 to 67 MiB over the baseline against 60 MiB, because loading DuckDB the first time costs about 23 MiB; `memory_limit` barely moves it. Accepted: the test allows Parquet 25 MiB more than the other formats. The CSV, NDJSON and SQL exports and the 1 GiB CSV import stay inside 60 MiB.
- **No `single_transaction` import.** The loaders commit per batch and none can span batches, so the request is rejected as `UNSUPPORTED`.
- **No dry run for a new table's DDL.** The summary returns the DDL that ran; the app previews it first with `SchemaDesignService.PreviewDDL`. A dry run needs a proto field.
- **No cancel RPC.** Cancelling cancels the call, so a summary cannot reach the app; it shows "at least N rows" from the last progress event. This holds for import, export and mock data.
- CSV into a collection writes text fields only (no type inference). A table export from the table tab has no filter or sort yet. Composite foreign keys get no mock rule, and the faker has the `en` locale only. The schema tree has no multi-select, so mock data targets are picked in a dialog.
- ClickHouse `LoadStats.Rows` is rows in accepted blocks, not a server count.
- Not run: Parquet and Mongo end-to-end tests in the app, the Parquet tests outside the cgo CI job, and the app against engines other than PostgreSQL, SQLite and MongoDB.
- **App memory stays over the idle budget** (see It. 12). On a release build, a 1M-row export and a 1 GiB import took the app's RSS peak to 190.6 and 192.4 MiB (26 to 31 MiB over idle) in two runs. It does not grow with the file, but its footprint ends about 24 MiB above idle and the sidecar keeps about 20 MiB of its pages. See [Lane A](docs/perf/iteration-13.md#lane-a-app-release-build-during-a-transfer).

### It. 14 — Profiler, monitoring, clusters ✅ done
- ✅ Explain-plan visualizer (Postgres, CockroachDB, SQLite, MySQL family, SQL Server, Mongo).
- ✅ Server monitoring dashboard (connections, ops/sec, slow queries, cache hit) for Postgres, MySQL family, SQL Server, Mongo and Redis.
- ✅ Replica set / sharded cluster topology view (plus Redis Cluster and Sentinel, Postgres and MySQL replication).
- ✅ **Done when:** the slowest queries in a test workload can be found and explained in the app. `make workload ENGINE=…` plants a full scan, an unindexed join and an unindexed sort per engine. The app's monitor lists all three in the top 5 by total time about 5 s after the workload starts on Postgres and 9 to 13 s on Mongo, and Explain marks the culprit node as hottest with the expected finding (e2e on Postgres and Mongo; core API test on Postgres, MySQL, SQL Server and Mongo).

**Status:** done in PRs #94 to #103 and this close-out (ADRs 0026 and 0027 accepted, protocol version 14): contract; explain core and explainers; monitoring core, slow queries and topology; dev fixtures; plan view; monitor tab; explain from a slow-query row; workload and exit tests. Plan: `docs/plans/iteration-14.md`. Behaviour: [explain](docs/explain.md), [monitoring](docs/monitoring.md), [grants and quirks](docs/engines/monitoring-grants.md), [explain engines](docs/engines/explain-plans.md), [slow queries and topology](docs/engines/slow-queries-and-topology.md). Measurements: [Iteration 14](docs/perf/iteration-14.md).

**Known gaps (carry forward):**

- **Plan compare.** `*.plan.json` files can be saved and opened read-only (follow-up to PR 6b); side-by-side compare of two plans was built in It. 16 (PR #158, see [explain](docs/explain.md)).
- **DuckDB, ClickHouse and Oracle explain** came after close-out (PR 3). ClickHouse and Oracle are estimate only, and DuckDB and ClickHouse plans carry no costs, so their estimates have no hottest node.
- **Normalised slow-query text.** A PostgreSQL `pg_stat_statements` row (only `$n`) opens the SQL editor, not a plan; `GetExplainOptions` has no generic-plan flag. A contract change is needed.
- **Estimate-mode hottest node follows each node's own cost,** so a parent such as a Gather Merge can win. The exit test analyses; in an analysed SQL Server sort the hottest node is `Parallelism (Gather Streams)` and `SORT_SPILL` sits on the sort below it. An unindexed Mongo `$lookup` gets no `NO_INDEX_FOR_FILTER`.
- **MySQL replication topology** is tested only against captured output; the dev user lacks `REPLICATION CLIENT`.
- **Forced step-down timing.** The view shows the new primary within 10 s after `rs.stepDown()` (about 0.3 s election plus the 5 s poll), but after a forced step-down the election can take 9 to 11 s or longer. `TestIntegrationTopologySeesNewPrimaryAfterStepDown` steps down without `force`, so it checks the 10 s criterion.
- **App memory.** The 10-minute dashboard run passes the gate (+27.0 MiB over the baseline against 30 MiB, peak 193.8 MiB) but with 3 MiB to spare, and the peak is 40 MiB over idle. The run had no topology view open, and the "one query per source per tick" budget is not shown by the sampling-cost test (PostgreSQL issues about 3 statements per tick, SQL Server about 2).
- **Not run:** TiDB, MariaDB, CockroachDB, DocumentDB and Cosmos DB explain and monitoring against the exit workload; the workload e2e on MySQL and SQL Server in the app (core API test only); the new CI steps (written, not run on a runner); sharded Mongo and Redis Cluster topology in the app; SSH-tunnelled monitoring in the app (core only).
- Redis, Valkey: no explain. TiDB and CockroachDB: no slow queries or topology. ClickHouse and Oracle: no monitoring. SQL Server Availability Groups and PostgreSQL logical replication are out of scope.

### It. 15 — Task manager + notifications
- Core-side scheduler: cron/interval jobs (run script, export, import, compare).
- Task history, logs, retries; desktop notifications + webhook.
- ✅ **Done when:** a nightly export job runs while the UI is closed (core runs as a background agent). `make test-e2e-agent` schedules a one-shot 10,000-row CSV export and a signed webhook through the app, kills the UI with SIGKILL, and checks the agent (same pid) wrote the file and sent the webhook; a restarted UI attaches and shows the run and its log.

**Status:** done in PRs 0 to 12 and spike S1 (ADRs 0028 to 0033 accepted, protocol version 15): agent lifecycle, security and registration; scheduler and triggers; script, export and import runners; notifications (desktop, webhook, Slack); job editor and "Schedule this"; task manager and Agent settings; exit test. Plan: `docs/plans/iteration-15.md`. Behaviour: [tasks](docs/tasks.md), [agent](docs/agent.md), [scheduler](docs/tasks-scheduler.md), [triggers](docs/tasks-schedule.md), [notifications](docs/tasks-notifications.md). Measurements: [Iteration 15](docs/perf/iteration-15.md).

**Known gaps (carry forward):**
- Idle agent RSS is 36.5 MiB on a release build against the 35 MiB budget; wake-ups per minute were not measured.
- Registration was run for real only on macOS; the systemd unit and the Windows logon task are golden and CI-task tested. Real logon, logged-out and lingering runs, a Linux Secret Service prompter and a locked login keychain are unverified (ADR 0029).
- Parquet import runs only with the `duckdb` build tag and was not part of the default run; the Docker-backed PR 6 tests need Docker.
- The launcher reports a taken agent lock by retrying up to three times, not with a typed exception.
- COMPARE jobs were reserved here and built in Iteration 16. Slack was never sent to a real workspace; Linux and Windows desktop notifications were not run on those systems.

### It. 16 — Data compare + real-time sync ✅ done
- ✅ Schema diff (SQL, plus Mongo validators and indexes) → migration script.
- ✅ Data diff by key with summary + row-level view → sync script.
- ✅ Real-time one-way sync (Postgres logical replication / Mongo change streams → target).
- ✅ **Done when:** two databases diverged by a test script are reconciled exactly. Gate 1 and Gate 2 below.

**Status:** done in PRs #129 to #163 (ADRs 0034 to 0036 accepted, protocol version 16): contract; schema diff and migration (SQL and Mongo); data diff, sync script and apply; PostgreSQL logical replication and Mongo change-stream sync as a continuous `SYNC` job; `COMPARE` drift jobs; Compare tab, data diff row view, job editor sections and sync status panel; plan compare; the two exit tests; perf runs. Plan: `docs/plans/iteration-16.md`. Behaviour: [compare](docs/compare.md), [sync](docs/sync.md), [data sync](docs/engines/data-sync.md). Measurements: [Iteration 16](docs/perf/iteration-16.md).

**Gate 1 (`make test-e2e-compare`, PR #162):** two scratch PostgreSQL databases and two MongoDB databases seeded with 100,000 customers and orders (foreign key, index, an identical view that is not compared), a scripted divergence with recorded counts (4 and 3 schema changes; 500 / 300 / 700 rows). The app flow ran schema diff, migration, an empty re-diff, data diff, sync with deletes and an empty re-diff. Independent hashes (data and schema fingerprint) of both sides were equal afterwards. With the target flagged production, apply without confirmation was refused and the target was verified unchanged. Passed locally on macOS in about 1 minute.

**Gate 2 (`make test-e2e-sync`, PR #162):** `SYNC` jobs PostgreSQL to PostgreSQL and MongoDB to MongoDB on an isolated agent: initial copy, 50,000 mixed changes (update, insert, delete, truncate) with replay deletes on, `kill -9` of the agent at 20,000 changes, restart, equal hashes, retained WAL 2.4 MB against the 64 MiB limit, no duplicate keys, slot and publication gone after deleting the job. Passed locally on macOS in about 3 minutes. Both gates end with a canary check: values carrying `CANARY-<hex>` were not found in process output, config and state files, run history, logs or webhook bodies.

**Performance (PR #163, [details](docs/perf/iteration-16.md)):** every measured budget passed. A 1M-row data diff took 8.4 s and +30.6 MiB RSS at 77.7 bytes of spill per row; a 10M diff took 232 s inside the disk cap (88.5 s after the range-query fix, 11.2x the 1M time). A schema diff of 500 tables took about 0.1 s with 8 catalog queries per side. Sync held 5,000 changes/s with p95 lag 145 ms, and 1,000 changes/s for 10 minutes with p95 lag 271 ms, at +7 to +9 MiB core RSS. The core part of a row page took at most 101 ms; the row view's UI frame build time was p90 1.8 ms and p99 2.6 ms (fake repository, profile build). Idle core memory grew 0.7 MiB.

**Known gaps (carry forward):**
- ~~A large source transaction is buffered whole in core.~~ Fixed: a PostgreSQL source transaction spills to a temporary file past 4 MiB and is applied in chunks; 200,000 changes now cost +31.3 MiB RSS; the limit is 4 GiB per transaction (ADR 0036). Still open: pgoutput `streaming=on` would avoid holding the WAL on the source until commit.
- **Not run:** the 10-minute sync run was repeated after the perf review and passed, but not on a fully quiet machine (`docs/perf/iteration-16.md`); Linux and Windows; the e2e abort path (slot, publication, keychain, agent, temp dir cleanup) is covered by `make test-e2e-sync-abort`; the two Gate 2 engines run one after the other, not at the same time; the e2e runs cover PostgreSQL and MongoDB only (MySQL, MariaDB, SQL Server and SQLite are covered by Go tests, Oracle, DuckDB and CockroachDB sync are unverified against live servers, ClickHouse is compare-only).
- **MongoDB lost history runs in CI** (`mongo-oplog-rollover` job, about 1 minute of test time). `TestIntegrationMongoSyncOplogRollover` starts its own disposable single-node replica set (`--oplogSize 990`) and removes it afterwards; the runner stops with `recopy_required` and a reset plus a reconcile with delete replay gives equal hashes. PostgreSQL is covered at scheduler level: `TestIntegrationSyncLostHistoryRecovery` takes a dropped slot and a `wal_status=lost` slot through NEEDS_ATTENTION, Drop slot and a Reconcile re-copy to equal hashes (it starts its own disposable PostgreSQL with `max_slot_wal_keep_size=32MB` and runs in the CI PostgreSQL integration job). See [data sync](docs/engines/data-sync.md#continuous-sync-lost-history). `TestIntegrationStoppedSyncSlotHoldsWAL` (CI PostgreSQL integration job, its own disposable server without `max_slot_wal_keep_size`) covers the stopped slot: the unbounded-WAL refusal, the guard stop, the status and reminder as WAL grows, and Drop slot.
- **Open perf items:** real 60 fps delivery of the row view is not measured (raster and presentation times were unusable; the frame figures come from a profile build with a fake repository, and a real release run showed no visible stalls). Closed: a row page end to end through gRPC and Dart is 0.2 ms at p50 after fixing a keyset query that scanned from the start (74 ms at the last page before); idle app memory on the release build is +2.4 MiB against before iteration 16; the 10M diff superlinearity was a non-indexable upper bound in the target range query (88.5 s, 11.2x the 1M time).
- **Preflight and tunnels:** SSH-tunnelled replication is now tested locally (`core/internal/synctunnel`, opt-in `integration` tag, own compose project): PostgreSQL slot, snapshot, streaming and slot cleanup, and the MongoDB change stream, all through the bastion with equal hashes. Still open: managed-service fixes (RDS, Cloud SQL, Azure, Neon, Supabase) are covered only by unit tests on simulated server answers, never against a real service (manual checklist in `docs/sync.md`, not run); tunnel variants not tested are jump host, key/agent auth, TLS plus tunnel, a mid-stream tunnel drop and a Mongo replica set advertising names the bastion cannot resolve. The tunnel test is not in CI.
- **Not built:** migrating target to source (swap the sides); view definition compare; a database-side checksum fast path; MySQL binlog and other real-time sources; a scheduled diff-and-apply option on `COMPARE` jobs.
- Gate 2 keeps four scratch connection passwords in the login keychain while it runs (the agent is killed and must find them again); the test and its failure cleanup delete them.

## Phase E — Pro & 1.0 (it. 17–19)

### It. 17 — Charts & dashboards ✅ done
- ✅ Charts from saved queries (line, bar, pie, table, KPI).
- ✅ Dashboard grid layout.
- ✅ Auto-refresh.
- **Status:** done (2026-12-14). Plan: `docs/plans/iteration-17.md`; ADRs 0037 to 0039 (implemented); user guide `docs/dashboards.md`. Done: S1 spike, PR 0 (contract), PR 1 (tile run), PR 2 (dashboard model, file format, starters), PR 3 (line and bar chart foundation), PR 4 (pie, KPI and table tiles), PR 5 (repository, controller, tile editor), PR 6 (grid and layout editor), PR 7 (refresh scheduler), PR 8 (entry points, dashboard tab, starters UI, copy as PNG), PR 9 (exit test, perf, docs). Three manual UI runs ([log](docs/perf/iteration-17-ui-run.md)) led to fixes in PR 190 (SQLite path crash), PR 192 (watchdog re-check, production floor applies at once, layout undo keys, accumulate on one-row queries only, focus) and PR 193 (⌘S after add tile, unsaved-close prompt, remove confirmation, dashboard tabs restored after restart). PR 196 closed the last PR 1 review item: the Oracle rollback is bounded by a timeout and its error is returned.
- ✅ **Done when:** a monitoring dashboard can be built without code.

**Exit test (`make test-e2e-dashboard`, PR 9):** against PostgreSQL, the real app and core build a dashboard of five tiles (line, bar, pie, KPI, table) from saved queries, set auto-refresh to 5 s and save it. Rows inserted from a side connection showed on every tile within 3.9 to 6.5 s (limit 10 s). After a restart the dashboard tab came back with the same layout and data, and the file's bytes and mtime were unchanged by opening it. On a production connection a `delete` tile was refused with `NOT_READ_ONLY`, the row count was unchanged, reads ran with no prompt and the refresh floor was 15 s. Also covered: zero runs while the tab is hidden and after the dashboard closes, at most one run in flight per tile, closing ends the running statement, and a failing tile backs off 10 s then 20 s while the others keep their pace. It is a step of the CI "Shell + workspace" job (native PostgreSQL).

**Performance (PR 9, [details](docs/perf/iteration-17.md#pr-9-budgets-2026-12-14)):** 12 tiles at 5 s for 10 minutes on the release build: app RSS held at most +18.8 MiB over the same app with no dashboard from minute 2 on, with no upward trend (budget +30 MiB, judged after the warm-up by owner decision; the first-minute peak was +49.0 MiB); core RSS +9.9 MiB (budget +10). Frame p95 15.1 ms with all 12 tiles refreshing; a refresh repaints only its tile. `RunTile` adds 2.2 ms and at most 1.94 MiB for 5,000 rows. A 12-tile dashboard draws 9.4 ms after its last query returns. Idle memory is +2.1 MiB against before iteration 17, within launch-to-launch noise.

**Known gaps (carry forward):**
- **First-minute app RSS peak** when a 12-tile dashboard opens is +49.0 MiB; it settles below +19 MiB after 2 minutes. The budget is judged after the warm-up (owner decision 2026-12-14), so this is not a failure; the peak was not investigated.
- **False "core lost" restart:** root cause still unknown. PR 192 made the watchdog re-check the core before restarting it. The exit test hit a different early "core lost" once (1 s after launch, health stream reset).
- **Serial tile runs per connection:** a slow tile delays the other tiles on its connection (by design, ADR 0038 §6).
- **Hand checks still open:** ⌘⌥D, ⌘↵, the light theme and the chart screen-reader labels; computer use cannot verify them.
- ~~Dashboard tabs are not restored after an app restart.~~ Fixed in PR 193; the exit test checks it.
- Not built: query parameters, a dashboard time range, alerts, metric history across restarts, Mongo and SQL Server starters.

### It. 18 — AI assistant + MCP server ✅ done
- ✅ Providers: Anthropic/OpenAI-compatible APIs + Ollama; keys stored in the keychain.
- ✅ NL → SQL/MQL with schema context, explain/optimize query, fix error.
- ✅ MCP server in core: list connections, describe schema, run read-only queries; per-connection opt-in; write access needs explicit approval.
- **Status:** done (2026-12-16). Plan: `docs/plans/iteration-18.md`; ADRs 0040 to 0042 (accepted); user guides `docs/assistant.md` and `docs/mcp.md`; bridge internals `docs/mcp-bridge.md`; protocol version 18. Done: S1 spike (#200), PR 0 (contract and ADRs, #199), PR 1 (read-only guard moved to `internal/readonly`, #198; `mcp_access` and policy, #202), PR 2 (MCP tools, #206), PR 3 (`McpService.Session` and the `queravued mcp` bridge, #207), PR 4 (write approvals and `execute`, #211), PR 5 (assistant providers, #204), PR 6 (context builder, `Generate`, `PreviewContext`, #205), PR 7 (settings, #203), PR 8 (assistant panel, #208), PR 9 (approval dialog and audit tab, #212), PR 10 (exit tests and core refusal of the assistant on production, #213; measurements, quality corpus and harnesses, #214; docs and status, this PR).
- ✅ **Done when:** Claude Code / Cursor can query a dev DB via Queravue's MCP server, and prod-flagged connections are refused. Proven with a Go MCP client over `queravued mcp`; the by-hand Claude Code and Cursor run is still open (see gaps).

**Exit tests (PR 10a):** `make test-e2e-mcp` starts `queravued mcp` as a child over stdio against docker PostgreSQL: `list_connections` shows only `dev` and `rw`, `describe_schema` and `run_query` work, a `DELETE` is refused with `NOT_READ_ONLY` and changes nothing, every tool on `prod` returns `PRODUCTION_REFUSED` (config also edited by hand), `execute` runs only after approval and `deny`, a 120 s fake-clock timeout and a missing approver each refuse, and the audit log and history pass the canary check. `make test-e2e-assistant` uses a fake provider: ask, fix and explain land as diffs and run nothing, the request body passes the canary check, and core refuses the assistant on a production connection.

**Performance (PR 10b, [details](docs/perf/iteration-18.md#pr-10-measurements-2026-12-16)):** same-day release builds before (`637ecfa`) and after (`b1ddee7`). Idle app plus core 202.5 to 210.8 MiB (+8.3, all in core: 39.8 to 46.7), idle agent 35.5 to 43.5 MiB (+8.0). Cause: `anthropic-sdk-go` (+5.4 MiB RSS, +16 MiB binary) and the MCP Go SDK (+2.3 MiB); init heap grew only 0.35 MiB, so lazy construction would not help. **Owner decision 2026-12-16: re-baseline** (ADRs 0028 and 0041): the agent idle budget is now 43.5 MiB, app plus core 210.8 MiB; the PRD 150 MB idle target stays unmet. One idle MCP client adds 1.4 to 1.6 MiB to the agent (budget +5). `run_query` overhead p50 8.1 ms, p95 10.0 to 10.5 ms (limit 10) and 4.9 MiB allocated per call (budget 2); `describe_schema` on 500 tables p50 116 ms (300); context builder 0.23 ms (50); panel build p95 1.5 ms, app RSS +13 MiB (+15). Ollama `gemma4:12b-it-qat`: first token p50 3.2 s, 23 of 23 corpus cases correct.

**Known gaps (carry forward):**
- **Manual client run pending the owner:** Claude Code and Cursor listing, describing and querying `dev` and refused on `prod` by hand (`docs/perf/iteration-18-mcp-run.md` does not exist). Claude Code 2.1.346 handshook with the S1 spike; Cursor has never been run.
- **No live provider run:** Anthropic and OpenAI time to first token and quality are not measured (no key); the quality corpus has 23 cases, not the planned 40, and passed on one local model only. `TestLive*` run when a key is set.
- **Bridge tests fail goleak with `-count` above 1** (six `TestBridge*` tests in `core/internal/mcp`); a single run passes.
- **Lint:** 3 gosec findings make `golangci-lint` fail on two packages: G302 at `core/internal/agent/dirs.go:70` and G402 at `core/internal/netpath/tls.go:70` and `:72`.
- **Mongo read-only is not engine-enforced:** safety rests on `find` or `aggregate` only plus the stage allowlist (no `$out`, `$merge`, `$function`, `$accumulator`, `$where`).
- **Assistant:** the first-send confirmation to a non-local provider is kept per app run, not persisted; `AssistantRequest` has no database field (the session's catalog is used); on production it is off with no per-connection override (ADR 0040 §4 said "until enabled"); no tool loop; `EstimateTokens` undercounts large schemas by about 37% on Ollama's `gemma4`, and Ollama's default 4,096-token context rejects a 500-table prompt with HTTP 400 until `OLLAMA_CONTEXT_LENGTH` is raised.
- **Perf, open:** `run_query` p95 sits at its 10 ms limit and allocates 4.9 MiB per call (the SDK's output validation and double JSON encoding are the first suspects, not profiled on CPU); agent wake-ups with a client attached, `run_query` under sustained load, `Source.Load` on 500 tables and panel raster time were not measured. Each MCP client runs its own `queravued mcp` process (about 40 MiB RSS).
- **Not built:** loopback HTTP transport, `READ` on production (plan Q1), saved queries and dashboards over MCP (Q2), an assistant tool loop (Q3), Redis over MCP, "allow always" for approvals.
- Re-checked and not reproduced on 2026-12-16 (Flutter 3.47.9): the explain plan goldens and `core_supervisor_test` pass.

### It. 19 — RBAC dashboard + release hardening
- Users/roles/grants view and editor (Postgres, MySQL, Mongo).
- Packaging: signed + notarized macOS DMG, Windows MSIX/installer, Linux AppImage/deb; auto-update.
- Performance pass against the PRD budgets; accessibility; docs site.
- **Done when:** a v1.0 release candidate installs cleanly on all three OSes.
- **Plan:** `docs/plans/iteration-19.md` (owner signed off D1 to D10 on 2026-12-16). Decisions in ADRs 0043 (users and roles capability), 0044 (packaging, signing and distribution), 0045 (updates, network calls and crash reports) and 0046 (1.0 performance budgets); protocol version 19.

## Parallel tracks (continuous)
- Integration test matrix in CI against Docker DBs (testcontainers-go).
- Memory/startup benchmarks tracked per release.
- ADRs in `docs/adr/` for every significant decision.
