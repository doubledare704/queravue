# Mock data generator (core)

The core side of ADR 0025. Code: `core/internal/mockdata` (generation, planning) and `core/internal/api/mockdata_service.go` (`MockDataService`). The app side is [Mock data designer (app)](mock-data-app.md). Numbers: [Lane M](perf/iteration-13.md).

## Flow
1. `SuggestMockSpec(session, tables | collections, rows)` returns default rules per column or field path, the targets in load order, any foreign-key cycles, warnings and the list of faker kinds. `rows` defaults to 1,000.
2. `PreviewMock(spec, rows)` generates 20 rows or documents per target by default (200 at most) and writes nothing.
3. `RunMock(spec, confirmed)` generates each target in order and streams it through the connection's `engine.RowLoader` or `engine.DocumentLoader`, the same path import uses. It streams progress about four times a second, one `target_done` per target and a summary.

A session runs one call at a time. A second call while one is running fails with `FAILED_PRECONDITION`. A connection without the loader, or without `schema_inspector` for tables or document sampling for collections, fails with `FAILED_PRECONDITION` too. A connection flagged production gets `CONFIRMATION_REQUIRED` and nothing is written until `confirmed=true`.

## Rules
A `MockColumnRule` is a column name (or a dotted field path for documents), a kind and two modifiers.

| Kind | Produces |
|---|---|
| faker | one of the kinds the core lists: `name`, `email`, `phone`, `city`, `country`, `url`, `uuid`, `ipv4`, `lorem`, `sentence`, `object_id`, … (`en` locale only) |
| sequence | `start`, `start + step`, … |
| int, float, decimal range | uniform in `[min, max]`; decimals have a fixed scale |
| time range | an instant (or a date) between two times |
| weighted values | one of a list, by weight |
| constant | the same value |
| pattern | `#` is a digit, `?` a letter, `\` escapes |
| foreign key | a key of the parent table (below) |
| document, array | nested rules; arrays take a length range and an element rule |
| skip | the column is left out, so the server default or identity applies |

Modifiers: a null ratio, and `unique`. A unique rule retries up to 64 times per value and then fails with `UNIQUE_EXHAUSTED` and the column name. Generated values are remembered as 128-bit digests, not as strings, so 1M unique values stay small. Sequences are unique by construction. `SuggestMockSpec` warns when a unique faker kind cannot reach the row count (for example `name` and `email` stop at about 50,000, `city` at 500). Use `uuid`, a sequence or a pattern for those.

Default rules come from the column's name and type: `email` gets the email kind, `*_at`, `*_time`, `created` and `updated` get a timestamp in the last two years, identity and serial columns are skipped, and the rest follows the type. Mongo rules come from `SampleFieldPaths`, with `_id` as an object id.

## Determinism
Every target and column gets its own random source derived from the seed, the target and the column. The same spec gives the same rows, a preview equals the first rows of a run, and adding a column does not change the others. A faker kind that is not deterministic with a seeded source is written in the package instead.

## Foreign keys
- Targets are ordered parents first from the foreign-key graph (`RelationLister`, capability `schema_graph`). Without it, targets run in the order given and foreign-key columns get no default rule.
- A child draws its keys from the parent's key column. If the parent is in the run, its keys are collected as it is generated, in a compact pool (a million `int64` keys is about 8 MiB). If it is not, or the rule says `from_existing_rows`, the core reads up to 100,000 existing keys with a streaming `SELECT`. A parent with no keys fails the child with a clear error.
- A cycle is reported before anything runs, with its edges and whether each is nullable. It is broken by setting a nullable key to always NULL (`null_ratio = 1`), by taking a key from existing rows, or by leaving a table out.
- A composite foreign key gets no default rule, and its columns are skipped. A composite unique constraint is best effort: the rules see single columns only.

## Batches
A table source returns up to 2,000 rows or about 1 MiB per batch, whichever comes first, so memory does not depend on the row count. The loader commits each batch (see [bulk loading](engines/bulk-loading.md)). Cancelling the call stops the run after the current batch. Targets already finished stay committed and are in the summary.

## Errors
Failures the user can act on are returned in-band as `MockError` with a kind, the target and the column: `PARSE` (a bad rule), `CYCLE`, `UNIQUE_EXHAUSTED`, `CONSTRAINT` (from `engine.KindConstraint`), `CONFIRMATION_REQUIRED`, `AUTH`, `NETWORK`, `TIMEOUT`, `CANCELED`, `UNSUPPORTED`, `SERVER`. Messages never carry generated values or credentials.

## Measured
On the docker databases, 1,000,000 orders with a foreign key to 10,000 customers load into PostgreSQL in about 5.5 s (about 183,000 rows/s), and 1,000,000 documents with a nested document and an array load into MongoDB in about 15.7 s (about 63,500 docs/s). Core RSS peaks 8 to 12 MiB over its baseline. See [Lane M](perf/iteration-13.md#lane-m-mock-data) for the runs and the test that checks them.

## Known gaps
- `en` locale only.
- Composite foreign keys are skipped and composite unique constraints are best effort.
- Throughput is the loader's. Only PostgreSQL and MongoDB are gated; the other engines are recorded in the perf notes.
- There is no cancel RPC: cancelling the call ends the run, and the summary does not reach the app.
