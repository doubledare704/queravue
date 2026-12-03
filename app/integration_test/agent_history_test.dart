// Second half of the Iteration 15 exit test; driven by `make test-e2e-agent`.
// A fresh UI attaches to the agent that survived the first UI being killed
// and finds the finished run, its summary and its log.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/tasks/data/task_repository.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a restarted UI attaches and shows the run and its log', (
    tester,
  ) async {
    final ready = jsonDecode(
      File(Platform.environment['QUERAVUE_E2E_READY']!).readAsStringSync(),
    ) as Map<String, Object?>;
    final jobId = ready['jobId']! as String;

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const QueravueApp(),
      ),
    );
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (container.read(coreStatusProvider) is! CoreConnected) {
      if (DateTime.now().isAfter(deadline)) fail('timed out attaching');
      await tester.pump(const Duration(milliseconds: 100));
    }

    final tasks = container.read(taskRepositoryProvider);
    final page = await tester.runAsync(() => tasks.listRuns(jobId: jobId));
    final runs = page!.value!.runs;
    expect(runs, hasLength(1));
    final run = runs.single;
    expect(run.status, RunStatus.succeeded);
    expect(run.triggerKind, RunTriggerKind.once);
    expect(run.summary.rows, ready['rows']);

    final events = await tester.runAsync<List<RunLogEvent>>(
      () => tasks.streamRunLogs(run.id).toList(),
    );
    expect(events!.whereType<LogLineEvent>(), isNotEmpty);
    final detail = await tester.runAsync(() => tasks.getRun(run.id));
    expect(
      detail!.value!.deliveries.map((d) => d.status),
      contains(DeliveryStatus.sent),
      reason: 'the webhook delivery is recorded on the run',
    );
  });
}
