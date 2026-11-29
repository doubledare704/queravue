# ADR 0024 — Import and export

**Status:** Accepted · 2026-11-29 (proposed 2026-11-27)

## Context
Iteration 13 adds import and export of CSV, TSV, JSON, NDJSON, SQL dumps and Parquet, and a mock data generator (ADR 0025) that needs the same fast insert path. Files can be gigabytes, so neither core nor app may hold a whole file or result. Related: ADR 0003 (capabilities), ADR 0006 (result spool), ADR 0008 (dialects), ADR 0009 (EJSON, production confirmation), ADR 0019 (DuckDB behind a build tag), ADR 0023 (bytes over gRPC).

## Decision

### 1. Bytes travel over gRPC; the app owns the filesystem
Export is a server stream: a header, byte chunks of at most 1 MiB, then a summary. Import is a stream from the app: a header, then chunks, with progress and the summary streamed back. The app reads and writes files through its open and save dialogs. The GridFS upload transport (`app/lib/core_client/gridfs_upload.dart`) becomes one byte-upload helper that both use. Rejected, as in ADR 0023 §3: core reading or writing paths sent by the UI.

### 2. Formats live in core
A new package `core/internal/dataformat` holds streaming readers and writers. Readers yield batches of typed `engine.Value` rows; writers consume them. Neither holds more than one batch.
- CSV and TSV: RFC 4180 quoting, configurable delimiter, quote and null text, header on or off, UTF-8 with an optional BOM. Other encodings fail with a clear error.
- JSON array and NDJSON: SQL rows as objects keyed by column name; Mongo documents as relaxed or canonical EJSON (ADR 0009).
- SQL dump (export): `INSERT` statements in the target dialect via `sqldialect`, multi-row where the dialect allows it, with an optional `CREATE TABLE`.
- Parquet: §3.

`results.Formatter` moves behind the same writer interface, so copy and export share one encoder. Clipboard output retains its original line endings, null representation and JSON layout.

Delimited files reserve the unquoted null token for NULL. Quoting that token preserves it as text, including a quoted empty string when the null token is empty. Delimited readers yield text and NULL so the import mapping can apply the destination types after sampling. Inference treats fixed-point numbers as decimals, widens a numeric column to float when the sample contains exponent notation representable as a float, and reports incompatible kinds as text with a warning. JSON strings remain text except when they match UUIDs or timestamps. JSON readers use an explicit column list or the sorted keys of the first object. Missing keys yield NULL. For sparse files with keys that first appear in later objects, supply a column list for the fields to import. JSON file exports suffix duplicate names without taking names already present in the result. Relaxed EJSON readers normalize documents to canonical EJSON for the Mongo loader.

### 3. Parquet through embedded DuckDB
Core opens a private in-memory DuckDB instance per Parquet transfer, separate from any user connection. It sets `memory_limit` and a `temp_directory` inside the spool directory (ADR 0006), so large files spill to disk instead of growing RSS. `read_parquet` and `COPY … TO` need paths, so only core-owned temporary files are used, never a path from the UI:
- Import: core spools the uploaded bytes to a temp file, streams `SELECT * FROM read_parquet(<temp>)` with the bounded DuckDB streaming from iteration 10, feeds the target's loader, and deletes the file.
- Export: core appends source rows into a DuckDB temp table, runs `COPY … TO <temp> (FORMAT parquet)`, streams the file, and deletes it.

PR 4 measured the export memory (docs/perf/iteration-13.md, Lane F) and changed three details. The instance is backed by a file in the temporary directory instead of `:memory:`, which keeps table data out of resident memory. The appender is flushed every 2,048 rows, because it otherwise buffers about 200,000 rows natively. DuckDB runs on one thread. Even so, its resident memory is about 25 MiB beyond the 60 MiB budget of the other formats.

DuckDB is linked only with the `duckdb` build tag (ADR 0019); release builds have it. `TransferService.ListFormats` reports the formats of this build, and the UI hides Parquet when it is missing. A C++ crash takes core down and core restarts, as ADR 0019 accepts. Nested Parquet types are rejected in v1.

### 4. Export sources
- A spooled result by `result_id`, read from the spool, not the server.
- A whole table with an optional filter and sort, as a streaming `SELECT` that is not spooled.
- A Mongo collection with filter, projection and sort via `Find`. For CSV the user picks field paths (suggested by `SampleFieldPaths`); nested values are written as EJSON text.

### 5. Import targets
- An existing table, with a column mapping and coercion into the column's value kind.
- A new table, whose columns are inferred from a sample. Its `CREATE TABLE` is built by `sqldialect` and reviewed before it runs, as in the designer.
- A Mongo collection: JSON or NDJSON as EJSON; CSV rows as flat documents with opt-in type inference.

`InferImport` sniffs the format, columns, types and a preview from the first bytes; `Import` then runs with the mapping.

### 6. Batches, errors and cancel
Rows commit per batch by default. A single transaction is available where the engine supports it. On a bad row the import stops (default) or skips it and reports up to N errors with line and column. Cancel stops after the current batch and reports the committed count; committed batches are never silently rolled back.

Format readers target batches of at most 500 rows and about 1 MiB. A record above the batch target travels alone, including in SQL dumps. The configurable single-record ceiling defaults to 64 MiB. Readers report malformed data after delivering any preceding good rows, so a caller can either stop or request the next batch. Transport and cancellation errors stop the current batch immediately. Recovery follows record boundaries. If an unterminated quoted field or JSON array element makes the rest of the stream ambiguous, the reader reports the incomplete record. Error lines and byte columns start at one, and absolute byte offsets start at zero.

### 7. SQL script import
A `.sql` file runs statement by statement through an incremental `sqlsplit` over the stream and stops at the first error with its line. Engine-native dump formats (`pg_dump` `COPY … FROM stdin` blocks, `mysqldump`-specific syntax) are out of scope.

### 8. Bulk loading capabilities
- `bulk_load` → `engine.RowLoader.LoadRows(ctx, target, columns, source)` for tables.
- `document_load` → `engine.DocumentLoader.LoadDocuments(ctx, database, collection, source)` for collections.

Sources are pull iterators of batches, so back-pressure is natural. Stats come back together with an error, so a partial load is reported. Batches are sized in bytes, not rows (the iteration 12 lesson). Each engine uses its native path: pgx `CopyFrom` (Postgres, CockroachDB), bulk copy (SQL Server), batch insert (ClickHouse), the appender (DuckDB), multi-row `INSERT` sized to `max_allowed_packet` (MySQL), array binding (Oracle), a prepared insert in a transaction (SQLite), and unordered `InsertMany` (Mongo variants). Import and mock data have no other insert path.

### 9. Safety
Import into a connection flagged production needs `confirmed=true`, otherwise `CONFIRMATION_REQUIRED` and nothing changes (ADR 0009 §8). A new-table import shows its DDL first. Row data is never logged.

### 10. Errors
Failures the user can act on are in-band `TransferError`: PARSE, MAPPING, CONSTRAINT, CONFIRMATION_REQUIRED, AUTH, NETWORK, TIMEOUT, CANCELED, UNSUPPORTED, SERVER. Unknown sessions or results are gRPC `NOT_FOUND`; a session without the needed capability is `FAILED_PRECONDITION`.

## Deviations from the proposal
What shipped in iteration 13 differs from the text above in these ways. Behaviour is in [Import and export](../import-export.md).
- **Parquet export misses the memory gate (accepted).** The export peaks 63 to 67 MiB over the baseline against the 60 MiB gate of the other formats, because loading DuckDB the first time costs about 23 MiB of resident memory before a row arrives and `memory_limit` barely moves the peak. It is accepted as a known gap and the test allows Parquet 25 MiB more than the other formats (`parquetRSSAllowanceMiB`). The 1 GiB CSV import and the CSV, NDJSON and SQL exports stay inside 60 MiB. Parquet import has no memory measurement yet. Measurements: docs/perf/iteration-13.md, Lane F.
- **No `single_transaction` (§6).** The loaders commit per batch and none can span batches, so a request for it is rejected as `UNSUPPORTED` and the UI does not offer it.
- **No dry run for a new table's DDL (§5, §9).** `ImportSummary.ddl` returns the DDL that ran. The app previews the same columns before the import with `SchemaDesignService.PreviewDDL`. A real dry run needs a proto field.
- **Skip policy retries by row.** Under SKIP, a batch the server rejects for a constraint is retried row by row so that only the bad rows are skipped and reported.
- **Cancel is cancelling the call (§6).** A client that has cancelled cannot receive a summary, so the app reports "at least N rows stay committed" from the last progress event.
- **CSV into a collection** writes text fields; there is no opt-in type inference yet (§5).
- **Byte helper.** The GridFS upload transport became `app/lib/core_client/grpc_stream.dart` (`bidirectionalGrpcCall`, `clientStreamingGrpcCall`) rather than keeping the `gridfs_upload.dart` name (§1).
- **Loader coverage.** All engines in §8 have a loader. ClickHouse reports `LoadStats.Rows` as rows in the blocks the server accepted, because its native protocol sends no inserted-row count.
- **App.** A table export from the table tab has no filter or sort yet.

## Consequences
- New `TransferService` in `transfer.proto`; protocol version 13 (shared with ADR 0025).
- Memory stays bounded for any file size, at the cost of a copy through gRPC. Parquet also costs temporary disk of up to about twice the file size.
- Parquet needs a DuckDB build; default developer builds lack it.
- Scheduled exports (iteration 15) will need a decision on a core-owned export directory.
