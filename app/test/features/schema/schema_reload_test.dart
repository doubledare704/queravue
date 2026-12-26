import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/editor/application/query_run.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/application/schema_controller.dart';
import 'package:queravue/features/schema/data/schema_repository.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';

import '../../support/fake_query_repository.dart';
import '../../support/fake_schema_repository.dart';

class _Session extends ConnectionSessionController {
  _Session() : super('c1');

  @override
  ConnectionSessionState build() => const ConnectionSessionState(
    session: SessionInfo(
      id: 'tree',
      product: 'SQLite',
      version: '3',
      capabilities: {'execute'},
    ),
  );
}

class _Schema extends FakeSchemaRepository {
  List<String> tables = ['old'];
  int refreshes = 0;

  @override
  Future<List<String>> listDatabases(
    String sessionId, {
    bool refresh = false,
  }) async => ['main'];

  @override
  Future<List<String>> listSchemas(
    String sessionId, {
    String? database,
    bool refresh = false,
  }) async => ['main'];

  @override
  Future<List<SchemaObject>> listObjects(
    String sessionId, {
    String? database,
    String? schema,
    bool refresh = false,
  }) async => [
    for (final t in tables)
      SchemaObject(name: t, type: SchemaObjectType.table),
  ];

  @override
  Future<void> refreshSchema(String sessionId, [TableRef? tableRef]) async =>
      refreshes++;
}

SummaryEvent _summary({required bool schemaChanged}) => SummaryEvent(
  statementIndex: 0,
  rowsAffected: 0,
  rowsSpooled: 0,
  duration: Duration.zero,
  notices: const [],
  truncated: false,
  hasRows: false,
  schemaChanged: schemaChanged,
);

void main() {
  test('only a schema change reloads the tree, keeping its state', () async {
    final schema = _Schema();
    final query = FakeQueryRepository();
    final c = ProviderContainer(
      overrides: [
        schemaRepositoryProvider.overrideWithValue(schema),
        queryRepositoryProvider.overrideWithValue(query),
        connectionSessionProvider('c1').overrideWith(_Session.new),
      ],
    );
    addTearDown(c.dispose);
    c.listen(schemaTreeProvider('c1'), (_, _) {});
    c.listen(queryRunProvider('t1'), (_, _) {});
    final tree = c.read(schemaTreeProvider('c1').notifier);
    final run = c.read(queryRunProvider('t1').notifier)..bind('c1');
    await pumpEventQueue();
    await tree.toggleExpand('table:main.old');
    tree.setFilter('o');

    query.script = [_summary(schemaChanged: false)];
    await run.run(text: 'select 1');
    await pumpEventQueue();
    expect(schema.refreshes, 0);

    schema.tables = ['old', 'created'];
    query.script = [_summary(schemaChanged: true)];
    await run.run(text: 'create table created(id integer)');
    await pumpEventQueue();

    var s = c.read(schemaTreeProvider('c1'));
    expect(schema.refreshes, 1);
    expect(s.childrenByKey['schema:main']!.map((n) => n.label), [
      'old',
      'created',
    ]);
    expect(s.expandedKeys, {'schema:main', 'table:main.old'});
    expect(s.childrenByKey['table:main.old'], isNotEmpty);
    expect(s.filterText, 'o');

    schema.tables = ['created'];
    await run.run(text: 'drop table old');
    await pumpEventQueue();

    s = c.read(schemaTreeProvider('c1'));
    expect(s.childrenByKey.containsKey('table:main.old'), isFalse);
    expect(s.error, isNull);
  });
}
