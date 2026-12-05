# Compare and sync spike (iteration 16, PR S1)

Findings only. Code is in `dev/spikes/sync/` (own Go module, not linked into `core/`). Every number below came from a `RESULT:` line of that harness on an Apple Silicon laptop against docker databases.

## Setup differences from the plan

- Compose PostgreSQL is **17.11**, the plan says 16. Replication behaviour was also run on 16.16 and matched.
- Compose runs `wal_level=replica`. Logical replication needs a profile with `wal_level=logical` (see "Compose changes").
- Compose Mongo `rs0` is already a single-node replica set. Nothing to add.
- `pg_hba.conf` already allows replication connections.
- SQL Server ran amd64-emulated. MySQL 8.4.13.

## 1. PostgreSQL: pglogrepl + pgoutput

| Question | Result |
|---|---|
| Slot with exported snapshot and consistent point | Works. `CREATE_REPLICATION_SLOT ... EXPORT_SNAPSHOT` gives a snapshot name and `ConsistentPoint`. Copy under the snapshot, start streaming at the consistent point, no gap, no duplicate. |
| Transaction delivery | pgoutput v1 sends a transaction only after commit. A 100000-row open transaction delivered nothing until commit. Commit order is guaranteed. |
| Throughput | A 200000-row transaction decoded in 396 ms (about 505k changes/s, one goroutine). Decoding is not the bottleneck. |
| Acknowledgement | Acknowledge with `CommitMessage.TransactionEndLSN`, only after the target commit. An unacknowledged transaction is redelivered after reconnect (at-least-once), so apply must be idempotent. |
| Relation messages | Resent on every new connection. Keep the relation cache per connection and drop it on reconnect. |
| DDL | No DDL message. After `ALTER TABLE ADD COLUMN`, a new `Relation` message carries the new column list. A column-set change mid-stream must be handled as a relation change. |
| REPLICA IDENTITY default | Update carries old key only when key columns change. Fine for keyed tables. |
| REPLICA IDENTITY nothing / no primary key | `DELETE` and `UPDATE` on the published table fail on the source: `cannot delete from table ...`. Preflight must refuse such tables. |
| TOAST | Update of a non-key column on rows with big text sends unchanged-TOAST markers (100 of 100). Apply must skip those columns, not write NULL. |
| Slot lag | `restart_lsn` trails `confirmed_flush_lsn` (about 49 MB retained in the test even after full acknowledgement). Retained WAL for the lag guard is `pg_current_wal_lsn() - restart_lsn`, not minus `confirmed_flush`. |
| Idle slot vs `max_slot_wal_keep_size=32MB`, about 200 MB WAL written | `wal_status=lost`, `invalidation=wal_removed`. The slot is dead and cannot resume. Matches the plan's two-layer guarantee. A lost slot means full re-copy. |

## 2. MongoDB change stream

| Question | Result |
|---|---|
| Replica set required | Yes. `setName=rs0`, cluster time present. |
| Scope | A database-level stream saw `create`, `insert`, `drop`. |
| Throughput | 100000 inserts read after the fact: 674 ms (about 148k events/s, decoded as `bson.Raw`). |
| Resume token | Available before any event (post-batch token from `TryNext`), so an idle stream can still checkpoint. |
| Transactions | A 3-document transaction gave 3 events with one `clusterTime`. Events of one commit arrive together, so the "transaction boundary" checkpoint rule needs the cluster time, not the event index. |
| Oplog loss | **Not reproduced.** The oplog (50 MB) did not truncate, and a foreign token or old operation time raised no error. Treat resume errors (codes 286 `ChangeStreamHistoryLost`, 280, 260) as "token unusable, re-copy". Unverified against a real rollover. |

## 3. Replication connection through an SSH tunnel

Tested with `x/crypto/ssh` direct-tcpip plus pgx `DialFunc`/`LookupFunc` (not `internal/netpath`).

- Slot creation, 1000 streamed changes and acknowledgement work through the tunnel.
- 75 s idle on the tunnel survived (server keepalives every 30 s, `wal_sender_timeout` 60 s).
- Killing sshd ends the stream with an error. A new tunnel plus `START_REPLICATION` at the stored position delivered the 10 rows written while down.
- Needs a DNS bypass (`LookupFunc` returning the host name unchanged) so the target host name is resolved by the SSH server, not locally.

## 4. SQLite spill for key diff

WITHOUT ROWID tables `(k blob primary key, h blob)`, journal off, synchronous off, 64 MiB cache.

| Rows per side | Load (both sides) | File size | Classification (3 joins) | Diff table build |
|---|---|---|---|---|
| 1,000,000 | about 1.0 s each side (about 1M rows/s) | 82 MiB, 43.5 B/key | not timed separately | 1.5 s |
| 10,000,000 | 10.7 s and 11.6 s (about 0.9M rows/s) | 805 MiB, 42.2 B/key | 17.3 s | 17.2 s |

- Counts matched the injected differences exactly (10000 only-source, 10000 only-target, 20000 changed).
- Plan for **about 42 bytes per key per side pair**: 10M keys is about 0.8 GiB of disk, which must be in the preflight disk check.
- Cache above 8 to 16 MiB gave no measurable gain on key-ordered loads, so keep the cache small to respect the memory budget.
- Do the classification once into the diff table (one pass of the three joins is enough). Paging the diff table by kind and key is instant.

## 5. Canonical value matrix (raw drivers)

Driver-level only (`pgx`, `go-sql-driver/mysql`, `go-mssqldb`, `modernc sqlite`), because the spike cannot import `core/internal`. The real canonicalizer must be tested again on the engine packages' own scan paths.

| Value | PostgreSQL | MySQL | SQL Server | SQLite |
|---|---|---|---|---|
| decimal(10,2) 1.0 | `"1.00"` | `"1.00"` | `"1.00"` | int 1 |
| decimal scale 5, 1.0 | `"1.00000"` | `"1.00000"` | `"1.00000"` | int 1 |
| NULL | NULL | NULL | NULL | NULL |
| empty string | `""` | `""` | `""` | `""` |
| bool true | bool | int 1 | bool | int 1 |
| timestamptz, +02:00, 9 digits | time, **6 digits** | text, **converted to UTC**, 6 digits | time, 7 digits | text as stored |
| timestamp no zone, 9 digits | time UTC, 6 digits | text, 6 digits | time, 7 digits | text as stored |
| varchar `'abc  '` | kept | kept | kept | kept |
| char(5) `'ab'` | `"ab   "` (padded) | `"ab"` (unpadded) | `"ab   "` (padded) | `"ab"` |
| 4-byte Unicode and accents | exact | exact | exact | exact |
| float -0.0 | -0 | -0 | -0 | **0** (sign lost) |
| float NaN | NaN | NULL (not storable) | NULL (not storable) | NULL |
| JSON `{"b":1,"a":2,"c":1.50}` | jsonb: keys sorted, `1.50` kept | json: keys sorted, `1.5` | text as written | text as written |
| UUID, upper-case input | lower-case text | text as written | **bytes, mixed-endian** | text as written |
| bytes 00ff | bytes | bytes | bytes | bytes |
| bigint max | exact | exact | exact | exact |
| date | time | text | time | time |
| `'a'='A'` | false | **true** | **true** | false |
| `'a'='a '` | false | **true** (PAD SPACE) | **true** | false |

Consequences for the canonical form (ADR 0035 §2):

1. Numbers: compare decimals by value (strip trailing zeros), and refuse to hash a float against a decimal cross-engine unless the user maps the columns as equal-typed.
2. Timestamps: truncate to the common precision of the pair (6 digits when MySQL or PostgreSQL is involved), normalise zoned values to UTC, and treat "text as stored" SQLite values by parsing first.
3. `char(n)`: right-trim both sides before hashing.
4. Floats: hash the bit pattern with -0 folded to 0, NaN folded to NULL only when the other engine cannot store it. Otherwise `NAN_UNSUPPORTED` warning on the pair.
5. JSON: parse and re-encode with sorted keys and normalised numbers, or declare JSON columns "compared as text" with a warning.
6. UUID: parse to 16 bytes in RFC order and hash the bytes.
7. Booleans: map to 0/1.
8. NULL and empty string stay distinct in all four engines.
9. **Key columns under case-insensitive or PAD SPACE collations** (MySQL, SQL Server defaults) match keys that differ on PostgreSQL or SQLite. This confirms the plan's refusal of text keys across engines.

## Amendments to the plan

- ADR 0035 §2: canonical rules above replace the open list.
- ADR 0036: acknowledge with `TransactionEndLSN` after target commit; relation cache per connection; lag guard uses `pg_current_wal_lsn() - restart_lsn`; a lost slot, or a Mongo resume error of 286, 280 or 260, becomes a typed "re-copy required" state, not a crash.
- ADR 0036 §8: spill size model of about 42 bytes per key and cache of 8 to 16 MiB.
- Mongo oplog loss is marked unverified and needs an integration test in PR S2 or later.

## Compose changes (for PR 0)

- Add a `logical` profile or override: `postgres` with `-c wal_level=logical -c max_replication_slots=10 -c max_wal_senders=10`, optionally `-c max_slot_wal_keep_size` for the lag-guard test.
- No change needed for `pg_hba.conf` or Mongo.

## Not covered

- Real Mongo oplog rollover.
- `internal/netpath` tunnel code (the spike used `x/crypto/ssh` directly).
- Matrix through the engine packages' scan paths, MongoDB and Redis values, ClickHouse, Oracle, DuckDB.
- Harness bugs found and fixed during the spike (commit counting, ack position) are in the spike code only.
