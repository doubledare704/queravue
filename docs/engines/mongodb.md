# MongoDB

One package, `core/internal/engine/mongo`, built on the official `go.mongodb.org/mongo-driver/v2`. It serves three engine ids that share all code and differ only in form defaults and connection options:

| id | Server | Page |
|---|---|---|
| `mongodb` | MongoDB 6/7/8, Atlas, self-hosted | this page |
| `cosmosdb-mongo` | Azure Cosmos DB for MongoDB | [cosmosdb.md](cosmosdb.md) |
| `documentdb` | DocumentDB (documentdb.io, Amazon DocumentDB) | [documentdb.md](documentdb.md) |

Design: [ADR 0009](../adr/0009-document-model.md) and [ADR 0023](../adr/0023-gridfs.md). The engine declares `connect`, `schema_inspector`, `document_store`, `shell`, `index_manager`, `stats`, `validation`, `schema_graph`, and `gridfs`. SQL mode translates read-only queries through the document and shell capabilities.

## Connecting
Fields: hosts (comma list), SRV, replica set, default database, user, password (keychain only), auth source, auth mechanism (`default`, `SCRAM-SHA-256`, `SCRAM-SHA-1`, `MONGODB-X509`), TLS, CA file, client certificate + key, allow invalid certificates, direct connection, read preference.

Or paste a URI (`mongodb://`, `mongodb+srv://`): it is split into the fields above and the password goes to the keychain. `mongodb+srv` is not resolved while parsing, only on connect.

```text
mongodb://app@localhost:27017/?replicaSet=rs0
mongodb+srv://app@cluster0.example.mongodb.net/?authSource=admin
mongodb://x509user@host:27017/?tls=true&authMechanism=MONGODB-X509&tlsCertificateKeyFile=/path/client.pem
```

## Behaviour
- **Tree:** databases → collections and views. Time-series and capped collections are marked. `system.*` collections are hidden. Counts are estimates from collection metadata.
- **Documents** travel as canonical Extended JSON v2, so every BSON type survives a round trip (`Int32` stays `Int32`, `Date` stays `Date`). Filter, sort and projection also accept relaxed EJSON. Documents from the editor must be canonical: a bare number is rejected with a message naming `$numberInt`, `$numberLong` and `$numberDouble`.
- **Query bar:** filter, sort, projection, skip, limit; parse errors point at the failing character. Results stream in batches of at most 500 documents and about 2 MiB; paging re-queries with skip/limit. 1M documents stream in about 4 s with the core heap growing by about 3 MB. A failed query clears the previous page; the query bar keeps its text.
- **Editing:** insert, replace and field update. Edits send the document as loaded; if the stored document changed meanwhile the write is refused with a conflict that carries the current document (reload, or overwrite). The check is compare-then-guarded-write, not a single atomic operation, so two writers racing inside the same few milliseconds can still lose an update.
- **Production connections** require a confirmation for deletes (enforced in the core).
- **Cancel:** every find is cancellable; the server cursor is closed.

## SQL mode

Right-click a database or collection and choose **Query with SQL**, or use **Open SQL mode** in the command palette (⌘/Ctrl+Shift+G). The editor completes collection names and sampled document fields as you write a read-only `SELECT`. The **Generated MQL** pane updates as you type and lets you copy the shell code or Extended JSON. Click a warning to jump to its location in SQL. If translation fails, the editor underlines the error and marks the previous MQL as stale.

**Preview** fetches up to 20 documents. **Run** (⌘/Ctrl+Enter) opens paged results in the table, tree, and JSON views. Press **Esc** to cancel. An aggregate translation can be imported with **Open in pipeline builder**. See [ADR 0022](../adr/0022-mongo-sql-mode.md#6-semantics-are-shown-not-hidden) for the differences between SQL and MongoDB semantics.

## Shell
The shell runs mongosh-style JavaScript on an embedded goja runtime in the core (ADR 0010). It works on MongoDB, DocumentDB and Cosmos DB connections and needs no `mongosh` install. Variables, functions and `let`/`const` persist between runs of one shell. Write one command per line or several statements per run; the value of the last expression becomes the result.

**The shell tab.** A connection whose engine reports the `shell` capability gets a terminal button in the tab strip (⌘/Ctrl+⇧+T, or *New Mongo shell tab* in the palette); no engine ids are checked in the UI. The editor highlights JavaScript. ⌘/Ctrl+Enter, or *Run*, runs the selection, or the whole buffer when nothing is selected. The output pane shows print lines (log, info, warn and error in different colors), values and documents in shell style (`NumberLong("5")`, `ISODate("…")`), write results, and errors. Clicking an error moves the caret to its line and column in the editor. If the last expression is a cursor (`db.users.find()`, `db.users.aggregate([…])`), the result opens in the same table, tree and JSON views as a collection tab, with paging (20 to 500 per page); it is read-only. *Cancel* appears after 300 ms of running (Esc does the same). Every run is recorded in the query history. A script saved to the workspace opens here again from the workspace panel (see [workspace.md](../workspace.md)).

**Production connections.** A destructive call (see Safety below) stops before anything changes and the app shows a dialog naming the operation and the connection. *Run on production* re-runs the same script with the operation allowed; *Cancel* leaves everything as it was.

**Supported**
- Globals: `db`, `use name` / `use("name")`, `show dbs`, `show collections`, `print`, `printjson`, `tojson`, `console.log/info/warn/error`, `sleep(ms)`.
- Database: `getSiblingDB`, `getName`, `getCollection`, `getCollectionNames`, `runCommand`, `adminCommand`, `stats`, `version`, `serverStatus`, `createCollection`, `dropDatabase`.
- Collections: `db.users`, `db['my-coll']`, `db.a.b`, with `find`, `findOne`, `countDocuments`, `estimatedDocumentCount`, `distinct`, `aggregate`, `insertOne/Many`, `updateOne/Many`, `replaceOne`, `deleteOne/Many`, `findOneAndUpdate/Replace/Delete`, `bulkWrite`, `createIndex`, `getIndexes`, `dropIndex`, `drop`, `renameCollection`, `stats`.
- Cursors: `limit`, `skip`, `sort`, `project`/`projection`, `batchSize`, `hint`, `maxTimeMS`, `toArray`, `forEach`, `map`, `hasNext`, `next`, `tryNext`, `count`, `size`, `itcount`, `pretty`, `explain`, `close`.
- BSON: `ObjectId`, `ISODate`, `Date`, `NumberInt`, `NumberLong`, `NumberDecimal`, `UUID`, `BinData`, `Timestamp`, `MinKey`, `MaxKey`, `Double`, regex literals. All round-trip exactly through canonical EJSON.

**Results.** A scalar or a document is returned as EJSON. A write returns the mongosh-shaped object (`acknowledged`, `insertedId`, `matchedCount`, ...). If the last expression is an unconsumed cursor (`db.users.find(...)`, `db.users.aggregate(...)`), nothing is read by the shell: the UI gets a cursor handle and pages it. `toArray()` is capped by the output limit (8 MiB per run by default) and fails with `OUTPUT_LIMIT` beyond it; `forEach` and `next` hold one batch and retain nothing: iterating 1M documents peaks about 63 MiB of core heap above its start and returns to it afterwards (see [perf/iteration-6.md](../perf/iteration-6.md)).

**Differences from mongosh**
- Synchronous API: no `await`, `Promise`-returning driver methods or callbacks. goja runs ES5.1 plus most of ES6; newer syntax is a syntax error.
- No `require`, `load`, `process`, file system, network or timers; they fail with `UNSUPPORTED`. `sleep` is cancellable.
- Integral doubles that fit an Int32 are written back as Int32 (as in the Node driver); `Double(2)` forces a double. `NumberLong` has no arithmetic beyond `toNumber()`.
- `print` and `printjson` use the legacy shell style (`ObjectId("…")`, `NumberLong("…")`, `ISODate("…")`), not Node's `util.inspect`.
- `insertOne`/`insertMany` do not modify the document you pass in. `cursor.map` returns the same cursor with the mapper attached.
- A cursor result is a replayable query: paging re-runs it with `skip`/`limit`. A `$out`/`$merge` pipeline runs once, when `aggregate` is called.
- Not implemented: sessions and transactions, change streams, `getMongo`, user and role helpers, `db.collection.help()`, `Symbol`, `DBRef`, `Code`.

**Safety.** The shell stops with `CONFIRMATION_REQUIRED` (nothing changes) before `deleteMany({})`, `drop`, `updateMany` with an empty filter, `$out`/`$merge`, and `runCommand`/`adminCommand` with a write command on connections flagged production. `dropDatabase` asks on every connection. The UI re-runs the script with `confirmed` after the user agrees. A gated call cannot be caught with `try/catch`.

**Limits and cancel.** Cancelling interrupts the running script, including a tight loop, and the server operation in flight. A timeout per run is optional and off by default.

## Indexes and statistics
The core lists, creates and drops indexes (`IndexService`) and reports `collStats` figures (`StatsService`); see [ADR 0012](../adr/0012-indexes-and-stats.md).
- **List:** `listIndexes` with key kinds (ascending, descending, hashed, text, 2dsphere), unique, the partial filter as canonical EJSON, and `sparse`, `expireAfterSeconds`, `hidden` and `collation` as options. Usage comes from `$indexStats` (operations and the time counting started) and sizes from `collStats.indexSizes`; either is shown as unavailable when the server rejects it.
- **Create and drop** run `createIndexes` and `dropIndexes`. A dry run returns the same call as shell text. The `_id` index cannot be dropped. Dropping always needs confirmation; creating needs it on production connections.
- **Statistics:** estimated documents, storage size, total index size, and extras (uncompressed size, average document size, index count, reusable storage). Servers that reject `collStats` return an `UNSUPPORTED` error (codes 59, 115 and 238), which the UI reports instead of failing.

## Validation
The core reads and replaces a collection's validator (`ValidationService`, capability `validation`); see [ADR 0013](../adr/0013-ddl-table-design-and-validation.md).
- **Read:** the validator as canonical EJSON, with `validationLevel` (off, moderate, strict) and `validationAction` (error, warn) from the collection options.
- **Write:** `collMod` with the validator, level and action. Empty validator text removes the rule. A dry run returns the command as shell text. Syntax errors in the validator return `INVALID` with a UTF-16 position into the text; the server's own rejection of a schema comes back as the server's message. Production connections need confirmation.
- **Start from sample:** uses the same 100-document sample as the table view. It never applies anything, asks before replacing text you wrote, and says how many documents it read (and when it had to fall back to the first documents).
- The validator is parsed as relaxed EJSON, so plain numbers such as `"minimum": 0` are accepted.

## GridFS
The core browses, uploads, downloads, renames and deletes GridFS files (`GridFsService`, capability `gridfs`); see [ADR 0023](../adr/0023-gridfs.md).
- **Bucket discovery:** scans a database for matching `<name>.files` and `<name>.chunks` collection pairs (views, `system.*` collections, and unpaired `.files` or `.chunks` collections are ignored). Reports an estimated file count (`EstimatedDocumentCount`) and best-effort `total_bytes` via `$group` `$sum` when the estimated count is at most 10,000.
- **Listing & content type:** `ListFiles` streams `<bucket>.files` in batches with relaxed EJSON `filter` and `sort`, `skip`, `limit`, and `max_time_ms` (default 30,000 ms). `content_type` reads `metadata.contentType` and falls back to the deprecated top-level `contentType` field written by tools such as `mongofiles`.
- **Streaming download & ranged reads:** `Download` sends the `GridFsFile` header first, then bytes in chunks of at most 1 MiB, bounded by optional `offset` and `length`. Reads from `offset == 0` use `GridFSBucket.OpenDownloadStream`; reads with `offset > 0` query `<bucket>.chunks` starting at chunk `offset / chunkSize` directly instead of skipping earlier chunks. Missing, out-of-order, or mismatched-length chunks are reported in-band as `CORRUPT`.
- **Streaming upload, replace & cancel:** `Upload` streams chunks directly into `GridFSBucket.OpenUploadStream` (custom `chunk_size_bytes` must stay under 16 MiB). When `replace_id_ejson` is set, the replaced file is deleted after the new file commits. Cancelling an upload or failing the input stream aborts and removes any chunks already written for that upload (using a fresh cleanup context so an already-cancelled RPC context never strands chunks).
- **Safety & errors:** connections flagged `production` require `confirmed=true` for `DeleteFile` and replacing `Upload` (`CONFIRMATION_REQUIRED`, nothing changed); `RenameFile` and new uploads need no confirmation. Unknown sessions return gRPC `NOT_FOUND`; sessions without `gridfs` return `FAILED_PRECONDITION`.
- **Memory & throughput:** 1 GiB round-trips keep live core heap flat at `17.5 MiB` during upload and `17.1 MiB` during download, returning to `0.6–0.7 MiB` afterwards; see [perf/iteration-12.md](../perf/iteration-12.md).

## SQL mode (translator)
`core/internal/mongosql` turns one `SELECT` into a `find` or an `aggregate` ([ADR 0022](../adr/0022-mongo-sql-mode.md)). A statement without joins, grouping, aggregates, `DISTINCT` or computed columns stays a `find`; everything else is a pipeline.

Stage order of a pipeline: `$match` (WHERE conditions that read only the FROM collection) → `$lookup` + `$unwind` per JOIN → `$match` (rest of WHERE) → `$group` (+ `$addFields` for `COUNT(DISTINCT)`) → `$match` (HAVING) → `$addFields` (computed columns) → `$sort` → `$replaceWith` / `$project` → `$skip` → `$limit`. `$sort` runs before the final `$project` so `ORDER BY` can use fields that are not selected; after `$group` it addresses the group key (`_id.key`) and accumulator fields, which is how aliases, ordinals and aggregates work in `ORDER BY`.

- **Aggregates:** `COUNT(*)` is `$sum: 1`; `COUNT(f)` sums 1 where `f` is neither null nor missing; `COUNT(DISTINCT f)` is `$addToSet` followed by `$size` of the set without null; `SUM`, `AVG`, `MIN`, `MAX` map to the accumulators of the same name. The same aggregate used twice shares one accumulator.
- **DISTINCT** is a `$group` on the selected fields. It cannot be combined with `GROUP BY`, `HAVING` or aggregates, and not with `*`.
- **Computed columns** (`+ - * /`) need an alias and run as `$add`, `$subtract`, `$multiply`, `$divide`. In `WHERE` and `HAVING` a condition with arithmetic, or a comparison of two fields, is written as `$expr`.
- **JOIN:** `INNER` and `LEFT` only. A single `a.x = b.y` is `$lookup` with `localField` and `foreignField`; any other `ON` (several conditions, a non-equality, a literal) is `$lookup` with `let` and a `pipeline` holding `$match` and `$expr`. An unqualified field belongs to the FROM collection; a field of a joined table lives under its alias, so `SELECT c.name` yields `{c: {name}}` unless it has an alias.
- **Not supported:** `RIGHT`, `FULL`, `CROSS` and `NATURAL` joins, `USING`, `GROUP BY` expressions, `SUM(DISTINCT …)`, `*` next to columns, grouped `*`, subqueries, CTEs, `UNION`, window functions, writes.

### Where SQL and MQL differ (each has a warning and a corpus case)
- `IS NULL` also matches a missing field; `<>`, `NOT IN` and `NOT LIKE` also match null and missing.
- `=` and `IN` on an array field match when any element matches.
- Range comparisons do not cross BSON type brackets: `age > 30` skips `"40"`.
- `LIKE` is an anchored, escaped `$regex`; `ILIKE` adds `i`.
- `ORDER BY` sorts null and missing first (ascending).
- `COUNT(f)` ignores null and missing. `SUM` over no numbers is `0` (SQL: `NULL`). An aggregate without `GROUP BY` over no documents returns no row (SQL: one row).
- `GROUP BY` and `DISTINCT` put null and missing values into one group.
- `/` always returns a double. An operand that is null or missing makes the result null. A string operand makes the server reject the query.
- Comparisons inside `$expr` rank null and missing below every value, so `a * 2 < 10` also matches documents where `a` is null or missing.
- `JOIN` with a single equality matches a null or missing key with null or missing keys of the other collection (a `$lookup` rule); a compound `ON` compares with `$eq`, where null equals null but missing equals nothing.
- A compound `ON` uses `$lookup` with `let` and `pipeline`, which older DocumentDB and Cosmos DB servers reject.

### Corpus and differential test
`core/internal/mongosql/testdata/corpus` holds one `.sql` and one `.mql.json` golden per case (`go test ./internal/mongosql -update`, then review the diff). `testdata/comparable.txt` lists the cases the differential test runs on both the docker Mongo and in-memory SQLite over one flat fixture without nulls; results are compared as multisets, or as sequences for the cases marked `ordered`. A key missing from a Mongo document counts as NULL, because a `LEFT JOIN` without a match yields exactly that. `semantics_integration_test.go` asserts each difference above against the real server.
```bash
docker compose -f dev/docker-compose.yml up -d --wait mongo
cd core && go test -count=1 -tags=integration ./internal/mongosql/...
```

## Explain plans
Capability `explain` (MongoDB and DocumentDB); design in ADR 0026, shared notes in [explain-plans.md](explain-plans.md).
- The target's `command` is `find`, `aggregate`, `count`, `distinct`, `update` or `delete`, and `body_json` holds its arguments: `filter`, `projection`, `sort`, `skip`, `limit`, `hint` for find; `pipeline` for aggregate; `filter` for count; `key` and `filter` for distinct; `filter`, `update`, `multi`, `upsert` for update; `filter` and `multi` for delete.
- Estimate runs the `explain` command with `queryPlanner`, Analyze with `executionStats`. Explaining `update` and `delete` never writes, so Analyze of them needs no confirmation.
- The winning plan (or, for Analyze, `executionStages`) becomes the tree. `nReturned` and `executionTimeMillisEstimate` are the actual rows and time, `keysExamined` and `docsExamined` the `io` string. `rejectedPlans` fill `Plan.Rejected`.
- Aggregations: the `$cursor` plan is the leaf and each later stage a parent (`$group`, `$sort`, `$lookup`, ...). Slot-based stages (`group`, `nlj`, `ixseek`, ...) of an `executionStats` reply are read by their lower-case names.
- On mongos, a find has a `SHARD_MERGE` root and `Plan.Shards` holds each shard's plan (`winningPlan.shards`, or `executionStages.shards` for Analyze). An aggregation has a `Merge on mongos` root (plus the `mergerPart` stages) and one plan per entry of `shards`.
- Findings: `COLLSCAN` over a large collection is `FULL_SCAN_LARGE`, a filter no index leads with is `NO_INDEX_FOR_FILTER` (`filter_columns` lists the top-level fields of the filter), and a `SORT` over more than 100,000 documents, or one with `usedDisk`, is `SORT_SPILL`. An estimate has no row counts, so it carries no sort finding.
- `allPlansExecution` is not requested; it adds trial statistics of the rejected plans and costs another run.

## Limitations
- Table view columns come from a sample of 100 documents (`$sample`, with a fallback to the first documents).
- Kerberos, LDAP and AWS IAM authentication are not exposed.

## Testing
```bash
docker compose -f dev/docker-compose.yml up -d --wait mongo
docker compose -f dev/docker-compose.yml --profile seed up mongo-seed    # users, orders, 1M events
cd core && go test -tags=integration ./internal/engine/mongo/... ./internal/shell/... ./internal/api/...
```
The shell's snippet corpus lives in `core/internal/shell/testdata/corpus`: each `name.js` has a `name.out` transcript produced by a real server. After changing shell behaviour on purpose, regenerate with `go test -tags=integration ./internal/shell -run TestSnippetCorpus -update` and review the diff. `make test-docdb` also runs a shell smoke test on the DocumentDB service.
Auth, TLS and X.509 are covered by unit tests only: the dev server runs without authentication.
