import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/data/schema_repository.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/designer/data/design_repository.dart';
import 'package:queravue/features/table_view/domain/table_models.dart';
import 'package:queravue/features/tasks/application/schedule_prefill.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';
import 'package:queravue/features/tasks/presentation/schedule_flows.dart';
import 'package:queravue/features/transfer/application/import_state.dart';
import 'package:queravue/features/transfer/application/transfer_capabilities.dart';
import 'package:queravue/features/transfer/data/transfer_repository.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';
import 'package:queravue/features/transfer/presentation/export_dialog.dart';
import 'package:queravue/features/transfer/presentation/import_wizard.dart';
import 'package:queravue/features/workspace/domain/workspace_models.dart';

import '../../support/fake_job_editor.dart';
import '../../support/fake_task_manager.dart';
import '../../support/fake_transfer_repository.dart';

const _orders = TableRef(schema: 'public', table: 'orders');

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
    ],
  );
}

class _NoDesign extends Fake implements DesignRepository {}

void main() {
  late JobEditorHarness h;

  setUp(() => h = JobEditorHarness());

  Future<void> pump(
    WidgetTester tester,
    Widget Function(BuildContext) home, {
    Set<String> capabilities = const {'tasks', 'agent'},
    FakeTransferRepository? transfer,
  }) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final base = h.overrides();
    TaskStatusStub.initial = connectedWith(capabilities);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...base,
          transferRepositoryProvider.overrideWithValue(
            transfer ?? FakeTransferRepository(),
          ),
          schemaRepositoryProvider.overrideWithValue(_Schema()),
          designRepositoryProvider.overrideWithValue(_NoDesign()),
        ],
        child: MaterialApp(
          home: Scaffold(body: Builder(builder: home)),
        ),
      ),
    );
    await h.settle(tester);
  }

  group('prefill builders', () {
    test('a table export keeps columns, filter and sort', () {
      final draft = exportDraftFromSource(
        const TableExportSource(
          title: 'orders',
          sessionId: 's',
          connectionId: 'c2',
          table: _orders,
          columns: ['id'],
          sort: [SortClause(column: 'id')],
        ),
        const ExportSettings(format: TransferFormat.ndjson),
      )!;
      expect(draft.connectionId, 'c2');
      expect(draft.kind, JobKind.export);
      expect(draft.export.format, TransferFormat.ndjson);
      final source = draft.export.source! as TableSourceDraft;
      expect(source.columns, ['id']);
      expect(source.sort.single.column, 'id');
    });

    test('a result export or one without a connection cannot be scheduled', () {
      const settings = ExportSettings(format: TransferFormat.csv);
      expect(
        exportDraftFromSource(
          const ResultExportSource(title: 'r', resultId: 'x'),
          settings,
        ),
        isNull,
      );
      expect(
        exportDraftFromSource(
          const TableExportSource(title: 't', sessionId: 's', table: _orders),
          settings,
        ),
        isNull,
      );
    });

    test('a tab script uses its selection, then its file, then its text', () {
      final tab = EditorTab(id: 't', connectionId: 'c2', title: 'q.sql');
      addTearDown(tab.controller.dispose);
      tab.controller.text = 'SELECT 1';
      expect(scriptDraftFromTab(tab).script.inlineText, 'SELECT 1');
      final file = const FilePath('ws', 'reports/q.sql');
      final bound = scriptDraftFromTab(tab, boundFile: file);
      expect(bound.script.fromFile, isTrue);
      expect(bound.script.path, 'reports/q.sql');
      expect(bound.name, 'q.sql');
    });

    test('an import plan keeps format, mapping and policy', () {
      final draft = importDraftFromPlan(
        connectionId: 'c2',
        fileName: 'orders.csv',
        plan: const ImportPlan(
          sessionId: 's',
          format: TransferFormat.csv,
          options: FormatOptions(),
          target: ExistingTableTarget(_orders),
          mappings: [ColumnMapping(0, 'id')],
          errorPolicy: ImportErrorPolicy.skip,
          maxRowErrors: 20,
        ),
      );
      expect(draft.kind, JobKind.import);
      expect(draft.import.path, 'orders.csv');
      expect(draft.import.mappings.single.targetColumn, 'id');
      expect(draft.import.maxRowErrors, 20);
    });
  });

  group('export dialog', () {
    Future<void> openDialog(WidgetTester tester, {Set<String>? caps}) => pump(
      tester,
      (_) => ExportDialog(
        source: const TableExportSource(
          title: 'orders',
          sessionId: 's',
          connectionId: 'c2',
          table: _orders,
        ),
      ),
      capabilities: caps ?? const {'tasks', 'agent'},
      transfer: FakeTransferRepository()
        ..formats = const SupportedFormats(
          exportFormats: [TransferFormat.csv, TransferFormat.json],
        ),
    );

    testWidgets('Schedule… opens the editor prefilled from the dialog', (
      tester,
    ) async {
      await openDialog(tester);
      await tester.tap(find.byKey(const Key('export-format-json')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('export-schedule')));
      await h.settle(tester);

      expect(find.byKey(const Key('job-editor')), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Export orders'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'orders'), findsOneWidget);
      final ctrl = find.byKey(const Key('export-job-format-json'));
      expect(tester.widget<ChoiceChip>(ctrl).selected, isTrue);
    });

    testWidgets('a core without tasks offers no Schedule…', (tester) async {
      await openDialog(tester, caps: const {'agent'});
      expect(find.byKey(const Key('export-schedule')), findsNothing);
    });
  });

  group('import wizard', () {
    testWidgets('Schedule… on the review step prefills the job', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('queravue-sched-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/people.csv')
        ..writeAsStringSync('id,name\n1,Ada\n');
      await pump(
        tester,
        (_) => ImportWizard(
          request: const ImportContext(
            connectionId: 'c2',
            sessionId: 's1',
            origin: TableOrigin(_orders),
            capabilities: TransferCapabilities({'execute', 'bulk_load'}),
          ),
          pickFile: () async => file.path,
        ),
      );
      await tester.tap(find.byKey(const Key('import-choose-file')));
      for (var i = 0; i < 100 && find.text('Ada').evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.tap(find.byKey(const Key('import-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-schedule')), findsNothing);
      await tester.tap(find.byKey(const Key('import-next')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('import-schedule')));
      await h.settle(tester);
      expect(find.byKey(const Key('job-editor')), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Import people.csv'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('import-path')), findsOneWidget);
      expect(find.widgetWithText(TextField, 'people.csv'), findsOneWidget);
    });
  });

  group('script and workspace entry points', () {
    testWidgets('a workspace file opens the editor bound to that file', (
      tester,
    ) async {
      late WidgetRef captured;
      await pump(
        tester,
        (_) => Consumer(
          builder: (context, ref, _) {
            captured = ref;
            return TextButton(
              key: const Key('go'),
              onPressed: () => scheduleWorkspaceFileFlow(
                context,
                ref,
                const FilePath('ws', 'nightly/report.sql'),
              ),
              child: const Text('go'),
            );
          },
        ),
      );
      await captured.read(connectionsControllerProvider.future);
      captured.read(selectedConnectionProvider.notifier).select('c2');
      await tester.tap(find.byKey(const Key('go')));
      await h.settle(tester);

      expect(find.widgetWithText(TextField, 'report.sql'), findsOneWidget);
      expect(find.byKey(const Key('script-path')), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'nightly/report.sql'),
        findsOneWidget,
      );
    });

    testWidgets('New job… opens an empty editor on the selected connection', (
      tester,
    ) async {
      late WidgetRef captured;
      await pump(
        tester,
        (_) => Consumer(
          builder: (context, ref, _) {
            captured = ref;
            return TextButton(
              key: const Key('go'),
              onPressed: () => newJobFlow(context, ref),
              child: const Text('go'),
            );
          },
        ),
      );
      await captured.read(connectionsControllerProvider.future);
      captured.read(selectedConnectionProvider.notifier).select('c2');
      await tester.tap(find.byKey(const Key('go')));
      await h.settle(tester);
      expect(find.text('New job'), findsOneWidget);
      expect(find.text('Pg'), findsWidgets);
    });
  });
}
