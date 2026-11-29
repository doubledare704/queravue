# Mock data designer (app)

The app side of ADR 0025. Code: `app/lib/features/mock_data/`. The core side is `core/internal/mockdata` and `MockDataService`.

## Opening it
- Schema tree: right-click a table or collection, **Generate mock data…**. On a schema or database node it opens the tab empty and asks which tables to add.
- Command palette: **Generate mock data…** (`Cmd/Ctrl+Alt+Shift+M`). From a table or collection tab it starts with that target.
- The tree has no multi-select, so several targets are picked in the **Add…** dialog, which lists the tables or collections the tree has loaded. Expand a schema first to list more.

Gating, from the session's capabilities: tables need `bulk_load` and `schema_inspector`, collections need `document_load`. `schema_graph` decides who orders the targets: with it, `SuggestMockSpec` returns them parents first and the app keeps that order; without it the target list shows move up and down buttons and FK columns get no default rule.

## What the tab does
- **Targets** are listed in load order, each with the rows to generate. Adding a target asks the core for a new suggestion and keeps what was already edited, except that a column that now references a newly added table takes the suggested foreign key.
- **Cycles.** A cycle is open while every foreign key of it is still generated between targets of the spec. The banner names the edges and offers *Set … to NULL* (a nullable edge, `null_ratio = 1`) or *Leave out …* (drops the table from the run). The app recomputes this from the spec after every edit, as the core does before a run, and re-sorts the targets so every parent comes first.
- **Rules.** Each column or top-level field has a rule editor: the kind, its fields, null ratio (a percentage), unique. Faker kinds come from `faker_kinds` of the core. Documents and arrays edit their nested rules in place.
- **Known limit.** *Set … to NULL* sets every foreign key from the child to that parent to always NULL, because `MockCycleEdge` names the constraint, not its columns. A child with two keys to the same parent, one of them `NOT NULL`, gets both set; edit the rule of the one that must stay generated afterwards.
- **Preview** runs `PreviewMock` 400 ms after the last edit; a slower, older response never replaces a newer one.
- **Seed** is an unsigned 64-bit number; *New seed* draws a random one.

## Running
`Generate N rows` runs the spec. A connection flagged production asks first and sends `confirmed`; a core that answers `CONFIRMATION_REQUIRED` for another connection gets the same question once, then one retry. Progress is per target with rows per second. **Cancel** appears 300 ms after the start and also answers `Esc` (the `editor.cancel` action) and the palette entry *Cancel mock data generation*. The core runs one call per session, so previews, suggestions and the run are issued one at a time: a run waits for the preview on the wire.

Cancelling cancels the gRPC call, so the core's own summary never reaches the app. The panel therefore reports from what it saw: targets that sent `target_done` are complete, the target in flight shows the last progress row count as "at least". Progress is throttled to about four events a second, so the real number can be higher. The same holds after a transport error, which also keeps what was seen.

## Saved specs
The disk button saves the spec as `.queravue/mock/<name>.mock.json` in the first workspace root, the way saved diagrams are kept (ADR 0011); the folder button opens one. The file is `{"version": 1, "spec": <proto3 JSON of MockSpec>}`. Opening a spec asks the core for cycles and faker kinds of its targets and keeps the saved rules. Specs hold no credentials and no connection reference, so a file opens on any connection that has the same tables.

## Tests
`app/test/features/mock_data/`: controller tests against a fake repository (rule edits, cycles, run progress, cancel, confirmation), widget tests and goldens for the rule editor and the target list. `app/integration_test/mock_data_test.dart` (`make test-e2e-mock-data`) generates 10,000 rows into two PostgreSQL tables with a foreign key and 10,000 documents into MongoDB against the real core.
