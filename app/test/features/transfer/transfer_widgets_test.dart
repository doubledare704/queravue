import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/designer/data/design_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/data/schema_repository.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/table_view/domain/table_models.dart';
import 'package:queravue/features/transfer/application/import_state.dart';
import 'package:queravue/features/transfer/application/transfer_capabilities.dart';
import 'package:queravue/features/transfer/data/transfer_repository.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';
import 'package:queravue/features/transfer/presentation/export_dialog.dart';
import 'package:queravue/features/transfer/presentation/import_mapping_table.dart';
import 'package:queravue/features/transfer/presentation/import_report.dart';
import 'package:queravue/features/transfer/presentation/import_wizard.dart';

import '../../support/builder_golden_comparator.dart';
import '../../support/fake_transfer_repository.dart';

const _people = TableRef(schema: 'public', table: 'people');

class _Schema extends Fake implements SchemaRepository {
  @override
  Future<TableDetails> getTableDetails(
    String sessionId,
    TableRef tableRef, {
    bool refresh = false,
  }) async => TableDetails(
    tableRef: tableRef,
    type: SchemaObjectType.table,
    canEdit: true,
    columns: const [
      ColumnDetails(
        name: 'id',
        typeName: 'bigint',
        kind: ColumnKind.integer,
        nullable: false,
        isPrimaryKey: true,
      ),
      ColumnDetails(
        name: 'name',
        typeName: 'text',
        kind: ColumnKind.text,
        nullable: true,
        isPrimaryKey: false,
      ),
    ],
  );
}

Widget _app(
  Widget child, {
  FakeTransferRepository? repository,
  bool golden = false,
}) => ProviderScope(
  overrides: [
    transferRepositoryProvider.overrideWithValue(
      repository ?? FakeTransferRepository(),
    ),
    schemaRepositoryProvider.overrideWithValue(_Schema()),
    designRepositoryProvider.overrideWithValue(_NoDesign()),
  ],
  child: MaterialApp(
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: Scaffold(
      body: golden
          ? Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: const Key('transfer-golden'),
                child: child,
              ),
            )
          : child,
    ),
  ),
);

class _NoDesign extends Fake implements DesignRepository {}

Future<void> _ioSettle(WidgetTester tester, Finder until) async {
  for (var i = 0; i < 100 && until.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void _size(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _columns = [
  ImportColumnPlan(
    sourceIndex: 0,
    sourceName: 'id',
    kind: ColumnKind.integer,
    targetName: 'id',
  ),
  ImportColumnPlan(
    sourceIndex: 1,
    sourceName: 'full name',
    kind: ColumnKind.text,
    targetName: 'name',
  ),
  ImportColumnPlan(
    sourceIndex: 2,
    sourceName: 'joined',
    kind: ColumnKind.timestamptz,
    targetName: '',
    include: false,
  ),
];

void main() {
  group('export dialog', () {
    testWidgets('lists the formats of the core and writes the file', (
      tester,
    ) async {
      _size(tester, 900, 700);
      final dir = Directory.systemTemp.createTempSync('queravue-export-ui-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final repository = FakeTransferRepository()
        ..formats = const SupportedFormats(
          exportFormats: [TransferFormat.csv, TransferFormat.json],
        )
        ..exportEvents = const [ExportCompleted(rows: 3, bytes: 9)];
      String? suggested;
      await tester.pumpWidget(
        _app(
          ExportDialog(
            source: const TableExportSource(
              title: 'people',
              sessionId: 's1',
              table: _people,
            ),
            pickLocation: (name) async {
              suggested = name;
              return '${dir.path}/$name';
            },
          ),
          repository: repository,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('export-format-csv')), findsOneWidget);
      expect(find.byKey(const Key('export-format-json')), findsOneWidget);
      expect(find.byKey(const Key('export-format-parquet')), findsNothing);
      expect(find.byKey(const Key('export-format-sql')), findsNothing);

      await tester.tap(find.byKey(const Key('export-start')));
      await _ioSettle(tester, find.text('Export finished'));

      expect(suggested, 'people.csv');
      expect(find.text('Export finished'), findsOneWidget);
      expect(find.textContaining('3 rows'), findsOneWidget);
      expect(File('${dir.path}/people.csv').existsSync(), isTrue);
      expect(find.byKey(const Key('export-start')), findsNothing);
    });

    testWidgets('a collection export to CSV asks for field paths', (
      tester,
    ) async {
      useBuilderGoldenComparator();
      _size(tester, 640, 640);
      final repository = FakeTransferRepository()
        ..fieldPaths = ['_id', 'name', 'address.city', 'tags.[]'];
      await tester.pumpWidget(
        _app(
          const ExportDialog(
            source: CollectionExportSource(
              title: 'users',
              sessionId: 's1',
              database: 'app',
              collection: 'users',
            ),
          ),
          repository: repository,
          golden: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('field-path-address.city')), findsOneWidget);
      await tester.tap(find.byKey(const Key('field-path-tags.[]')));
      await tester.pump();
      await tester.tap(find.text('None'));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('export-start')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('All'));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('export-start')))
            .onPressed,
        isNotNull,
      );
      await expectLater(
        find.byType(AlertDialog),
        matchesGoldenFile('goldens/export_dialog_collection.png'),
      );
    });

    testWidgets('a table export says which rows it exports', (tester) async {
      _size(tester, 900, 700);
      await tester.pumpWidget(
        _app(
          const ExportDialog(
            source: TableExportSource(
              title: 'people',
              sessionId: 's1',
              table: _people,
              filter: TableFilter(rawWhere: 'age > 30'),
              sort: [SortClause(column: 'name')],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Rows matching age > 30, sorted by name asc'),
        findsOneWidget,
      );

      await tester.pumpWidget(
        _app(
          const ExportDialog(
            source: TableExportSource(
              title: 'orders',
              sessionId: 's1',
              table: _people,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('The entire table'), findsOneWidget);
    });

    testWidgets('a failed export keeps the settings and shows the error', (
      tester,
    ) async {
      _size(tester, 900, 700);
      final dir = Directory.systemTemp.createTempSync('queravue-export-ui-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final repository = FakeTransferRepository()
        ..exportError = const TransferFailure(
          TransferFailureKind.server,
          'permission denied for table people',
        );
      await tester.pumpWidget(
        _app(
          ExportDialog(
            source: const TableExportSource(
              title: 'people',
              sessionId: 's1',
              table: _people,
            ),
            pickLocation: (name) async => '${dir.path}/$name',
          ),
          repository: repository,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export-start')));
      await _ioSettle(tester, find.text('permission denied for table people'));

      expect(find.text('permission denied for table people'), findsOneWidget);
      expect(find.byKey(const Key('export-start')), findsOneWidget);
    });
  });

  group('mapping step', () {
    testWidgets('maps file columns onto an existing table', (tester) async {
      useBuilderGoldenComparator();
      _size(tester, 760, 260);
      final changes = <String>[];
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 720,
            height: 220,
            child: ImportMappingTable(
              columns: _columns,
              targetKind: ImportTargetKind.existingTable,
              targetColumns: const [
                ColumnDetails(
                  name: 'id',
                  typeName: 'bigint',
                  kind: ColumnKind.integer,
                  nullable: false,
                  isPrimaryKey: true,
                ),
                ColumnDetails(
                  name: 'name',
                  typeName: 'text',
                  kind: ColumnKind.text,
                  nullable: true,
                  isPrimaryKey: false,
                ),
              ],
              onInclude: (i, v) => changes.add('include $i $v'),
              onTargetName: (i, v) => changes.add('target $i $v'),
              onTypeName: (i, v) => changes.add('type $i $v'),
              onNullable: (i, v) => changes.add('nullable $i $v'),
            ),
          ),
          golden: true,
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const Key('transfer-golden')),
        matchesGoldenFile('goldens/mapping_existing_table.png'),
      );

      await tester.tap(find.byKey(const Key('map-include-2')));
      expect(changes, ['include 2 true']);
    });

    testWidgets('edits the columns of a new table', (tester) async {
      useBuilderGoldenComparator();
      _size(tester, 760, 260);
      final changes = <String>[];
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 720,
            height: 220,
            child: ImportMappingTable(
              columns: [
                for (final column in _columns)
                  column.copyWith(
                    targetName: column.sourceName.replaceAll(' ', '_'),
                    include: true,
                    typeName: switch (column.kind) {
                      ColumnKind.integer => 'bigint',
                      ColumnKind.text => 'text',
                      _ => 'timestamptz',
                    },
                  ),
              ],
              targetKind: ImportTargetKind.newTable,
              targetColumns: const [],
              onInclude: (i, v) => changes.add('include $i $v'),
              onTargetName: (i, v) => changes.add('target $i $v'),
              onTypeName: (i, v) => changes.add('type $i $v'),
              onNullable: (i, v) => changes.add('nullable $i $v'),
            ),
          ),
          golden: true,
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const Key('transfer-golden')),
        matchesGoldenFile('goldens/mapping_new_table.png'),
      );

      await tester.enterText(
        find.byKey(const Key('map-type-1')),
        'varchar(80)',
      );
      await tester.tap(find.byKey(const Key('map-nullable-0')));
      expect(changes, ['type 1 varchar(80)', 'nullable 0 false']);
    });
  });

  group('error report', () {
    testWidgets('lists rejected rows with their line numbers', (tester) async {
      useBuilderGoldenComparator();
      _size(tester, 760, 360);
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 720,
            height: 320,
            child: ImportReport(
              committed: 998,
              cancelled: false,
              summary: ImportSummary(
                rowsCommitted: 998,
                rowsSkipped: 2,
                rowErrors: [
                  ImportRowError(
                    line: 17,
                    column: 'joined',
                    message: 'cannot parse as a timestamp',
                  ),
                  ImportRowError(
                    line: 402,
                    column: '',
                    message: 'duplicate key value violates unique constraint',
                  ),
                ],
                ddl: 'CREATE TABLE people (id bigint)',
              ),
            ),
          ),
          golden: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Imported 998 rows'), findsOneWidget);
      expect(find.text('2 rows skipped'), findsOneWidget);
      expect(find.text('402'), findsOneWidget);
      await expectLater(
        find.byKey(const Key('transfer-golden')),
        matchesGoldenFile('goldens/import_error_report.png'),
      );
    });

    testWidgets('a cancelled import says what stays committed', (tester) async {
      _size(tester, 760, 360);
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 720,
            height: 320,
            child: ImportReport(committed: 1000, cancelled: true),
          ),
        ),
      );
      expect(
        find.text('Import cancelled · at least 1000 rows stay committed'),
        findsOneWidget,
      );
    });

    testWidgets('a stopped import shows the failure and the committed rows', (
      tester,
    ) async {
      _size(tester, 760, 360);
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 720,
            height: 320,
            child: ImportReport(
              committed: 500,
              cancelled: false,
              failure: TransferFailure(
                TransferFailureKind.constraint,
                'rows 501-1000 violate a unique constraint',
              ),
            ),
          ),
        ),
      );
      expect(find.text('Import stopped · 500 rows committed'), findsOneWidget);
      expect(
        find.text('rows 501-1000 violate a unique constraint'),
        findsOneWidget,
      );
    });
  });

  group('import wizard', () {
    late Directory dir;
    late File file;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('queravue-wizard-');
      addTearDown(() => dir.deleteSync(recursive: true));
      file = File('${dir.path}/people.csv')
        ..writeAsStringSync('id,name,joined\n1,Ada,2026-01-02\n');
    });

    ImportContext context({bool production = false}) => ImportContext(
      connectionId: 'c1',
      sessionId: 's1',
      origin: const TableOrigin(_people),
      capabilities: const TransferCapabilities({'execute', 'bulk_load'}),
      production: production,
    );

    testWidgets('walks from the file to the report', (tester) async {
      _size(tester, 1000, 800);
      final repository = FakeTransferRepository()
        ..importEvents = const [
          ImportProgressed(rowsCommitted: 2, bytesRead: 30),
          ImportFinished(ImportSummary(rowsCommitted: 2)),
        ];
      await tester.pumpWidget(
        _app(
          ImportWizard(request: context(), pickFile: () async => file.path),
          repository: repository,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('import-next')))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const Key('import-choose-file')));
      await _ioSettle(tester, find.text('Ada'));
      expect(find.text('people.csv · 32 B'), findsOneWidget);
      expect(find.text('timestamptz · timestamptz'), findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);

      await tester.tap(find.byKey(const Key('import-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-mapping')), findsOneWidget);
      expect(find.text('Into public.people'), findsOneWidget);

      await tester.tap(find.byKey(const Key('import-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-error-policy')), findsOneWidget);
      expect(find.textContaining('single'), findsNothing);

      await tester.tap(find.byKey(const Key('import-run')));
      await _ioSettle(tester, find.text('Imported 2 rows'));
      expect(find.text('Imported 2 rows'), findsOneWidget);
      expect(repository.importedPlan?.mappings, hasLength(2));
    });

    testWidgets('a new table is named and reviewed', (tester) async {
      _size(tester, 1000, 800);
      await tester.pumpWidget(
        _app(
          ImportWizard(
            request: ImportContext(
              connectionId: 'c1',
              sessionId: 's1',
              origin: const NamespaceOrigin(database: '', schema: 'main'),
              capabilities: const TransferCapabilities({
                'execute',
                'bulk_load',
              }),
            ),
            pickFile: () async => file.path,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('import-choose-file')));
      await _ioSettle(tester, find.text('Ada'));
      await tester.tap(find.byKey(const Key('import-next')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('import-new-table-name')),
        'fresh',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map-type-0')), findsOneWidget);
      await tester.tap(find.byKey(const Key('import-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-ddl-review')), findsOneWidget);
      expect(find.text('fresh · new table · 3 of 3 columns'), findsOneWidget);
    });

    testWidgets('production needs the confirmation before Import enables', (
      tester,
    ) async {
      _size(tester, 1000, 800);
      await tester.pumpWidget(
        _app(
          ImportWizard(
            request: context(production: true),
            pickFile: () async => file.path,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('import-choose-file')));
      await _ioSettle(tester, find.text('Ada'));
      await tester.tap(find.byKey(const Key('import-next')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('import-next')));
      await tester.pumpAndSettle();

      FilledButton run() =>
          tester.widget<FilledButton>(find.byKey(const Key('import-run')));
      expect(run().onPressed, isNull);
      await tester.tap(find.byKey(const Key('import-confirm-production')));
      await tester.pump();
      expect(run().onPressed, isNotNull);
    });

    testWidgets('a file the core cannot read shows the reason', (tester) async {
      _size(tester, 1000, 800);
      final repository = FakeTransferRepository()
        ..inferred = const InferredFile(
          format: TransferFormat.csv,
          options: FormatOptions(),
          failure: TransferFailure(
            TransferFailureKind.parse,
            'the bytes are not a supported format',
          ),
        );
      await tester.pumpWidget(
        _app(
          ImportWizard(request: context(), pickFile: () async => file.path),
          repository: repository,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('import-choose-file')));
      await _ioSettle(
        tester,
        find.text('the bytes are not a supported format'),
      );

      expect(find.text('the bytes are not a supported format'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('import-next')))
            .onPressed,
        isNull,
      );
    });
  });
}
