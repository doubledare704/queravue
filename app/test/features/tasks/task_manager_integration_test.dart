import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/command_palette/application/builtin_actions.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/tasks/application/task_manager_actions.dart';
import 'package:queravue/features/tasks/application/tasks_controller.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';
import 'package:queravue/features/tasks/presentation/task_status_item.dart';

import '../../support/fake_task_manager.dart';
import '../../support/providers.dart';
import '../../support/shell_workspace_fakes.dart';

void main() {
  late TaskHarness h;

  setUp(() => h = TaskHarness());

  Widget statusItem() =>
      const Align(alignment: Alignment.bottomRight, child: TaskStatusItem());

  testWidgets('status item: running count, failure badge, opens the tab', (
    tester,
  ) async {
    await h.pump(tester, home: statusItem(), size: const Size(600, 100));
    await h.emitSnapshot(tester);
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.byKey(const Key('task-failure-badge')), findsNothing);

    h.tasks.latest.add(
      RunChangedEvent(fakeRun('r1', status: RunStatus.running)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Tasks · 1 running'), findsOneWidget);

    h.tasks.latest.add(
      RunChangedEvent(
        fakeRun(
          'r1',
          status: RunStatus.failed,
          finishedAt: DateTime.now().add(const Duration(seconds: 1)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.byKey(const Key('task-failure-badge')), findsOneWidget);
  });

  testWidgets('status item is hidden without the tasks capability', (
    tester,
  ) async {
    await h.pump(
      tester,
      home: statusItem(),
      capabilities: const {},
      size: const Size(600, 100),
    );
    expect(find.byKey(const Key('task-status-item')), findsNothing);
  });

  testWidgets('clicking the status item opens one task manager tab', (
    tester,
  ) async {
    late WidgetRef captured;
    await h.pump(
      tester,
      size: const Size(600, 100),
      home: Consumer(
        builder: (context, ref, _) {
          captured = ref;
          return statusItem();
        },
      ),
    );
    await h.emitSnapshot(tester);
    captured.read(selectedConnectionProvider.notifier).select('c1');

    await tester.tap(find.byKey(const Key('task-status-item')));
    await tester.tap(find.byKey(const Key('task-status-item')));
    await tester.pump();

    final tabs = captured.read(editorTabsProvider).tabs;
    expect(tabs.where((t) => t.isTaskManager), hasLength(1));
  });

  testWidgets('clicking the status item without a connection shows a hint', (
    tester,
  ) async {
    await h.pump(
      tester,
      size: const Size(600, 100),
      home: Scaffold(body: statusItem()),
    );
    await h.emitSnapshot(tester);

    await tester.tap(find.byKey(const Key('task-status-item')));
    await tester.pump();

    expect(find.text('Select a connection to open tasks'), findsOneWidget);
  });

  test('the task manager tab is unique across connections', () {
    final container = makeContainer(fakeConnections());
    final tabs = container.read(editorTabsProvider.notifier);

    final first = tabs.openTaskManager('c1');
    final second = tabs.openTaskManager('c2');

    expect(second.id, first.id);
    expect(
      container.read(editorTabsProvider).tabs.where((t) => t.isTaskManager),
      hasLength(1),
    );
  });

  test('palette actions exist and take no chord that is already used', () {
    final container = makeContainer(fakeConnections());
    final actions = container.read(builtinActionsProvider);
    final ids = taskManagerActions().map((a) => a.id).toSet();

    expect(ids, containsAll(['tasks.open', 'tasks.runNow', 'tasks.cancel']));
    expect(ids, containsAll(['tasks.toggleEnabled', 'tasks.agent.enable']));
    expect(actions.where((a) => ids.contains(a.id)), hasLength(ids.length));
    expect(ids, containsAll(['tasks.newJob', 'tasks.scheduleScript']));
    for (final task in actions.where((a) => ids.contains(a.id))) {
      final chord = task.defaultChord;
      if (chord == null) continue;
      expect(actions.where((a) => a.defaultChord == chord).map((a) => a.id), [
        task.id,
      ]);
    }
  });

  testWidgets('palette actions follow the capability and the selection', (
    tester,
  ) async {
    late WidgetRef captured;
    await h.pump(
      tester,
      home: Consumer(
        builder: (context, ref, _) {
          captured = ref;
          ref.watch(tasksControllerProvider);
          return const SizedBox();
        },
      ),
    );
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);
    final byId = {for (final a in taskManagerActions()) a.id: a};

    bool enabled(String id) => byId[id]!.enabledWhen!(captured.read);
    expect(enabled('tasks.open'), isFalse);
    expect(enabled('tasks.runNow'), isFalse);

    captured.read(selectedConnectionProvider.notifier).select('c1');
    expect(enabled('tasks.open'), isTrue);

    await tester.pumpWidget(const SizedBox());
  });
}
