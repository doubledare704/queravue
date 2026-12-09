# Iteration 16 performance

Machine: Apple M4 Pro, 24 GB, macOS 27.2, Go 1.27.4, Docker (OrbStack) VM with 4 CPUs and 6 GB. PostgreSQL 17.11 in docker, own compose project `qv-perf16` on host ports 25432 (`postgres`) and 25434 (`postgres-logical`, `wal_level=logical`). Measured at commit `18168c7` (rebased to `7efb39b`; `core/internal` is identical on both, only the Makefile changed). One run each unless stated.

Other load: five idle dev containers (`queravue-dev-*`: postgres, postgres-logical, mysql, mariadb, mongo) were up and idle; no build or test work ran during the timed Go runs (load average about 2). The iteration 16 e2e session (13a) ran in parallel; its Flutter app was open while the row-view run was made.

Rerun with `make test-perf-compare-pages`, `make perf-compare`, `make perf-compare-10m`, `make perf-sync`, `make test-perf-compare-rowview`, `make perf-idle-core REF=<ref>`; `make perf-db-down` removes the databases.

## Budgets

| Budget | Measured | Result |
|---|---|---|
| Data diff, 1M rows per side, 10 columns, PG to PG: core RSS at most +60 MiB | +30.6 MiB (28.4 to 59.0 MiB) | pass |
| Same: wall time, goal under 60 s | 7.9 s (8.4 s before the range-query fix) | pass |
| Same: spill at most 120 bytes per row | 74.1 MiB, 77.7 B per row | pass |
| Data diff, 10M keys per side: completes inside the 2 GiB disk cap, time reported | 88.5 s (11.2x the 1M time; 231.9 s before the range-query fix); spill 783.5 MiB (82.2 B per row); RSS +31.5 MiB | pass |
| Schema diff, 500-table seed: under 3 s | 87 to 101 ms (two reads and the diff, 505 changes) | pass |
| Same: catalog queries independent of table count | 8 per side at 500 tables and at 50 tables | pass |
| Sync PG to PG: 5,000 changes/s sustained | 120 s run: p95 lag 145 ms, backlog drain 180,000 changes/s (500,000 changes in 2.8 s). After review the test also records the observed rates and fails below 95% of the requested rate or with more than 1 s of backlog at writer stop; a 30 s rerun at 5,000/s read commit 4,983/s, apply 4,983/s, backlog 0 | pass |
| Sync: p95 lag under 2 s at 1,000 changes/s | 271 ms over 600 s (p50 167 ms, max 693 ms) | pass |
| Sync: core RSS at most +30 MiB while streaming, 1,000-change source transactions | +7.1 MiB at 1,000/s over 600 s; +8.7 MiB at 5,000/s; +21.8 MiB draining a 500,000-change backlog | pass |
| Sync: same budget, one 200,000-change source transaction | +269 to +311 MiB before the fix (narrow rows); +31.3 MiB after, three runs, with 320-byte rows | pass within 1.3 MiB of the budget (finding 1) |
| Sync: retained WAL during a paused target | 3.6 MiB at the pause, 19.7 MiB after 120 s at 1,000 changes/s (about 141 bytes per change, 8 to 9 MiB per minute) | measured, no number budgeted |
| Core part of the row page: `Store.ListDiff` plus `Pair.Rows` on both sides for 500 keys, in process | 17, 22 and 26 ms (first, middle, last page) at 1M; 28, 66 and 101 ms at 10M | pass (core only) |
| Row view: a page of rows under 200 ms end to end (`ListDiffRows`, `GetRowPairs`, gRPC, Dart decoding) | real core, profile build, all 10,000 pages of a 1M-row diff at 100 rows: p50 0.18 ms, p95 0.25 ms, max 22.8 ms; one-key `GetRowPairs` p50 0.63 ms, p95 0.92 ms (`make test-perf-compare-pages`). Before the fix below: p50 39 ms overall and 74 ms at the last pages | pass |
| Row view: UI-thread frame build time while scrolling a 1M-row diff (fake repository, profile build, loads further pages) | p90 1.8 ms, p99 2.6 ms, worst 10.1 ms over 239 frames | measured, well under 16.7 ms |
| Row view: 60 fps frame delivery | raster and presentation times unusable | open |
| Idle core memory unchanged against main | 36.0 MiB at `7d8a132` (before iteration 16); 36.7 MiB at `fb3ca8f` and 37.2 MiB at the current head, after 60 s | +0.7 to +1.2 MiB (2 to 3%) |
| Idle app (UI plus core) memory unchanged | release build, 30 s after launch, `make perf-idle-release`: app 159.2 MiB RSS plus core 41.1 MiB = 200.2 MiB at `d5fa5be`; 157.3 + 40.5 = 197.8 MiB at `7d8a132` (before iteration 16) | +2.4 MiB (1.2%), pass |

## Method and caveats

**Data diff.** `TestIntegrationPerfDataDiffPostgres` (`core/internal/datacompare`) seeds both sides with `generate_series` (bigint key plus nine columns: text, int, numeric, timestamptz, boolean, double, varchar), removes every 20th row from the target, changes one column on every 25th and adds extras, then runs `datacompare.Run` into a real spill store. Counts at 1M: 50,000 only in source, 20,000 only in target, 30,000 changed, 920,000 same. RSS is the process RSS sampled every 100 ms against a baseline taken after a GC. The spill figure is the SQLite file size divided by rows per side. The first 10M run took 232 s, 28 times the 1M time for 10 times the rows. The cause was not the spill cache but the target range query: its upper bound `(id < ? OR id = ?)` is not an index condition in PostgreSQL, so every 10,000-key chunk scanned the rest of the table (`EXPLAIN` at 10M: 2.49M rows removed by filter, 354 ms for 10,000 rows, against 2 ms for the source query). Total work was quadratic in table size. The bound is now `id <= ?` (composite keys add a redundant `first_col <= ?` term), which is an index range. Measured after the fix: 1M 7.9 s, 3M 25.0 s (36.0 s before), 10M 88.5 s; counts, spill bytes per row and RSS unchanged.

Spill store alone (`BenchmarkSpillRows`, same insert and finalize pattern, no database): 5.5, 5.7 and 6.1 microseconds per row at 1M, 3M and 10M, spill 77 to 79 B per row. The store is close to linear, because keys arrive in order and only append to the B-tree, so the page-cache and other store knobs from the investigation plan were not worth a matrix. The remaining 11.2x comes from PostgreSQL reading larger tables and the slight store growth.

**Row page.** This is an in-process timing, not the user-facing page latency: it leaves out the CompareService value conversion and differing-column work, gRPC and Dart decoding. A page is `ListDiff` for 500 keys plus `Pair.Rows` on both sides for those keys, the work of `ListDiffRows` and `GetRowPairs`, measured in core without gRPC.

**Schema diff.** `TestIntegrationPerfSchemaDiff500Tables` reads schema `large` and a copy with 25 added columns through the engine connection (`FromExecutor`), counting catalog queries.

**Sync.** `core/internal/syncpg/perf_integration_test.go`. The test process hosts the logical source and the applier, so its RSS is the core's. Lag is the time from the source commit (host clock) to the first poll (every 20 ms) that sees the batch on the target, so it carries up to 20 ms of polling error. Changes are inserts committed in 100 ms transactions. The backlog run commits 1,000-change transactions (60% inserts, 20% updates, 20% deletes). Retained WAL is `pg_current_wal_lsn() - restart_lsn`; after the target resumed it read 31.4 MiB because `restart_lsn` advances on the next keepalive, not at once. The "checkpoint after every target commit" rule is not measured here.

**Row view frames.** The first run scrolled about 49 rows and never left the first page; after review the scroll is longer and the test asserts the fake received another page request. The numbers above are from that second version. `integration_test/compare_rowview_perf_test.dart` scrolls a fake repository with 1,000,000 differing rows (the fake has no latency; page latency is the core figure above). It runs as a profile build through `flutter drive` (report in `app/build/perf/compare_rowview_perf.json`, separate from the grid report), not a release build, because release builds cannot be driven that way. The rasterizer times it reports are 0 ms and are not usable, so only UI-thread frame times are claimed and 60 fps delivery stays open. The app window must be in front or the run stalls (the first attempt hung 12 minutes while another app held focus; the numbers above are from the second run).

**Fixtures are checked.** The tests refuse to run without `COMPARE_PERF_PG_PORT` (so never against the dev database), use run-owned scratch schemas, assert 500 and 50 tables and the expected row and diff counts, and the seed service's exit status fails the script.

**Idle core.** `dev/perf-idle-core.sh` builds the core from a git ref and reads RSS at 5, 30 and 60 s with no client attached: 35.9, 35.9, 36.0 MiB at `7d8a132`; 36.7, 36.7, 36.7 MiB at HEAD (a later run at the current head read 37.1 to 37.2 MiB; the script now fails if the core is not up or RSS cannot be read).

## Findings

1. **A large source transaction was buffered whole in core. Fixed after the measurement.** One 200,000-change transaction raised RSS by 269 to 311 MiB (two runs), about 1.5 KB per change. The stream now keeps the raw messages of an open transaction in memory up to 4 MiB, then in a temporary file, and decodes them in 1,000-change chunks after the commit (ADR 0036). Same test with 320-byte rows (`TestIntegrationPerfSyncLargeTransaction`, target hash compared): RSS +31.2, +31.3 and +31.3 MiB, 2.0 to 2.2 s. The remaining +31 MiB was not broken down; the buffer itself is bounded by 4 MiB plus one chunk. The test fails above +35 MiB.
2. **The 10M data diff was superlinear. Fixed.** An upper-bound filter that PostgreSQL could not use as an index range made the target scan quadratic; it is 88.5 s now (11.2x the 1M time); see above.
3. **Idle core grew by 0.7 MiB** since before iteration 16. Within noise of the runs in `iteration-15.md` but recorded.
4. **Row pages slowed down with depth. Fixed.** `Store.ListDiff` and `ListDiffWithHashes` continued a page with `span > ? OR (span = ? AND key > ?)`, which SQLite cannot seek on, so each page scanned from the start of the pair: a page at the end of a 1M-row diff took 74 ms and the time grew linearly (a 10M diff would have passed 700 ms). They now use `(span, key) > (?, ?)`; every page takes 0.2 ms. `TestKeysetPageSeeksInsteadOfScanningFromTheStart` fails on the old form. The earlier in-process 17 to 101 ms core figures did not page deep through the store, so they hid this.
5. **Idle app memory.** Measured with `make perf-idle-release` on a release build at `d5fa5be` and, in a scratch worktree, at `7d8a132`: 200.2 against 197.8 MiB combined at 30 s. Both exceed the PRD idle target of 150 MiB for UI plus core, so the +2.4 MiB is the comparison, not the absolute number.
6. **Frame numbers still come from a profile build with a fake repository**, so they cover the widget tree. In the real release app, with a 1M-row diff against the dev PostgreSQL, fast mouse-wheel scrolling over about 5,000 rows showed no blank rows or visible stalls in screenshots. Real 60 fps delivery (raster and presentation times) is not measured and stays open.

## Sync rerun (full `make perf-sync`, after the perf review)

Commit-rate and backlog checks are in the test now, so the 10-minute run was repeated. Not a quiet machine: load averages 3.6 / 2.3 / 1.7 at start, six other containers running (the dev PostgreSQL, MySQL, MariaDB and Mongo plus another session's idle spill-cache PostgreSQL), and OrbStack was using about 95% of a core. Own compose project `qv-perf16`, host ports 25432 and 25434.

| Run | Result | Budget |
|---|---|---|
| 1,000 changes/s, 600 s (599,000 changes) | observed commit and apply 998/s, backlog at stop 200, lag p50 167 ms, p95 272 ms, max 494 ms, RSS +6.0 MiB (33.3 to 39.3) | p95 under 2 s, RSS at most +30 MiB: pass |
| 5,000 changes/s, 120 s | 4,996/s both sides, backlog 0, p95 146 ms, RSS +8.8 MiB | pass |
| 500,000-change backlog | 3.0 s (165,406/s), RSS +22.9 MiB | pass |
| Paused target, 1,000/s, 120 s | retained WAL 2.6 MiB, 18.8 MiB paused, 22.6 MiB after resume (142 bytes per change) | measured, no budget |
| One 200,000-change transaction | 2.4 s, RSS +9.2 MiB | at most +35 MiB: pass |

All budgets passed. The large-transaction figure is far below the +31 MiB above because this run includes the later spill-to-disk change (#166).

## Abort path

`make test-e2e-sync-abort` (`dev/e2e/compare/abort.sh`) runs Gate 2 with `QV_E2E_FAIL_AT=midstream` and `=killed`; after each it checks, outside the test code: non-zero exit, no agent process, no slot or publication on the source, no new `Queravue` keychain account compared with a snapshot taken before (and that some appeared during the run), no `qv-iter16-e2e-*` temp dir. Both cases passed; the cleanup defers missed nothing.
