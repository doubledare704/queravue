import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/tasks.pbenum.dart'
    as pbenum;
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/table_view/domain/table_models.dart';
import 'package:queravue/features/tasks/data/job_draft_mapper.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/sync_models.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';

void main() {
  const triggers = [
    TriggerModel(
      id: 't1',
      enabled: true,
      kind: TriggerKind.cron,
      expression: '0 2 * * *',
      timeZone: 'Europe/Kyiv',
    ),
  ];
  const policy = PolicyDraft(
    overlap: OverlapChoice.queue,
    timeoutSeconds: 600,
    maxAttempts: 3,
    catchUp: CatchUpChoice.skip,
    catchUpWindowSeconds: 7200,
  );
  const notify = [
    NotifyRuleDraft(
      channelId: 'desk',
      events: {NotifyEvent.failure, NotifyEvent.missed},
    ),
  ];

  JobDraft roundTrip(JobDraft d) => draftFromProto(draftToProto(d));

  test('a script from a workspace file keeps file, writes flag, triggers, policy and rules', () {
    final back = roundTrip(
      const JobDraft(
        id: 'j1',
        version: 3,
        name: 'Report',
        connectionId: 'c1',
        triggers: triggers,
        policy: policy,
        notify: notify,
        script: ScriptDraft(
          rootId: 'ws',
          path: 'reports/a.sql',
          fromFile: true,
          allowWrites: true,
        ),
      ),
    );
    expect(back.script.fromFile, isTrue);
    expect(back.script.path, 'reports/a.sql');
    expect(back.script.allowWrites, isTrue);
    expect(back.version, 3);
    expect(back.triggers.single.timeZone, 'Europe/Kyiv');
    expect(back.policy.overlap, OverlapChoice.queue);
    expect(back.policy.maxAttempts, 3);
    expect(back.policy.catchUp, CatchUpChoice.skip);
    expect(back.notify.single.events, {
      NotifyEvent.failure,
      NotifyEvent.missed,
    });
  });

  test('an inline script is kept as text', () {
    final back = roundTrip(
      const JobDraft(
        name: 'x',
        script: ScriptDraft(inlineText: 'SELECT 1'),
      ),
    );
    expect(back.script.fromFile, isFalse);
    expect(back.script.inlineText, 'SELECT 1');
  });

  test('an export of a filtered table round-trips filter, sort and format', () {
    final back = roundTrip(
      const JobDraft(
        name: 'e',
        kind: JobKind.export,
        export: ExportDraft(
          source: TableSourceDraft(
            table: TableRef(schema: 'public', table: 'orders'),
            columns: ['id', 'total'],
            filter: TableFilter(
              root: FilterGroup(
                conditions: [
                  FilterCondition(
                    column: 'total',
                    op: FilterOp.greaterThan,
                    values: ['10'],
                  ),
                ],
              ),
            ),
            sort: [SortClause(column: 'id', direction: SortDirection.desc)],
          ),
          format: TransferFormat.parquet,
          outputRootId: 'out',
          nameTemplate: '{job}-{date}.{ext}',
          keepLastN: 7,
        ),
      ),
    );
    final source = back.export.source! as TableSourceDraft;
    expect(source.table.table, 'orders');
    expect(source.columns, ['id', 'total']);
    expect(source.filter.root.conditions.single.op, FilterOp.greaterThan);
    expect(source.filter.root.conditions.single.values, ['10']);
    expect(source.sort.single.direction, SortDirection.desc);
    expect(back.export.format, TransferFormat.parquet);
    expect(back.export.keepLastN, 7);
    expect(back.export.nameTemplate, '{job}-{date}.{ext}');
  });

  test('a collection export keeps its field paths', () {
    final back = roundTrip(
      const JobDraft(
        name: 'e',
        kind: JobKind.export,
        export: ExportDraft(
          source: CollectionSourceDraft(
            database: 'shop',
            collection: 'orders',
            filterEjson: '{"a":1}',
            fieldPaths: ['a.b'],
          ),
        ),
      ),
    );
    final source = back.export.source! as CollectionSourceDraft;
    expect((source.database, source.collection), ('shop', 'orders'));
    expect(source.fieldPaths, ['a.b']);
    expect(source.filterEjson, '{"a":1}');
  });

  test('an import into a new table keeps columns, mapping and policies', () {
    final back = roundTrip(
      const JobDraft(
        name: 'i',
        kind: JobKind.import,
        import: ImportDraft(
          inputRootId: 'in',
          path: 'orders.csv',
          target: NewTableTarget(TableRef(schema: 'public', table: 'orders'), [
            NewTableColumn(
              name: 'id',
              typeName: 'bigint',
              kind: ColumnKind.integer,
              nullable: false,
            ),
          ]),
          mappings: [ColumnMapping(0, 'id')],
          errorPolicy: ImportErrorPolicy.skip,
          maxRowErrors: 50,
          missingFile: MissingFileChoice.skip,
        ),
      ),
    );
    final target = back.import.target! as NewTableTarget;
    expect(target.table.table, 'orders');
    expect(target.columns.single.kind, ColumnKind.integer);
    expect(back.import.mappings.single.targetColumn, 'id');
    expect(back.import.errorPolicy, ImportErrorPolicy.skip);
    expect(back.import.missingFile, MissingFileChoice.skip);
  });

  test('interval and once triggers keep their instants', () {
    final at = DateTime.utc(2027, 1, 2, 3);
    final back = roundTrip(
      JobDraft(
        name: 't',
        triggers: [
          TriggerModel(
            id: 'a',
            enabled: true,
            kind: TriggerKind.interval,
            everySeconds: 900,
            at: at,
          ),
          TriggerModel(id: 'b', enabled: false, kind: TriggerKind.once, at: at),
        ],
      ),
    );
    expect(back.triggers[0].everySeconds, 900);
    expect(back.triggers[1].kind, TriggerKind.once);
    expect(back.triggers[1].enabled, isFalse);
    expect(back.triggers[1].at!.toUtc(), at);
  });

  test('the proto carries the job kind and only the matching spec', () {
    final proto = draftToProto(const JobDraft(name: 'e', kind: JobKind.export));
    expect(proto.kind, pbenum.JobKind.JOB_KIND_EXPORT);
    expect(proto.hasExport(), isTrue);
    expect(proto.hasScript(), isFalse);
  });

  test('a sync job keeps its lag limit', () {
    final back = roundTrip(
      const JobDraft(
        name: 'Orders sync',
        kind: JobKind.sync,
        sync: SyncDraft(
          sourceConnectionId: 'c2',
          targetConnectionId: 'c1',
          lagLimitSeconds: 5400,
        ),
      ),
    );
    expect(back.sync.lagLimitSeconds, 5400);
  });

  test(
    'the lag limit field parses minutes or m:ss within 1 minute to 24 h',
    () {
      expect(parseLagLimit(''), 0);
      expect(parseLagLimit(' 90 '), 5400);
      expect(parseLagLimit('1:59'), 119);
      expect(parseLagLimit('1440'), 86400);
      for (final bad in [
        '14400',
        '0',
        '0:59',
        '1.5',
        '90s',
        '1:5',
        '1:60',
        '-1',
      ]) {
        expect(parseLagLimit(bad), isNull, reason: bad);
      }
      expect(formatLagLimit(0), '');
      expect(formatLagLimit(5400), '90');
      expect(formatLagLimit(119), '1:59');
      expect(formatLagLimit(3605), '60:05');
    },
  );
}
