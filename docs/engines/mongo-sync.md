# MongoDB continuous sync

Use MongoDB replica sets for both connections. The source role needs `find` and `changeStream` at database scope, or deployment scope when a job spans source databases. The target role needs permission to upsert and, when replay is enabled, delete documents. Use distinct collections when both connections point to one replica set.

Core captures a resume token before copying. It reuses that starting token if the copy is interrupted. It saves a streaming checkpoint in `tasks.db` after the target's acknowledged transaction, then acknowledges to the source. Replaying a transaction after a crash writes by `_id`. Collection rename mappings, top-level field rename mappings, and ignored fields preserve BSON value types. Reconcile with delete replay requires MongoDB 6.0 or later on the source.

An expired token needs a re-copy. A drop, rename, drop-database event, or invalidated stream stops replication for review. The runner never mirrors DDL. Target triggers, competing writers, and additional unique constraints can interfere with replay. Use a dedicated target when an exact replica is required.

The scheduler holds both saved connections while sync runs. Continuous work and scheduled jobs use separate concurrency limits. Lag above 30 minutes or retained PostgreSQL WAL above the configured limit (1 GiB by default) pauses the job. Core also checks retained WAL at the start of each retry, before opening the target. If an initial copy exceeds the limit, reduce source write activity or raise the limit within the source disk budget before re-copying. Failure notifications use the job's configured failure channels. Paused PostgreSQL jobs keep their slots until explicitly dropped.

PR 11b should call `DropSlot(confirmed=true)` before `DeleteJob`. If cleanup cannot be confirmed, show the warning and offer **Delete anyway**. Direct deletion still tries cleanup and records an orphan when the source cannot be reached. Preflight keeps reporting recorded orphans even if a live scan of the saved connection finds no matching slot.
