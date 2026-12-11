# End-to-end exit tests

Orchestrators that start the real app (Flutter integration tests) against the docker
databases from `dev/docker-compose.yml`. Each uses a throwaway config dir, so a running
desktop app or its agent is never touched. They only read and write scratch databases they
create themselves (`qv_cmp_*`, `qv_sync_*`).

| Target | Directory | What it proves |
|---|---|---|
| `make test-e2e-agent` | `agentexit/` | Iteration 15: the agent runs a scheduled job after the UI is killed |
| `make test-e2e-compare` | `compare/` (`-gate compare`) | Iteration 16 Gate 1: schema diff and migration, data diff 500 / 300 / 700 and sync with deletes, empty re-diffs, equal independent hashes, production target refuses apply without confirmation (PostgreSQL and MongoDB) |
| `make test-e2e-sync` | `compare/` (`-gate sync`) | Iteration 16 Gate 2: PostgreSQL and MongoDB sync jobs on the agent, 50,000 mixed changes with replay deletes, `kill -9` of the agent mid-stream, restart, equal hashes, retained WAL under 64 MiB, no duplicate keys, slot and publication removed with the job |
| `make test-e2e-sync-abort` | `compare/` (`abort.sh`) | Gate 2 abort path: injected failure mid-stream and right after `kill -9`; asserts no agent, slot, publication, scratch keychain item or temp dir is left |

Both Iteration 16 targets finish with a canary check: seeded row values carry a random
`CANARY-<hex>` marker that must not appear in process output, logs, run history or webhook
bodies.

## Services, ports and volumes

- Gate 1: compose services `postgres` (127.0.0.1:5432, volume `postgres`) and `mongo`
  (127.0.0.1:27017, volume `mongo`). Databases `qv_cmp_src` and `qv_cmp_tgt` are dropped and
  recreated on every run (100,000 customers and orders each, plus a view).
- Gate 2: `postgres-logical` (127.0.0.1:5434, volume `postgres-logical`, started by
  `make db-postgres-logical-up`) and `mongo`. Databases `qv_sync_src` and `qv_sync_tgt`.
- The sync gate stores its four scratch connections' passwords in the login keychain (the
  agent is killed and must find them again, so the memory store cannot be used). They are
  deleted at the end of the run, also after a failure.
- The temp dir of a failed run is kept and its path printed.

## CI

`.github/workflows/ci.yml` runs on every pull request, on every push to `main`, nightly at
00:23 UTC, and by hand (Actions → CI → Run workflow). On a pull request the `changes` job
skips the jobs whose area the PR does not touch: `proto/`, core (`core/`, `dev/`, `Makefile`,
`proto/`) and app (`app/`, `proto/`); a change to the workflow runs everything. A skipped
job counts as passed.

| Jobs | Pull request, push to `main` | Nightly | Manual |
|---|---|---|---|
| `proto`, `core`, `core-duckdb` on Linux, `integration` matrix, `compare-sync`, `mongo-oplog-rollover`, `app` (macOS) | yes | yes | yes |
| `core-duckdb` on Windows, `agent-windows`, `connectivity` (engines × direct / TLS / SSH) | | yes | yes |
| `core-duckdb` on macOS, `shell-e2e`, `completion-perf`, `cosmos` | | | yes |

`app` is the only macOS job that starts on its own: its golden images are rendered on macOS
and differ by 1-2% of pixels on Linux. A free account runs at most 5 macOS jobs at a time.
GitHub turns the nightly schedule off after 60 days without activity in the repository;
turn it back on in the Actions tab.

`compare-sync` starts `postgres`, `postgres-logical`, `mysql`, `mariadb`, `mssql` and `mongo`
together, because the cross-engine diff and sync tests need two engines at once, and runs
`dev/run-compare-sync-tests.sh`: compare schema in `internal/api`, `datacompare`, `datasync`,
`schemadiff`, `syncmongo`, `syncpg` and the compare task runner. These tests skip when their
database is down, so the script fails on any skip. Locally: `make test-integration-compare-sync`.

Local only, run before an iteration closes and recorded in `docs/perf/`:

- Gate 1 and Gate 2 (`make test-e2e-compare`, `make test-e2e-sync`) and
  `make test-e2e-sync-abort`: they start the real app, and Gate 2 keeps scratch passwords in
  the macOS keychain.
- UI end-to-end tests (`make test-e2e-*`) and every perf target (`make perf-*`,
  `make test-perf*`, `COMPARE_PERF=1`, `SYNC_PERF=1`).
- `internal/synctunnel` integration tests.
- `TestIntegrationLostSlotsRequireRecopy` (`QV_SYNC_WAL_LOSS_TEST=1`): it needs a disposable
  PostgreSQL server with `max_slot_wal_keep_size=32MB`.
