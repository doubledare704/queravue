// End-to-end: CSV import, grid and CSV export with the real core.
//
//   make test-e2e-transfer          (SQLite file; the docker PostgreSQL too after make db-up)
//
// Imports a CSV into a new table, checks the rows through SQL and the table
// grid, exports the table back to CSV and imports that file, with one bad row
// appended, into an existing table under the skip policy. Connection settings for the
// PostgreSQL run: PG_HOST, PG_PORT, PG_DB, PG_USER, PG_PASSWORD.
import 'dart:async';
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
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/transfer/application/import_state.dart';
import 'package:queravue/features/transfer/application/transfer_capabilities.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';
import 'package:queravue/features/transfer/presentation/export_dialog.dart';
import 'package:queravue/features/transfer/presentation/import_wizard.dart';

String _env(String key, String fallback) =>
    Platform.environment[key] ?? fallback;

const _newTable = 'qv_xfer_new';
const _existingTable = 'qv_xfer_existing';

const _csv = '''
id,name,score,joined
1,Ada,9.5,2026-01-02
2,Grace,,2026-02-03
3,"Linus, T",7,2026-03-04
5,Edsger,8.25,2026-05-06
''';

class _Engine {
  const _Engine(this.label, this.profile, this.schema, {this.password});

  final String label;
  final ConnectionProfile Function(Directory dir) profile;
  final String schema;
  final String? password;
}

Future<void> _pumpUntil(
  WidgetTester tester,
  String what,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 40),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 50));
    if (done()) return;
  }
  fail('timed out waiting for $what');
}

bool Function() _hasText(String text) =>
    () => find.text(text).evaluate().isNotEmpty;

bool Function() _hasKey(Key key) =>
    () => find.byKey(key).evaluate().isNotEmpty;

Future<void> _type(WidgetTester tester, Key key, String text) async {
  final field = find.byKey(key);
  await tester.tap(field);
  await tester.pump();
  await tester.enterText(field, text);
  await tester.pump();
}

Future<void> _scenario(WidgetTester tester, _Engine engine) async {
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dir = Directory.systemTemp.createTempSync('qv_transfer_e2e');
  addTearDown(() => dir.deleteSync(recursive: true));

  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const QueravueApp()),
  );
  await _pumpUntil(
    tester,
    'core connected',
    () => container.read(coreStatusProvider) is CoreConnected,
  );
  await container.read(connectionsControllerProvider.future);

  final connections = container.read(connectionsRepositoryProvider);
  final saved = await connections.create(
    engine.profile(dir),
    password: engine.password,
  );
  addTearDown(() async {
    try {
      await connections.delete(saved.id);
    } catch (_) {}
  });
  await container.read(connectionsControllerProvider.notifier).reload();
  container.read(selectedConnectionProvider.notifier).select(saved.id);
  await tester.pumpAndSettle();

  final session = await tester.runAsync(
    () =>
        container.read(connectionSessionProvider(saved.id).notifier).connect(),
  );
  expect(session, isNotNull, reason: 'is the ${engine.label} database up?');
  final capabilities = TransferCapabilities(session!.capabilities);
  expect(capabilities.loadsTables, isTrue);
  expect(capabilities.canExport, isTrue);

  final queries = container.read(queryRepositoryProvider);
  Future<List<ResultRow>> query(String sql) async {
    final events = await tester.runAsync(
      () => queries
          .execute(ExecuteRequest(sessionId: session.id, text: sql))
          .toList(),
    );
    expect(events!.whereType<ErrorEvent>(), isEmpty, reason: sql);
    return [for (final event in events.whereType<RowsEvent>()) ...event.rows];
  }

  Future<void> dropTables() async {
    await query('DROP TABLE IF EXISTS ${engine.schema}.$_newTable');
    await query('DROP TABLE IF EXISTS ${engine.schema}.$_existingTable');
  }

  await dropTables();
  addTearDown(() async {
    try {
      for (final table in [_newTable, _existingTable]) {
        await queries
            .execute(
              ExecuteRequest(
                sessionId: session.id,
                text: 'DROP TABLE IF EXISTS ${engine.schema}.$table',
              ),
            )
            .toList();
      }
    } catch (_) {}
  });

  final source = File('${dir.path}/people.csv')..writeAsStringSync(_csv);
  final exported = File('${dir.path}/exported.csv');
  final appContext = tester.element(find.byType(Scaffold).first);

  Future<void> openWizard(ImportOrigin origin, File file) async {
    final request = ImportContext(
      connectionId: saved.id,
      sessionId: session.id,
      origin: origin,
      capabilities: capabilities,
    );
    unawaited(
      showDialog<void>(
        context: appContext,
        barrierDismissible: false,
        builder: (_) =>
            ImportWizard(request: request, pickFile: () async => file.path),
      ),
    );
    await _pumpUntil(
      tester,
      'import wizard',
      _hasKey(const Key('import-wizard')),
    );
    await tester.tap(find.byKey(const Key('import-choose-file')));
    await _pumpUntil(tester, 'file preview', _hasText('Ada'));
  }

  // ---- CSV into a new table, skipping the bad row ----
  await openWizard(
    NamespaceOrigin(database: '', schema: engine.schema),
    source,
  );
  expect(find.text('Grace'), findsOneWidget);
  await tester.tap(find.byKey(const Key('import-next')));
  await _pumpUntil(
    tester,
    'target step',
    _hasKey(const Key('import-new-table-name')),
  );
  await _type(tester, const Key('import-new-table-name'), _newTable);
  expect(find.byKey(const Key('import-mapping')), findsOneWidget);
  await tester.tap(find.byKey(const Key('import-next')));
  await _pumpUntil(
    tester,
    'DDL review',
    () => find.textContaining('CREATE TABLE').evaluate().isNotEmpty,
  );
  await tester.tap(find.text('Skip the row'));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(find.byKey(const Key('import-run')));
  await _pumpUntil(
    tester,
    'import report',
    _hasKey(const Key('import-report')),
  );

  expect(find.text('Imported 4 rows'), findsOneWidget);
  expect(find.textContaining('CREATE TABLE'), findsWidgets);
  await tester.tap(find.byKey(const Key('import-close')));
  await tester.pumpAndSettle();

  final imported = await query(
    'SELECT id, name FROM ${engine.schema}.$_newTable ORDER BY id',
  );
  expect(
    [for (final row in imported) '${row[0]}:${row[1]}'],
    ['1:Ada', '2:Grace', '3:Linus, T', '5:Edsger'],
  );

  // ---- the table in the grid ----
  container
      .read(editorTabsProvider.notifier)
      .openTable(saved.id, TableRef(schema: engine.schema, table: _newTable));
  await _pumpUntil(tester, 'table grid', _hasText('Edsger'));
  expect(find.byKey(const Key('grid-export')), findsOneWidget);

  // ---- export the table to CSV ----
  final exportSource = TableExportSource(
    title: _newTable,
    sessionId: session.id,
    table: TableRef(schema: engine.schema, table: _newTable),
  );
  unawaited(
    showDialog<void>(
      context: appContext,
      barrierDismissible: false,
      builder: (_) => ExportDialog(
        source: exportSource,
        pickLocation: (_) async => exported.path,
      ),
    ),
  );
  await _pumpUntil(tester, 'export dialog ready', () {
    final start = find.byKey(const Key('export-start'));
    return start.evaluate().isNotEmpty &&
        tester.widget<FilledButton>(start).onPressed != null;
  });
  await tester.tap(find.byKey(const Key('export-start')));
  await _pumpUntil(tester, 'export finished', _hasText('Export finished'));
  expect(find.textContaining('4 rows'), findsOneWidget);
  await tester.tap(find.byKey(const Key('export-close')));
  await tester.pumpAndSettle();

  final lines = exported.readAsLinesSync();
  expect(lines.first, 'id,name,score,joined');
  expect(lines, hasLength(5));
  expect(lines.where((line) => line.contains('"Linus, T"')), hasLength(1));

  // ---- the exported file plus a bad row into an existing table ----
  final withBadRow = File(
    '${dir.path}/with_bad_row.csv',
  )..writeAsStringSync('${exported.readAsStringSync()}x,Broken,1,2026-04-05\n');
  await query(
    'CREATE TABLE ${engine.schema}.$_existingTable '
    '(id bigint, name text, score text, joined text)',
  );
  await openWizard(
    TableOrigin(TableRef(schema: engine.schema, table: _existingTable)),
    withBadRow,
  );
  await tester.tap(find.byKey(const Key('import-next')));
  await _pumpUntil(
    tester,
    'column mapping',
    _hasKey(const Key('import-mapping')),
  );
  expect(find.byKey(const Key('map-include-3')), findsOneWidget);
  await tester.tap(find.byKey(const Key('import-next')));
  await _pumpUntil(tester, 'review step', _hasKey(const Key('import-run')));
  await tester.tap(find.text('Skip the row'));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(find.byKey(const Key('import-run')));
  await _pumpUntil(
    tester,
    'second report',
    _hasKey(const Key('import-report')),
  );
  expect(find.text('Imported 4 rows'), findsOneWidget);
  expect(find.byKey(const Key('import-report-skipped')), findsOneWidget);
  expect(
    find.descendant(
      of: find.byKey(const Key('import-row-errors')),
      matching: find.text('6'),
    ),
    findsOneWidget,
  );
  await tester.tap(find.byKey(const Key('import-close')));
  await tester.pumpAndSettle();

  final copied = await query(
    'SELECT count(*), min(name), max(name) FROM ${engine.schema}.$_existingTable',
  );
  expect('${copied.single[0]}', '4');
  expect(copied.single[1], 'Ada');
  expect(copied.single[2], 'Linus, T');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'SQLite: CSV import, grid and CSV export',
    timeout: const Timeout(Duration(minutes: 4)),
    (tester) => _scenario(
      tester,
      _Engine(
        'SQLite',
        (dir) => ConnectionProfile(
          name: 'e2e transfer sqlite',
          engineId: 'sqlite',
          params: {
            'path': '${dir.path}/transfer.db',
            'create_if_missing': 'true',
          },
        ),
        'main',
      ),
    ),
  );

  testWidgets(
    'PostgreSQL: CSV import, grid and CSV export',
    timeout: const Timeout(Duration(minutes: 4)),
    (tester) => _scenario(
      tester,
      _Engine(
        'PostgreSQL',
        (_) => ConnectionProfile(
          name: 'e2e transfer postgres',
          engineId: 'postgres',
          params: {
            'host': _env('PG_HOST', '127.0.0.1'),
            'port': _env('PG_PORT', '5432'),
            'database': _env('PG_DB', 'queravue'),
            'user': _env('PG_USER', 'queravue'),
            'sslmode': 'disable',
          },
        ),
        'public',
        password: _env('PG_PASSWORD', 'queravue'),
      ),
    ),
  );
}
