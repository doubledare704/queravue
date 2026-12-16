import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/agent/domain/agent_models.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';
import 'package:queravue/features/tasks/presentation/agent_banner.dart';

import '../../support/builder_golden_comparator.dart';
import '../../support/fake_task_manager.dart';

Future<void> _expectGolden(WidgetTester tester, String name) => expectLater(
  find.byKey(const Key('task-golden')),
  matchesGoldenFile('goldens/$name.png'),
);

const _failure = TaskFailure(
  kind: TaskFailureKind.other,
  code: 'EXPORT_FAILED',
  message: 'disk is full',
);

void main() {
  late TaskHarness h;

  setUp(() => h = TaskHarness());

  Future<void> populated(WidgetTester tester) async {
    h.tasks.runsByJob['a'] = [
      fakeRun(
        'r1',
        summary: const RunSummaryModel(
          rows: 120000,
          bytes: 5242880,
          outputPath: 'exports/orders-2026-12-01.csv',
        ),
        deliveries: const [
          NotificationDeliveryModel(
            channelName: 'ops-slack',
            status: DeliveryStatus.sent,
            attempts: 1,
            lastHttpStatus: 200,
          ),
        ],
      ),
      fakeRun('r2', status: RunStatus.failed, error: _failure),
      fakeRun('r3', status: RunStatus.skipped),
    ];
    await h.pump(tester, size: const Size(1280, 720));
    await h.emitSnapshot(
      tester,
      jobs: [
        fakeJob('a', name: 'Nightly orders export', kind: JobKind.export),
        fakeJob('b', name: 'Prune sessions', connectionId: 'c1'),
        fakeJob('c', name: 'Weekly report', enabled: false),
      ],
      active: [fakeRun('live', jobId: 'b', status: RunStatus.running)],
    );
    await tester.tap(find.byKey(const Key('job-a')));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('run-r1')));
    await tester.pump();
    await tester.pump();
    h.tasks.logOf('r1')
      ..add(
        const LogLineEvent(seq: 1, level: LogLevel.info, message: 'connected'),
      )
      ..add(
        const LogLineEvent(
          seq: 2,
          level: LogLevel.info,
          message: 'exporting orders',
        ),
      )
      ..add(
        const LogLineEvent(
          seq: 3,
          level: LogLevel.warn,
          message: '12 rows skipped',
        ),
      )
      ..add(
        const LogLineEvent(
          seq: 4,
          level: LogLevel.info,
          message: 'wrote 120000 rows',
        ),
      );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('jobs, history, detail and log', (tester) async {
    useBuilderGoldenComparator();
    await populated(tester);
    await _expectGolden(tester, 'task_manager_detail');
  });

  testWidgets('empty state', (tester) async {
    useBuilderGoldenComparator();
    await h.pump(tester, size: const Size(1280, 480));
    await h.emitSnapshot(tester);
    await _expectGolden(tester, 'task_manager_empty');
  });

  testWidgets('history load error', (tester) async {
    useBuilderGoldenComparator();
    h.tasks.listFailure = _failure;
    await h.pump(tester, size: const Size(1280, 480));
    await h.emitSnapshot(tester, jobs: [fakeJob('a', name: 'Nightly export')]);
    await tester.tap(find.byKey(const Key('job-a')));
    await tester.pump();
    await tester.pump();
    await _expectGolden(tester, 'task_manager_error');
  });

  group('agent banner', () {
    testWidgets('off', (tester) async {
      useBuilderGoldenComparator();
      await h.pump(
        tester,
        home: const Align(alignment: Alignment.topCenter, child: AgentBanner()),
        size: const Size(900, 60),
      );
      await tester.pump();
      await _expectGolden(tester, 'agent_banner_off');
    });

    testWidgets('running', (tester) async {
      useBuilderGoldenComparator();
      h.agent.install$ = const AgentInstallStatus(
        registered: true,
        running: true,
        version: '1.2.0',
      );
      await h.pump(
        tester,
        home: const Align(alignment: Alignment.topCenter, child: AgentBanner()),
        size: const Size(900, 60),
      );
      await tester.pump();
      await _expectGolden(tester, 'agent_banner_running');
    });
  });
}
