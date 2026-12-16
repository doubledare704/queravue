import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/explain/presentation/plan_tab.dart';
import 'package:queravue/features/explain/presentation/plan_tree.dart';
import 'package:queravue/features/workspace/domain/workspace_models.dart';

import '../../support/fake_query_repository.dart';
import '../../support/shell_workspace_fakes.dart';
import 'plan_fixture.dart';
import 'plan_golden.dart';

class _Connected extends CoreStatusController {
  @override
  CoreStatus build() => const CoreConnected(
    CoreInfo(version: '0.1.0-dev', protocolVersion: 6, capabilities: {'query'}),
  );
}

const _frame = Key('plan-frame');

Future<ProviderContainer> _pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final query = FakeQueryRepository();
  final container = ProviderContainer(
    overrides: [
      ...shellOverrides(
        shell: FakeShellRepository(),
        workspace: FakeWorkspaceRepository(
          files: {
            'plans/orders.plan.json': sqlPlanFile().encode(),
            'plans/orders-2.plan.json': sqlPlanFile().encode(),
          },
        ),
        query: query,
      ),
      coreStatusProvider.overrideWith(_Connected.new),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: HomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
  container.read(selectedConnectionProvider.notifier).select('c2');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Workspace'));
  await tester.pumpAndSettle();
  expect(query.openSessions, 0);
  return container;
}

void main() {
  testWidgets(
    'a plan file opened from the workspace tree shows a read-only plan tab',
    (tester) async {
      final container = await _pumpApp(tester);
      await tester.tap(find.byKey(const Key('ws-row-plans')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ws-row-plans/orders.plan.json')));
      await tester.pumpAndSettle();

      final tab = container.read(editorTabsProvider).tabs.single;
      expect(tab.isPlan, isTrue);
      expect(find.byKey(const Key('plan-read-only')), findsOneWidget);
      expect(
        find.text('Saved plan · Analyze · plans/orders.plan.json · read-only'),
        findsOneWidget,
      );
      expect(find.byType(PlanTree), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Estimate'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Analyze'), findsNothing);
      expect(find.text('Cancel'), findsNothing);
    },
  );

  testWidgets('compare with another plan opens the side-by-side view', (
    tester,
  ) async {
    await _pumpApp(tester);
    await tester.tap(find.byKey(const Key('ws-row-plans')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ws-row-plans/orders.plan.json')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-compare-with')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('saved-plan-plans/orders-2.plan.json')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-compare-dialog')), findsOneWidget);
    expect(find.text('plans/orders-2.plan.json'), findsOneWidget);
    expect(find.byKey(const Key('plan-compare-matched')), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-compare-dialog')), findsNothing);
  });

  testWidgets('the read-only plan tab golden', (tester) async {
    tester.view.physicalSize = const Size(1120, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        queryRepositoryProvider.overrideWithValue(FakeQueryRepository()),
      ],
    );
    addTearDown(container.dispose);
    container.listen(planControllerProvider('plan-file'), (_, _) {});
    container
        .read(planControllerProvider('plan-file').notifier)
        .showFile(
          const FilePath('ws', 'plans/orders.plan.json'),
          sqlPlanFile(),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: RepaintBoundary(
              key: _frame,
              child: PlanTab(tabId: 'plan-file'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectPlanGolden(
      find.byKey(_frame),
      'goldens/plan_tab_read_only.png',
    );
  });
}
