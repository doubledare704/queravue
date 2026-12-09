# ADR 0034 — Schema diff and migration generation

**Status:** Accepted · 2026-12-05 · Implemented in iteration 16 ([compare](../compare.md), exit test `make test-e2e-compare`). Behaviour that differs from the text below is under "Deviations".

## Context
The UI needs to compare two schemas and produce a migration. Related: ADR 0007 (schema model), 0008 (dialects), 0013 (DDL), 0014, 0017 (diagram ordering).

## Decision

1. A schema **snapshot** is a normalised, engine-neutral value: tables with columns, keys, constraints, indexes; names are matched case-insensitively where the dialect folds case. Snapshots are built from bulk catalog reads (one query per kind of object), never one call per table (ADR 0017 §1).
2. `Diff(source, target)` is a **pure function** returning typed changes (`CREATE_TABLE`, `DROP_TABLE`, `ADD_COLUMN`, `DROP_COLUMN`, `ALTER_COLUMN` with the changed properties, key, constraint and index changes), each with a stable id, a risk (`SAFE`, `DESTRUCTIVE`, `LOSSY` for narrowing type changes, `UNSUPPORTED` with the reason), and the objects it was not able to compare. Table-driven tests per dialect.
3. A **migration** is the chosen changes turned into `SchemaChange` steps and given to the existing DDL builder, so the preview equals what runs (ADR 0013 §4). Ordering: drops of foreign keys, drops, alters, creates, adds of foreign keys (reusing the diagram ordering); transactionality is reported as in ADR 0013 §4 (MySQL family, CockroachDB, partial runs).
4. Same dialect family only (D2). Different families are refused with `UNSUPPORTED` and the reason.
5. Mongo: collection set, `listIndexes` specs compared by key and options, validators compared as canonical EJSON plus level and action. The migration is shell text and is applied through `IndexWriter` and `SetValidation`.
6. Equality is semantic where the server normalises (PostgreSQL defaults, `varchar(255)` spellings); each dialect has a `Normalize` that is covered by round-trip tests: apply the migration, re-diff, expect zero.
7. Selecting a subset of changes pulls in the changes they depend on (a foreign key needs its table) and says so.
8. **Views.** Definitions are not compared and no view DDL is generated. One bulk catalog read per dialect lists views present on only one side, shown as "not migrated". Mongo view-type collections (`listCollections` type `view`) get the same treatment and are skipped by the index and validator diffs. A selected change that would break a target view (dropping or altering a column or table it uses) is flagged "breaks view X" and apply needs an acknowledgement; the migration never drops or recreates the view. Dependencies come from `pg_depend`, `VIEW_COLUMN_USAGE` and `sys.sql_expression_dependencies`; on SQLite they are matched best-effort with `sqlsplit.Tokenize` and the warning says "may break". Full view diff is a later ADR.

## Deviations from the proposal
- None yet; S1 findings are already folded into the decisions above.
- No "possible rename" hint was built; a rename is a drop plus an add.
- Reverse direction (target to source) is not built: swap the sides and diff again.
- MySQL family has no `VIEW_COLUMN_USAGE`; view dependencies are matched best-effort from `VIEWS.VIEW_DEFINITION` with `sqlsplit.Tokenize`, like SQLite, and the warning says "may break". SQL Server regular views may list only table-level dependencies; a table-level-only dependency flags every column change as "may break".
- MongoDB adds an optional `CollectionManager` capability (`collection_manager`) so collection listing avoids `SchemaInspector.ListObjects`'s per-collection `EstimatedDocumentCount` fan-out and provides `dryRun`-capable `CreateCollection` and `DropCollection`; `SchemaChange` in `design.proto` gained additive `create_collection`, `drop_collection`, and `set_validation` arms; time-series collections are counted in `unsupported_objects` and capped collection creation/alteration is graded `UNSUPPORTED`.
