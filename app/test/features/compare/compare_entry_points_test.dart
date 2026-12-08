import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/application/compare_capabilities.dart';
import 'package:queravue/features/compare/application/compare_controller.dart';
import 'package:queravue/features/compare/application/data_compare_controller.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/compare/domain/data_compare_models.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/connections/presentation/connection_sidebar.dart';
import 'package:queravue/features/diagram/presentation/diagram_tab_view.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/tasks/application/schedule_prefill.dart';
import 'package:queravue/features/tasks/application/job_editor_controller.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import '../../support/diagram_harness.dart';
import '../../support/fake_compare.dart';
import '../../support/fake_connections_repository.dart';
import '../../support/fake_diagram.dart';
import '../../support/fake_job_editor.dart';
import '../../support/providers.dart';

const _pair = TablePairConfig(
  source: TableRefModel(database: 'a', schema: 'public', table: 'items'),
  target: TableRefModel(database: 'b', schema: 'public', table: 'items'),
  keyColumns: ['id'],
);

JobEditorHarness _editorWithCompareKind() {
  final h = JobEditorHarness();
  h.editor.capabilitiesValue = const TaskCapabilitiesModel(
    jobKinds: [JobKind.script, JobKind.compare],
    suggestedTimeZone: 'Europe/Kyiv',
  );
  return h;
}

void main() {
  group('Schedule this compare', () {
    testWidgets(
      'the compare tab opens a COMPARE job prefilled from its sides',
      (tester) async {
        final editor = _editorWithCompareKind();
        final h = CompareHarness(extraOverrides: editor.overrides);
        await h.pump(
          tester,
          capabilities: {'compare_schema', 'compare_data', 'tasks'},
        );
        h.container
            .read(compareControllerProvider(compareTabId).notifier)
            .setSource(const CompareSideRef(connectionId: 'c2', database: 'a'));
        h.container
            .read(compareControllerProvider(compareTabId).notifier)
            .setTarget(const CompareSideRef(connectionId: 'c1', database: 'b'));
        await tester.pump();

        await tester.tap(find.byKey(const Key('schedule-compare')));
        await editor.settle(tester);

        expect(find.byKey(const Key('job-editor')), findsOneWidget);
        expect(
          tester
              .widget<CheckboxListTile>(
                find.byKey(const Key('compare-job-schema')),
              )
              .value,
          isTrue,
        );
        final saved = editor.editor.validated.last;
        expect(saved.kind, JobKind.compare);
        expect(saved.connectionId, 'c2');
        expect(saved.compare.targetConnectionId, 'c1');
        expect(saved.compare.sourceDatabase, 'a');
        expect(saved.compare.targetDatabase, 'b');
      },
    );

    testWidgets('the button is hidden without the tasks capability', (
      tester,
    ) async {
      await CompareHarness().pump(tester);
      expect(find.byKey(const Key('schedule-compare')), findsNothing);
    });

    testWidgets('the shortcut schedules and data pairs ride along', (
      tester,
    ) async {
      final editor = _editorWithCompareKind();
      final h = CompareHarness(
        repo: FakeCompareRepository(proposedPairs: [_pair]),
        extraOverrides: editor.overrides,
      );
      await h.pump(
        tester,
        capabilities: {'compare_schema', 'compare_data', 'tasks'},
      );
      h.container
          .read(compareControllerProvider(compareTabId).notifier)
          .setSource(const CompareSideRef(connectionId: 'c2', database: 'a'));
      h.container
          .read(compareControllerProvider(compareTabId).notifier)
          .setTarget(const CompareSideRef(connectionId: 'c1', database: 'b'));
      await h.container
          .read(dataCompareControllerProvider(compareTabId).notifier)
          .proposePairs();
      await tester.pump();

      await _chord(tester, LogicalKeyboardKey.keyS);
      await editor.settle(tester);

      final draft = editor.editor.validated.last;
      expect(draft.compare.data, isTrue);
      expect(draft.compare.pairs, hasLength(1));
      expect(find.text('Data (1 table pairs)'), findsOneWidget);
    });

    testWidgets('the editor shows a prefilled COMPARE job and saves it', (
      tester,
    ) async {
      final editor = _editorWithCompareKind();
      await editor.pumpEditor(
        tester,
        request: JobEditorRequest(
          prefill: compareDraftFromSides(
            name: 'Compare drift',
            source: const CompareSideRef(connectionId: 'c2'),
            target: const CompareSideRef(connectionId: 'c1'),
            schema: true,
            data: false,
          ),
        ),
      );
      expect(find.byKey(const Key('compare-job-target')), findsOneWidget);
      await tester.tap(find.byKey(const Key('job-editor-save')));
      await editor.settle(tester);
      expect(editor.editor.saves.single.draft.compare.targetConnectionId, 'c1');
    });
  });

  group('Compare with…', () {
    testWidgets('the palette shortcut uses the selected connection as source', (
      tester,
    ) async {
      final h = CompareHarness();
      await h.pump(tester);
      await _chord(tester, LogicalKeyboardKey.keyL);
      final state = h.container.read(compareControllerProvider(compareTabId));
      expect(state.source?.connectionId, 'c1');
      expect(state.target, isNull);
    });

    testWidgets('a second pick fills the target', (tester) async {
      final h = CompareHarness();
      await h.pump(tester);
      final ctl = h.container.read(
        compareControllerProvider(compareTabId).notifier,
      );
      ctl.setSource(const CompareSideRef(connectionId: 'c2'));
      await _chord(tester, LogicalKeyboardKey.keyL);
      final state = h.container.read(compareControllerProvider(compareTabId));
      expect(state.source?.connectionId, 'c2');
      expect(state.target?.connectionId, 'c1');
    });

    testWidgets('the connection menu opens the compare tab with that source', (
      tester,
    ) async {
      final repo = FakeConnectionsRepository(
        initial: [
          const ConnectionProfile(id: 'p', name: 'Prod', engineId: 'postgres'),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(repo),
          compareAvailableProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SizedBox(width: 260, child: ConnectionSidebar()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('connection-menu-p')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compare with…'));
      await tester.pumpAndSettle();

      final tab = container.read(editorTabsProvider).tabs.single;
      expect(tab.isCompare, isTrue);
      expect(
        container.read(compareControllerProvider(tab.id)).source?.connectionId,
        'p',
      );
    });

    testWidgets('an open diagram offers Compare for its schema', (
      tester,
    ) async {
      final env = await openDiagram(tester, FakeDiagramRepository(shop));
      expect(find.byType(DiagramTabView), findsOneWidget);
      await tester.tap(find.byKey(const Key('diagram-compare')));
      await tester.pumpAndSettle();

      final tab = env.container
          .read(editorTabsProvider)
          .tabs
          .firstWhere((t) => t.isCompare);
      final side = env.container.read(compareControllerProvider(tab.id)).source;
      expect(side?.connectionId, 'c1');
      expect(side?.schema, 'public');
    });
  });
}

Future<void> _chord(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await tester.pumpAndSettle();
}
