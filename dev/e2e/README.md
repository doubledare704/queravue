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
