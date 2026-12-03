import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/tasks/application/task_manager_controller.dart';
import 'package:queravue/features/tasks/application/tasks_controller.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import '../../support/fake_task_manager.dart';
import '../../support/fakes.dart';

void main() {
  late ScriptedTaskRepository repository;
  late ProviderContainer container;

  Future<void> pump() => Future<void>.delayed(const Duration(milliseconds: 20));

  TaskManagerState state() => container.read(taskManagerControllerProvider);
  TaskManagerController manager() =>
      container.read(taskManagerControllerProvider.notifier);

  setUp(() async {
    repository = ScriptedTaskRepository();
    container = ProviderContainer(
      overrides: taskOverrides(
        tasks: repository,
        agent: FakeAgentRepository(),
        control: FakeAgentAttachControl(),
      ),
    );
    addTearDown(container.dispose);
    container.listen(tasksControllerProvider, (_, _) {});
    container.listen(taskManagerControllerProvider, (_, _) {});
    await pump();
    repository.latest.add(
      TaskSnapshotEvent(
        jobs: [fakeJob('a'), fakeJob('b')],
        activeRuns: const [],
      ),
    );
    await pump();
  });

  test('selecting a job loads its runs, newest first, in pages', () async {
    repository.pageSize = 2;
    repository.runsByJob['a'] = [for (var i = 0; i < 5; i++) fakeRun('r$i')];

    manager().selectJob('a');
    await pump();
    expect(state().runs.map((r) => r.id), ['r0', 'r1']);
    expect(state().hasMoreRuns, isTrue);

    await manager().loadMoreRuns();
    await manager().loadMoreRuns();
    expect(state().runs, hasLength(5));
    expect(state().hasMoreRuns, isFalse);
  });

  test('the status filter reloads the runs of the job', () async {
    repository.runsByJob['a'] = [
      fakeRun('ok'),
      fakeRun('bad', status: RunStatus.failed),
    ];
    manager().selectJob('a');
    await pump();

    manager().setStatusFilter({RunStatus.failed});
    await pump();

    expect(state().runs.map((r) => r.id), ['bad']);
    expect(repository.listCalls.last.statuses, [RunStatus.failed]);
  });

  test('live run updates of the selected job reach the history', () async {
    repository.runsByJob['a'] = [fakeRun('old')];
    manager().selectJob('a');
    await pump();

    repository.latest.add(
      RunChangedEvent(fakeRun('live', status: RunStatus.running)),
    );
    await pump();
    expect(state().runs.map((r) => r.id), ['live', 'old']);

    repository.latest.add(
      RunChangedEvent(fakeRun('live', status: RunStatus.succeeded)),
    );
    await pump();
    expect(state().runs.first.status, RunStatus.succeeded);
    expect(state().runs, hasLength(2));

    repository.latest.add(
      RunChangedEvent(fakeRun('other', jobId: 'b', status: RunStatus.failed)),
    );
    await pump();
    expect(state().runs.map((r) => r.id), ['live', 'old']);
  });

  test('a filter drops live runs that do not match it', () async {
    manager().selectJob('a');
    manager().setStatusFilter({RunStatus.failed});
    await pump();

    repository.latest.add(RunChangedEvent(fakeRun('ok')));
    await pump();
    expect(state().runs, isEmpty);
  });

  test('selecting a run fetches its detail', () async {
    final detailed = fakeRun(
      'r1',
      deliveries: const [
        NotificationDeliveryModel(
          channelName: 'ops',
          status: DeliveryStatus.sent,
        ),
      ],
    );
    repository.runsByJob['a'] = [fakeRun('r1')];
    repository.runDetails['r1'] = detailed;
    manager().selectJob('a');
    await pump();

    await manager().selectRun('r1');

    expect(state().detail?.deliveries, hasLength(1));
  });

  test('runs reload after the task stream reconnects', () async {
    repository.runsByJob['a'] = [fakeRun('r1')];
    manager().selectJob('a');
    await pump();
    final before = repository.listCalls.length;

    await repository.latest.close();
    await pump();
    expect(
      container.read(tasksControllerProvider).connection,
      TasksConnection.reconnecting,
    );
    repository.runsByJob['a'] = [fakeRun('r2'), fakeRun('r1')];
    repository.latest.add(
      TaskSnapshotEvent(jobs: [fakeJob('a')], activeRuns: const []),
    );
    await pump();

    expect(repository.listCalls.length, greaterThan(before));
    expect(state().runs.map((r) => r.id), ['r2', 'r1']);
  });

  test('removing the selected job clears the selection', () async {
    manager().selectJob('a');
    await pump();
    repository.latest.add(const JobRemovedEvent('a'));
    await pump();
    expect(state().selectedJobId, isNull);
  });

  test('actions turn core failures into outcomes', () async {
    repository.runNowFailureUnlessConfirmed = productionConfirmation;

    final first = await manager().runNow('a');
    expect(first, isA<ActionNeedsConfirmation>());

    final second = await manager().runNow('a', confirmed: true);
    expect(second, isA<ActionDone>());
    expect(repository.runNowCalls, [false, true]);

    expect(await manager().cancelRun('r1'), isA<ActionDone>());
    expect(repository.cancelled, ['r1']);
  });

  test('keyboard selection moves within the job list', () async {
    manager().moveJobSelection(1);
    expect(state().selectedJobId, 'a');
    manager().moveJobSelection(1);
    expect(state().selectedJobId, 'b');
    manager().moveJobSelection(1);
    expect(state().selectedJobId, 'b');
    manager().moveJobSelection(-1);
    expect(state().selectedJobId, 'a');
  });

  test('a pruned run is not resurrected by unrelated events', () async {
    repository.runsByJob['a'] = [fakeRun('old')];
    manager().selectJob('a');
    await pump();
    repository.latest.add(RunChangedEvent(fakeRun('old')));
    await pump();

    repository.runsByJob['a'] = [];
    await manager().pruneHistory(jobId: 'a');
    repository.latest.add(RunChangedEvent(fakeRun('x', jobId: 'b')));
    await pump();

    expect(state().runs, isEmpty);
  });

  test('a failed history reload is not hidden by live events', () async {
    repository.listFailure = productionConfirmation;
    manager().selectJob('a');
    await pump();

    repository.latest.add(RunChangedEvent(fakeRun('x')));
    await pump();

    expect(state().runs, isEmpty);
    expect(state().runsFailure, isNotNull);
  });

  test('a page that lands after the job was removed is dropped', () async {
    repository.runsByJob['a'] = [fakeRun('r1')];
    manager().selectJob('a');
    repository.latest.add(const JobRemovedEvent('a'));
    await pump();

    expect(state().selectedJobId, isNull);
    expect(state().runs, isEmpty);
  });

  test('a failed next page keeps the runs and stops auto-loading', () async {
    repository.pageSize = 1;
    repository.runsByJob['a'] = [fakeRun('r1'), fakeRun('r2')];
    manager().selectJob('a');
    await pump();

    repository.listFailure = productionConfirmation;
    await manager().loadMoreRuns();

    expect(state().runs.map((r) => r.id), ['r1']);
    expect(state().runsFailure, isNotNull);
    expect(state().hasMoreRuns, isTrue);
  });
}
