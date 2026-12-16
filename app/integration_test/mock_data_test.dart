// End-to-end: the mock data designer against the docker PostgreSQL and MongoDB.
//
//   make db-up
//   make test-e2e-mock-data
//
// Generates 10,000 related rows into two new PostgreSQL tables and 10,000
// documents into a MongoDB collection through the real core, with the tab
// open on screen. Connection settings: PG_HOST, PG_PORT, PG_DB, PG_USER,
// PG_PASSWORD, MONGO_HOST, MONGO_PORT (defaults match dev/docker-compose.yml).
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/mock_data/application/mock_data_controller.dart';
import 'package:queravue/features/mock_data/domain/mock_models.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/shell/data/shell_repository.dart';
import 'package:queravue/features/shell/domain/shell_models.dart';

import 'support/settle.dart';

String _env(String k, String d) => Platform.environment[k] ?? d;

const _rowsPerTarget = 10000;
const _customers = 'qv_mock_e2e_customers';
const _orders = 'qv_mock_e2e_orders';
const _collection = 'qv_mock_e2e';
const _mongoDatabase = 'queravue';

int _number(String ejson) =>
    int.parse(RegExp(r'\d+').firstMatch(ejson)!.group(0)!);

Future<ProviderContainer> _startApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 950);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const QueravueApp()),
  );
  await pumpUntilServer(
    tester,
    'core connection',
    () async => container.read(coreStatusProvider) is CoreConnected,
  );
  await container.read(connectionsControllerProvider.future);
  return container;
}

Future<SessionInfo> _connect(
  WidgetTester tester,
  ProviderContainer container,
  ConnectionProfile profile, {
  String? password,
}) async {
  final repository = container.read(connectionsRepositoryProvider);
  final saved = await tester.runAsync(
    () => repository.create(profile, password: password),
  );
  addTearDown(() async {
    try {
      await repository.delete(saved!.id);
    } catch (_) {}
  });
  await container.read(connectionsControllerProvider.notifier).reload();
  container.read(selectedConnectionProvider.notifier).select(saved!.id);
  await tester.pumpAndSettle();
  final session = await tester.runAsync(
    () =>
        container.read(connectionSessionProvider(saved.id).notifier).connect(),
  );
  expect(session, isNotNull, reason: 'is the dev database up?');
  return session!;
}

Future<MockDataState> _generate(
  WidgetTester tester,
  ProviderContainer container,
  String connectionId,
  List<TableRef> targets,
) async {
  final tab = container
      .read(editorTabsProvider.notifier)
      .openMockData(connectionId, targets: targets);
  final provider = mockDataControllerProvider(tab.id);
  container.listen(provider, (_, _) {});
  await tester.pump();
  await pumpUntilServer(
    tester,
    'the suggested spec',
    () async => container.read(provider).phase != MockPhase.loading,
  );
  final suggested = container.read(provider);
  expect(suggested.phase, MockPhase.ready, reason: suggested.error);
  expect(suggested.openCycles, isEmpty);
  expect(suggested.fakerKinds, isNotEmpty);

  final controller = container.read(provider.notifier);
  for (final target in suggested.spec.targets) {
    controller.setRows(targetKey(target.target), _rowsPerTarget);
  }
  await pumpUntilServer(
    tester,
    'a preview',
    () async =>
        container.read(provider).previews.length == targets.length &&
        !container.read(provider).previewing,
  );
  expect(container.read(provider).previewFailure, isNull);
  for (final preview in container.read(provider).previews.values) {
    expect(
      preview.rows.length + preview.documents.length,
      greaterThan(0),
      reason: 'the preview has rows or documents',
    );
  }

  await tester.tap(find.byKey(const Key('mock-run')));
  await pumpUntilServer(tester, 'the run to end', () async {
    final run = container.read(provider).run;
    return run != null && !run.running;
  }, timeout: const Duration(minutes: 3));
  await tester.pumpAndSettle();
  return container.read(provider);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'PostgreSQL: 10k rows into two tables with a foreign key',
    timeout: const Timeout(Duration(minutes: 6)),
    (tester) async {
      final container = await _startApp(tester);
      final session = await _connect(
        tester,
        container,
        ConnectionProfile(
          name: 'e2e mock data postgres',
          engineId: 'postgres',
          params: {
            'host': _env('PG_HOST', '127.0.0.1'),
            'port': _env('PG_PORT', '5432'),
            'database': _env('PG_DB', 'queravue'),
            'user': _env('PG_USER', 'queravue'),
            'sslmode': 'disable',
          },
        ),
        password: _env('PG_PASSWORD', 'queravue'),
      );
      expect(
        session.capabilities,
        containsAll(['bulk_load', 'schema_inspector']),
      );
      final connectionId = container.read(selectedConnectionProvider)!;

      Future<List<ResultRow>> query(String sql) async {
        final events = await tester.runAsync(
          () => container
              .read(queryRepositoryProvider)
              .execute(ExecuteRequest(sessionId: session.id, text: sql))
              .toList(),
        );
        final failure = events!.whereType<ErrorEvent>().firstOrNull;
        expect(failure, isNull, reason: 'running: $sql');
        return [for (final e in events.whereType<RowsEvent>()) ...e.rows];
      }

      Future<void> dropTables() async {
        await query('DROP TABLE IF EXISTS $_orders');
        await query('DROP TABLE IF EXISTS $_customers');
      }

      await dropTables();
      addTearDown(() async {
        try {
          await container
              .read(queryRepositoryProvider)
              .execute(
                ExecuteRequest(
                  sessionId: session.id,
                  text:
                      'DROP TABLE IF EXISTS $_orders; DROP TABLE IF EXISTS $_customers',
                ),
              )
              .toList();
        } catch (_) {}
      });
      await query(
        'CREATE TABLE $_customers (id bigint PRIMARY KEY, name text NOT NULL, '
        'email text NOT NULL, city text)',
      );
      await query(
        'CREATE TABLE $_orders (id bigint PRIMARY KEY, '
        'customer_id bigint NOT NULL REFERENCES $_customers (id), '
        'status text NOT NULL, total numeric(12, 2) NOT NULL, '
        'placed_at timestamptz NOT NULL)',
      );

      final state = await _generate(tester, container, connectionId, [
        const TableRef(schema: 'public', table: _orders),
        const TableRef(schema: 'public', table: _customers),
      ]);

      expect(
        state.spec.targets.map((t) => targetName(t.target)),
        [_customers, _orders],
        reason:
            'the parent loads first whatever order the tables were picked in',
      );
      final run = state.run!;
      expect(run.failure, isNull);
      expect(run.succeeded, isTrue);
      expect(run.committedRows, _rowsPerTarget * 2);
      expect(run.targets.every((t) => t.done), isTrue);
      expect(
        find.textContaining('Done: 20,000 rows committed'),
        findsOneWidget,
      );

      expect(
        (await query('SELECT count(*) FROM $_customers')).single.single,
        _rowsPerTarget,
      );
      expect(
        (await query('SELECT count(*) FROM $_orders')).single.single,
        _rowsPerTarget,
      );
      expect(
        (await query(
          'SELECT count(*) FROM $_orders o LEFT JOIN $_customers c '
          'ON c.id = o.customer_id WHERE c.id IS NULL',
        )).single.single,
        0,
        reason: 'every order points at a generated customer',
      );
    },
  );

  testWidgets(
    'MongoDB: 10k documents into a collection',
    timeout: const Timeout(Duration(minutes: 6)),
    (tester) async {
      final container = await _startApp(tester);
      final session = await _connect(
        tester,
        container,
        ConnectionProfile(
          name: 'e2e mock data mongodb',
          engineId: 'mongodb',
          params: {
            'hosts':
                '${_env('MONGO_HOST', '127.0.0.1')}:${_env('MONGO_PORT', '27017')}',
            'replica_set': 'rs0',
          },
        ),
      );
      expect(session.capabilities, contains('document_load'));
      final connectionId = container.read(selectedConnectionProvider)!;
      final shells = container.read(shellRepositoryProvider);
      final shellId = (await tester.runAsync(
        () => shells.openShell(session.id, _mongoDatabase),
      ))!;

      Future<String> shell(String code) async {
        final events = await tester.runAsync(
          () => shells.eval(shellId, code, confirmed: true).toList(),
        );
        final error = events!.whereType<ShellErrorEvent>().firstOrNull;
        expect(error, isNull, reason: 'running: $code');
        return events.whereType<ShellValue>().lastOrNull?.text ?? '';
      }

      await shell('db.$_collection.drop()');
      addTearDown(() async {
        try {
          await shells
              .eval(shellId, 'db.$_collection.drop()', confirmed: true)
              .toList();
        } catch (_) {}
      });
      await shell(
        'db.$_collection.insertOne({name: "Ada Lovelace", '
        'email: "ada@example.com", status: "paid", total: 12.5, '
        'tags: ["first", "sample"], shipping: {city: "London", zip: "N1"}})',
      );

      final state = await _generate(tester, container, connectionId, [
        const TableRef(database: _mongoDatabase, table: _collection),
      ]);

      expect(state.spec.targets.single.rules, isNotEmpty);
      final run = state.run!;
      expect(run.failure, isNull);
      expect(run.succeeded, isTrue);
      expect(run.committedRows, _rowsPerTarget);
      expect(
        find.textContaining('Done: 10,000 rows committed'),
        findsOneWidget,
      );
      expect(
        _number(await shell('db.$_collection.countDocuments()')),
        _rowsPerTarget + 1,
        reason: 'the generated documents and the one the test seeded',
      );
      await shells.closeShell(shellId);
    },
  );
}
