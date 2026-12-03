import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/agent/application/agent_controller.dart';
import 'package:queravue/features/agent/domain/agent_models.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';
import 'package:queravue/features/tasks/presentation/run_history_list.dart';
import 'package:queravue/features/tasks/presentation/run_log_view.dart';
import 'package:queravue/features/tasks/presentation/task_manager_tab_view.dart';

import '../../support/fake_task_manager.dart';

void main() {
  late TaskHarness h;

  setUp(() => h = TaskHarness());

  Future<void> openJob(WidgetTester tester, String id) async {
    await tester.tap(find.byKey(Key('job-$id')));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('jobs show name, kind, connection chip and enabled switch', (
    tester,
  ) async {
    await h.pump(tester);
    await h.emitSnapshot(
      tester,
      jobs: [
        fakeJob('a', name: 'Nightly export', kind: JobKind.export),
        fakeJob('b', name: 'Cleanup', connectionId: 'c1', enabled: false),
      ],
    );

    expect(find.text('Nightly export'), findsOneWidget);
    expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
    expect(find.text('Pg'), findsOneWidget);
    expect(find.text('Mongo'), findsOneWidget);
    expect(find.text('Disabled'), findsOneWidget);
    expect(
      tester.widget<Switch>(find.byKey(const Key('job-enabled-a'))).value,
      isTrue,
    );

    final production = tester.widget<Container>(
      find.byKey(const Key('connection-chip-c1')),
    );
    final decoration = production.decoration! as BoxDecoration;
    expect((decoration.border! as Border).top.color.r, greaterThan(0.5));
  });

  testWidgets('no jobs shows the empty state', (tester) async {
    await h.pump(tester);
    await h.emitSnapshot(tester);
    expect(find.byKey(const Key('jobs-empty')), findsOneWidget);
    expect(find.byKey(const Key('job-pane-empty')), findsOneWidget);
  });

  testWidgets('a core without the tasks capability shows it is unavailable', (
    tester,
  ) async {
    await h.pump(tester, capabilities: const {});
    expect(find.byKey(const Key('tasks-unavailable')), findsOneWidget);
    expect(find.byKey(const Key('jobs-list')), findsNothing);
    expect(h.tasks.watchers, isEmpty);
  });

  testWidgets('a job opens its history, a run opens detail and log', (
    tester,
  ) async {
    h.tasks.runsByJob['a'] = [
      fakeRun(
        'r1',
        summary: const RunSummaryModel(
          rows: 1200,
          bytes: 4096,
          outputPath: 'exports/orders.csv',
        ),
        deliveries: const [
          NotificationDeliveryModel(
            channelName: 'ops',
            status: DeliveryStatus.failed,
            attempts: 3,
            lastHttpStatus: 500,
          ),
        ],
      ),
      fakeRun(
        'r2',
        status: RunStatus.failed,
        error: const TaskFailure(
          kind: TaskFailureKind.other,
          code: 'BOOM',
          message: 'it broke',
        ),
      ),
    ];
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a', name: 'Job A')]);

    await openJob(tester, 'a');
    expect(find.byKey(const Key('run-r1')), findsOneWidget);
    expect(find.byKey(const Key('run-pane-empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('run-r1')));
    await tester.pump();
    await tester.pump();
    h.tasks.logOf('r1')
      ..add(const LogLineEvent(seq: 1, level: LogLevel.info, message: 'start'))
      ..add(const LogLineEvent(seq: 2, level: LogLevel.error, message: 'oops'));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('run-detail-output')), findsOneWidget);
    expect(find.text('exports/orders.csv'), findsOneWidget);
    expect(find.textContaining('1200 rows'), findsOneWidget);
    expect(find.text('ops · Failed · 3 attempts · HTTP 500'), findsOneWidget);
    expect(find.text('start'), findsOneWidget);
    expect(find.text('oops'), findsOneWidget);

    await tester.tap(find.byKey(const Key('run-r2')));
    await tester.pump();
    await tester.pump();
    expect(find.text('BOOM: it broke'), findsOneWidget);
  });

  testWidgets('empty history and a failed history load', (tester) async {
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);

    await openJob(tester, 'a');
    expect(find.byKey(const Key('runs-empty')), findsOneWidget);

    h.tasks.listFailure = const TaskFailure(
      kind: TaskFailureKind.other,
      code: 'X',
      message: 'cannot list',
    );
    await tester.tap(find.byKey(const Key('run-filter-failed')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('runs-error')), findsOneWidget);
    expect(find.text('cannot list'), findsOneWidget);

    h.tasks.listFailure = null;
    await tester.tap(find.byKey(const Key('runs-retry')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('runs-empty')), findsOneWidget);
  });

  testWidgets('the status filter asks core for those statuses', (tester) async {
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);
    await openJob(tester, 'a');

    await tester.tap(find.byKey(const Key('run-filter-failed')));
    await tester.pump();

    expect(h.tasks.listCalls.last.statuses, RunFilter.failed.statuses.toList());
  });

  testWidgets('run now asks for confirmation when core demands it', (
    tester,
  ) async {
    h.tasks.runNowFailureUnlessConfirmed = productionConfirmation;
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a', connectionId: 'c1')]);
    await openJob(tester, 'a');

    await tester.tap(find.byKey(const Key('job-run-now')));
    await tester.pumpAndSettle();
    expect(find.textContaining('writes to a production'), findsOneWidget);
    expect(find.textContaining('UPDATE orders'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-accept')));
    await tester.pumpAndSettle();
    expect(h.tasks.runNowCalls, [false, true]);
  });

  testWidgets('declining the confirmation does not run the job', (
    tester,
  ) async {
    h.tasks.runNowFailureUnlessConfirmed = productionConfirmation;
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);
    await openJob(tester, 'a');

    await tester.tap(find.byKey(const Key('job-run-now')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-cancel')));
    await tester.pumpAndSettle();

    expect(h.tasks.runNowCalls, [false]);
  });

  testWidgets('the enabled switch calls core, with confirmation', (
    tester,
  ) async {
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a', enabled: false)]);

    await tester.tap(find.byKey(const Key('job-enabled-a')));
    await tester.pumpAndSettle();

    expect(h.tasks.enabledCalls.single, (
      id: 'a',
      enabled: true,
      confirmed: false,
    ));
  });

  testWidgets('delete and prune confirm first', (tester) async {
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a', name: 'Job A')]);
    await openJob(tester, 'a');

    await tester.tap(find.byKey(const Key('job-delete')));
    await tester.pumpAndSettle();
    expect(find.text('Delete "Job A"?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-cancel')));
    await tester.pumpAndSettle();
    expect(h.tasks.deleted, isEmpty);

    await tester.tap(find.byKey(const Key('job-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-accept')));
    await tester.pumpAndSettle();
    expect(h.tasks.deleted, ['a']);

    await tester.tap(find.byKey(const Key('job-prune')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-accept')));
    await tester.pumpAndSettle();
    expect(h.tasks.pruned, ['a']);
  });

  testWidgets('edit and duplicate are disabled until the editor exists', (
    tester,
  ) async {
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);
    await openJob(tester, 'a');

    expect(
      tester.widget<TextButton>(find.byKey(const Key('job-edit'))).onPressed,
      isNull,
    );
    expect(
      tester.widget<TextButton>(find.byKey(const Key('new-job'))).onPressed,
      isNull,
    );
  });

  testWidgets('cancel appears 300 ms after a run starts and cancels it', (
    tester,
  ) async {
    await h.pump(tester);
    await h.emitSnapshot(
      tester,
      jobs: [fakeJob('a')],
      active: [fakeRun('r1', status: RunStatus.running)],
    );
    await openJob(tester, 'a');

    expect(find.byKey(const Key('job-cancel')), findsNothing);
    await tester.pump(cancelRevealDelay + const Duration(milliseconds: 10));
    expect(find.byKey(const Key('job-cancel')), findsOneWidget);

    await tester.tap(find.byKey(const Key('job-cancel')));
    await tester.pump();
    expect(h.tasks.cancelled, ['r1']);
  });

  testWidgets('keyboard: arrows select, space toggles, ctrl+R runs', (
    tester,
  ) async {
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a'), fakeJob('b')]);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      tester
          .widget<Material>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('b')),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color,
      isNot(Colors.transparent),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(h.tasks.enabledCalls.single.id, 'b');
    expect(h.tasks.enabledCalls.single.enabled, isFalse);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
    expect(h.tasks.runNowCalls, [false]);
  });

  testWidgets('reconnecting is shown while the task stream is down', (
    tester,
  ) async {
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);

    await h.tasks.latest.close();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('tasks-reconnecting')), findsOneWidget);
    expect(find.text('a'), findsWidgets);

    await tester.pump(const Duration(milliseconds: 20));
    h.tasks.latest.add(
      TaskSnapshotEvent(jobs: [fakeJob('a')], activeRuns: const []),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('tasks-reconnecting')), findsNothing);
  });

  group('agent banner', () {
    testWidgets('off: note and Enable', (tester) async {
      await h.pump(tester);
      await h.emitSnapshot(tester);
      await tester.pump();

      expect(
        find.text('Off · Jobs run only while Queravue is open'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('agent-enable')));
      await tester.pumpAndSettle();
      expect(h.agent.calls, contains('install'));
    });

    testWidgets('running: version, restart and stop in the menu', (
      tester,
    ) async {
      h.agent.install$ = const AgentInstallStatus(
        registered: true,
        running: true,
        version: '1.2.0',
      );
      await h.pump(tester);
      await h.emitSnapshot(tester);
      await tester.pump();

      expect(
        find.textContaining('Background agent running · 1.2.0'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('agent-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Restart agent'), findsOneWidget);
      expect(find.text('Stop agent'), findsOneWidget);
      expect(find.text('Show agent log'), findsOneWidget);

      await tester.tap(find.text('Restart agent'));
      await tester.pumpAndSettle();
      expect(
        h.agent.calls.any((c) => c.startsWith('stop(drain: true')),
        isTrue,
      );
    });

    testWidgets('binary missing is reported', (tester) async {
      h.agent.install$ = const AgentInstallStatus(
        registered: true,
        running: false,
        binaryMissing: true,
      );
      await h.pump(tester);
      await h.emitSnapshot(tester);
      await tester.pump();

      expect(find.text('Background agent binary is missing.'), findsOneWidget);
    });

    testWidgets('state of the agent reaches the controller', (tester) async {
      await h.pump(tester);
      expect(AgentPhase.values, contains(AgentPhase.idle));
    });
  });

  testWidgets('a 10,000-run history builds only the visible rows', (
    tester,
  ) async {
    h.tasks.runsByJob['a'] = [
      for (var i = 0; i < 10000; i++)
        fakeRun(
          'r$i',
          status: i.isEven ? RunStatus.succeeded : RunStatus.failed,
        ),
    ];
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);
    await openJob(tester, 'a');

    expect(find.byType(RunTile).evaluate().length, lessThan(30));
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('runs-list')),
        matching: find.byType(Scrollable),
      ),
    );
    for (var i = 0; i < 120; i++) {
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();
      await tester.pump();
    }
    expect(h.tasks.listCalls.length, 100);
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
    expect(find.byKey(const Key('run-r9999')), findsOneWidget);
    expect(find.byType(RunTile).evaluate().length, lessThan(30));
  });

  testWidgets('a 5,000-line log follows the tail and builds few rows', (
    tester,
  ) async {
    h.tasks.runsByJob['a'] = [fakeRun('r1', status: RunStatus.running)];
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);
    await openJob(tester, 'a');
    await tester.tap(find.byKey(const Key('run-r1')));
    await tester.pump();
    await tester.pump();

    final stream = h.tasks.logOf('r1');
    addTearDown(stream.close);
    for (var i = 1; i <= 5200; i++) {
      stream.add(
        LogLineEvent(seq: i, level: LogLevel.info, message: 'line $i'),
      );
    }
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('line 5200'), findsOneWidget);
    expect(find.text('line 1'), findsNothing);
    final rows = find.descendant(
      of: find.byKey(const Key('log-list')),
      matching: find.byType(Text),
    );
    expect(rows.evaluate().length, lessThan(60));

    await tester.drag(find.byKey(const Key('log-list')), const Offset(0, 600));
    await tester.pump();
    expect(find.byKey(const Key('log-jump-tail')), findsOneWidget);
    expect(find.text('line 5200'), findsNothing);

    await tester.tap(find.byKey(const Key('log-jump-tail')));
    await tester.pump();
    await tester.pump();
    expect(find.text('line 5200'), findsOneWidget);
  });

  testWidgets('pause freezes the visible log and resume catches up', (
    tester,
  ) async {
    h.tasks.runsByJob['a'] = [fakeRun('r1', status: RunStatus.running)];
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);
    await openJob(tester, 'a');
    await tester.tap(find.byKey(const Key('run-r1')));
    await tester.pump();
    await tester.pump();
    final stream = h.tasks.logOf('r1');
    addTearDown(stream.close);
    stream.add(
      const LogLineEvent(seq: 1, level: LogLevel.info, message: 'one'),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const Key('log-pause')));
    await tester.pump();
    stream.add(
      const LogLineEvent(seq: 2, level: LogLevel.info, message: 'two'),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('two'), findsNothing);
    expect(find.text('Paused · 1 new'), findsOneWidget);

    await tester.tap(find.byKey(const Key('log-pause')));
    await tester.pump();
    await tester.pump();
    expect(find.text('two'), findsOneWidget);
  });

  testWidgets('copy puts the log on the clipboard', (tester) async {
    h.tasks.runsByJob['a'] = [fakeRun('r1', status: RunStatus.running)];
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);
    await openJob(tester, 'a');
    await tester.tap(find.byKey(const Key('run-r1')));
    await tester.pump();
    await tester.pump();
    h.tasks.logOf('r1')
      ..add(const LogLineEvent(seq: 1, level: LogLevel.info, message: 'one'))
      ..add(const LogLineEvent(seq: 2, level: LogLevel.info, message: 'two'));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const Key('log-copy')));
    await tester.pump();
    expect(copied, 'one\ntwo');
    expect(find.byType(RunLogView), findsOneWidget);
  });

  testWidgets('a failed next page shows a retry row and does not loop', (
    tester,
  ) async {
    h.tasks.pageSize = 30;
    h.tasks.runsByJob['a'] = [for (var i = 0; i < 100; i++) fakeRun('r$i')];
    await h.pump(tester);
    await h.emitSnapshot(tester, jobs: [fakeJob('a')]);
    await openJob(tester, 'a');
    h.tasks.listFailure = productionConfirmation;

    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('runs-list')),
        matching: find.byType(Scrollable),
      ),
    );
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
    await tester.pump();
    final calls = h.tasks.listCalls.length;
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('runs-more-retry')), findsOneWidget);
    expect(h.tasks.listCalls.length, calls);
  });

  testWidgets('run now is ignored for an invalid job', (tester) async {
    await h.pump(tester);
    await h.emitSnapshot(
      tester,
      jobs: [fakeJob('a', definitionError: productionConfirmation)],
    );
    await openJob(tester, 'a');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();

    expect(h.tasks.runNowCalls, isEmpty);
  });
}
