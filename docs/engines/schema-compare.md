# Schema compare and migration (iteration 16, PR 2)

`CompareService` (schema half) diffs two connections of the same dialect family and applies the migration to the target. Decisions: ADR 0034.

## Flow
`StartSchemaDiff` opens a short-lived session per side, reads each catalog with `schemadiff.Read` through `schemadiff.FromExecutor` (catalog rows read fully, capped), diffs, and registers the result under a `diff_id` (at most 32 open diffs; the oldest is closed). `BuildMigration` and `ApplyMigration` rebuild the migration from the `diff_id` and the selected ids; the client preview is never trusted. Only source to target is built; for the other direction swap the sides.

## Migration order
`schemadiff.Diff` returns changes in run order: foreign key drops, constraint drops, column drops, table drops, alters, creates, column adds, constraint adds, foreign key adds. `schemamigrate.Close` adds the changes a selection depends on (`depends_on`) and says so. `sqldialect.BuildMigrationDDL` keeps that order (one `BuildDDL` call per run of changes on one table). SQLite and DuckDB rebuild tables for alters, so they get one entry per table through `BuildDiagramDDL`; the target table comes from `SchemaInspector.DescribeTable` for the rebuild.

## Transactions
PostgreSQL, SQL Server and SQLite run the whole migration in one transaction. MySQL and MariaDB commit each DDL statement; a failure at statement k of n reports `executed = k - 1` and the hint that those statements cannot be rolled back. CockroachDB is treated as non-transactional through `DDLTransactionality`.

## Confirmation
Apply refuses with `CONFIRMATION_REQUIRED` and runs nothing when the target connection is production, or any change is destructive or lossy, unless `confirmed`. A change that breaks target views also needs its id in `acknowledged_change_ids`, even when confirmed. If the target changed since the diff, apply returns `CONFLICT`. After any statement ran, the schema cache of every session on the target connection is invalidated, which drops the completion catalog and diagram graphs.

## MongoDB
MongoDB connections (and wire-compatible variants in the `mongodb` family) are read through `CollectionManager.ListCollections`, `IndexManager.ListIndexes`, and `ValidationManager.GetValidation`. Views (`type: "view"`) are reported in `not_migrated`, time-series collections are counted in `unsupported_objects["time_series"]`, and creating capped collections or changing `capped` is reported as `UNSUPPORTED`.

Migrations are built via `dryRun` calls on `CollectionManager`, `IndexWriter`, and `ValidationManager` (no DDL strings) and run sequentially (`transactional: false`) with partial-run reporting on failure. Adding or tightening an enforced `$jsonSchema` validator (`action: "error"`, `level` not `"off"`) is graded `LOSSY`; dropping a collection, dropping an index, or removing a validator is `DESTRUCTIVE`.
