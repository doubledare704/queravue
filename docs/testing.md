# Testing

## Unit and widget tests
- Core: `make test-core` (`go test -race ./...`). Integration tests: `make test-integration`, against the docker databases. The DuckDB engine is built only with `-tags duckdb` (cgo): `make test-core-duckdb`, see `docs/engines/duckdb.md`.
- App: `make test-app` (`flutter test`), with fake repositories in `app/test/support/`.

## End-to-end tests (real app and core)
`app/integration_test/` runs the macOS app with the real core. Start them through `make` (`make test-e2e-diagram-design`, `make test-e2e-panels`, …), which builds the core and sets the environment they need.

### Why the window must stay visible
In the live test binding, every `tester.pump` asks the engine for a frame and waits until the engine draws it. macOS draws no frames for a hidden window (verified by hiding the app mid-run), and likely none for one fully covered or on a sleeping display, so the pump never returns. The run then fails after the test timeout with `'!_expectingFrame': is not true`.

This was the hang first blamed on `pumpAndSettle` in Iteration 9. A probe showed the app schedules no frames once it is idle, so `pumpAndSettle` has nothing to wait for. Hiding the app during a run made the next pump hang every time.

`flutter test -d macos` cannot always bring the app forward ("Failed to foreground app"). With `QUERAVUE_E2E=1` the app (`app/macos/Runner/MainFlutterWindow.swift`) does it itself:
- comes to the front;
- floats its window above other windows, on every Space, including over a full-screen app;
- unhides itself if hidden;
- holds an activity that stops App Nap and display sleep.

The Makefile targets and the CI jobs set the variable. The app ignores it otherwise.

Still seen once, before the window joined every Space: a few panel runs took 1 to 2.5 minutes instead of 5 s, one of them past the 3-minute timeout. The display was on (another app held a video wake lock), so the likely cause is a full-screen app on another Space. If a run is much slower than usual, check that the app window is on screen.

### Waiting in a test
- `settle(tester)` in `integration_test/support/settle.dart` is `pumpAndSettle` that fails after 20 s with the likely reason, instead of hanging for the whole timeout. Use it after taps and other UI-only steps.
- `pumpAndSettle` does not wait for calls to the core: it returns as soon as no frame is scheduled. Wait for those explicitly:
  - when the result shows in the UI, use a per-file `_pumpUntil` with a condition on providers or widgets;
  - when only the core knows it, use `pumpUntilServer` with an async check.

## Docker Compose profiles
A plain `make db-up` (`docker compose -f dev/docker-compose.yml up -d --wait`) starts the 11 default single-node databases. Optional profiles add extra seeds, network paths, and multi-node topologies without changing the default footprint:

| Profile | Start / Stop | Default ports | Purpose |
|---|---|---|---|
| `postgres-replica` | `make db-postgres-replica-up` / `db-postgres-replica-down` | `5432`, `5433` | PostgreSQL primary (`pg_stat_statements` preloaded) + streaming hot-standby replica (`pg_stat_replication` / `pg_stat_wal_receiver`). |
| `mongo-rs3` | `make db-mongo-rs3-up` / `db-mongo-rs3-down` | `27021`–`27023` | 3-member MongoDB replica set (`rs3`) with one hidden delayed secondary (`secondaryDelaySecs: 5`), seeded `queravue.items`, and host-resolvable `localhost` member names for failover / `rs.stepDown()` tests. |
| `mongo-sharded` | `make db-mongo-sharded-up` / `db-mongo-sharded-down` | `27030` | Sharded MongoDB cluster (`cfgRS`, `shard1RS`, `shard2RS`, `mongos`) with `config.settings` `chunksize` set to `1` MiB and `queravue.events` sharded across both shards. |
| `redis-cluster` | `make db-redis-cluster-up` / `db-redis-cluster-down` | `7000`–`7002` | 3-master Redis Cluster (`amd64` image) for cluster slot and topology tests. |
| `seed` | `docker compose -f dev/docker-compose.yml --profile seed up <service>` | — | One-shot loaders for `mongo-seed`, `redis-seed`, and `mssql-seed` (plus grants for the `queravue` SQL Server login). |
| `large-schema` | `docker compose -f dev/docker-compose.yml --profile large-schema up postgres-large-seed` | — | Loads the 500-table `large` schema into `postgres` for completion and diagram budgets. |
| `documentdb` | `make db-only DB=documentdb` / `make test-docdb` | `10260` | DocumentDB Local gateway with self-signed TLS. |
| `tls` / `ssh` | `dev/tls/gen.sh`, `--profile tls` / `--profile ssh` | `5443`, `3316`, `27018`, `9441`, `2222` | TLS-enabled variants and SSH bastion for `dev/run-connectivity-cell.sh`. |

MySQL and PostgreSQL init scripts (`dev/seed/mysql/`, `dev/seed/postgres/init/`) run only on a fresh volume; drop and recreate `queravue-dev_mysql` or `queravue-dev_postgres` if upgrading an existing local volume to pick up new grants or extensions. The same applies to the non-ASCII table names in the MySQL and MariaDB seeds: volumes created before they were loaded as utf8mb4 keep double-encoded names (`cafÃ©`) until `queravue-dev_mysql` / `queravue-dev_mariadb` are recreated.

## Release-build memory
`make perf-idle-release` builds the macOS release app with `app/perf/release_memory_main.dart`, runs a scripted scenario against the real core and the seeded docker Mongo (idle, connection, GridFS preview and transfers, SQL mode tab) and prints app and core RSS and footprint per checkpoint. Read footprint, not RSS: see `docs/perf/iteration-12.md`.
