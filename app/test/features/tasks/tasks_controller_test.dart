import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/tasks/application/tasks_controller.dart';
import 'package:queravue/features/tasks/data/task_repository.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import '../../support/fakes.dart';

class _StatusStub extends CoreStatusController {
  @override
  CoreStatus build() => _initial;

  void set(CoreStatus status) => state = status;
}

CoreStatus _initial = const CoreStarting();

CoreStatus _connected({Set<String> capabilities = const {'tasks'}}) =>
    CoreConnected(
      CoreInfo(
        version: '1.0.0',
        protocolVersion: 15,
        capabilities: capabilities,
      ),
    );

JobModel _job(String id, {String? name, int version = 1}) => JobModel(
  id: id,
  name: name ?? id,
  enabled: true,
  connectionId: 'c',
  kind: JobKind.script,
  triggers: const [],
  version: version,
);

RunModel _run(
  String id, {
  String jobId = 'a',
  RunStatus status = RunStatus.running,
}) => RunModel(
  id: id,
  jobId: jobId,
  jobName: jobId,
  kind: JobKind.script,
  status: status,
  attempt: 1,
  triggerKind: RunTriggerKind.manual,
);

void main() {
  late FakeTaskRepository repository;
  late ProviderContainer container;

  ProviderContainer build(CoreStatus status) {
    _initial = status;
    final c = ProviderContainer(
      overrides: [
        taskRepositoryProvider.overrideWithValue(repository),
        coreStatusProvider.overrideWith(_StatusStub.new),
        tasksResubscribeDelayProvider.overrideWithValue(
          (_) => const Duration(milliseconds: 5),
        ),
      ],
    );
    addTearDown(c.dispose);
    c.listen(tasksControllerProvider, (_, _) {});
    return c;
  }

  TasksState state() => container.read(tasksControllerProvider);
  Future<void> pump() => Future<void>.delayed(const Duration(milliseconds: 20));

  setUp(() => repository = FakeTaskRepository());

  test('snapshot first, then events', () async {
    container = build(_connected());
    expect(state().connection, TasksConnection.connecting);
    await pump();
    expect(repository.watchers, hasLength(1));

    repository.latest.add(
      TaskSnapshotEvent(
        jobs: [
          _job('b', name: 'Beta'),
          _job('a', name: 'alpha'),
        ],
        activeRuns: [_run('r1')],
      ),
    );
    await pump();

    expect(state().connection, TasksConnection.live);
    expect(state().jobs.map((j) => j.id), ['a', 'b']);
    expect(state().activeRuns.keys, ['r1']);

    repository.latest.add(JobChangedEvent(_job('a', name: 'Zed', version: 2)));
    await pump();
    expect(state().jobs.map((j) => j.name), ['Beta', 'Zed']);
    expect(state().jobs.length, 2);

    repository.latest.add(RunChangedEvent(_run('r2', jobId: 'b')));
    await pump();
    expect(state().activeRuns.keys, containsAll(['r1', 'r2']));

    repository.latest.add(
      RunChangedEvent(_run('r1', status: RunStatus.succeeded)),
    );
    await pump();
    expect(state().activeRuns.keys, ['r2']);
    expect(state().lastRunByJob['a']?.status, RunStatus.succeeded);

    repository.latest.add(const JobRemovedEvent('b'));
    await pump();
    expect(state().jobs.map((j) => j.id), ['a']);
    expect(state().activeRuns, isEmpty);
  });

  test('a new snapshot replaces jobs and active runs', () async {
    container = build(_connected());
    await pump();
    repository.latest.add(
      TaskSnapshotEvent(jobs: [_job('a')], activeRuns: [_run('r1')]),
    );
    await pump();

    repository.latest.add(const TaskSnapshotEvent(jobs: [], activeRuns: []));
    await pump();

    expect(state().jobs, isEmpty);
    expect(state().activeRuns, isEmpty);
  });

  test(
    'resubscribes after the stream fails and applies the fresh snapshot',
    () async {
      container = build(_connected());
      await pump();
      repository.latest.add(
        TaskSnapshotEvent(jobs: [_job('a')], activeRuns: const []),
      );
      await pump();

      repository.latest.addError(StateError('lost'));
      await pump();

      expect(repository.watchers, hasLength(2));
      expect(state().jobs.map((j) => j.id), ['a']);
      repository.latest.add(
        TaskSnapshotEvent(jobs: [_job('z')], activeRuns: const []),
      );
      await pump();
      expect(state().connection, TasksConnection.live);
      expect(state().jobs.map((j) => j.id), ['z']);
    },
  );

  test(
    'follows the supervisor: reconnecting, then a new subscription',
    () async {
      container = build(_connected());
      await pump();
      repository.latest.add(
        TaskSnapshotEvent(jobs: [_job('a')], activeRuns: const []),
      );
      await pump();

      (container.read(coreStatusProvider.notifier) as _StatusStub).set(
        const CoreReconnecting(attempt: 1, reason: 'died'),
      );
      await pump();
      expect(state().connection, TasksConnection.reconnecting);
      expect(state().jobs, isEmpty);

      (container.read(coreStatusProvider.notifier) as _StatusStub).set(
        _connected(),
      );
      await pump();

      expect(repository.watchers, hasLength(2));
      repository.latest.add(
        TaskSnapshotEvent(jobs: [_job('n')], activeRuns: const []),
      );
      await pump();
      expect(state().jobs.map((j) => j.id), ['n']);
    },
  );

  test(
    'a core without the tasks capability is unavailable and never watched',
    () async {
      container = build(_connected(capabilities: const {'health'}));

      await pump();

      expect(state().connection, TasksConnection.unavailable);
      expect(repository.watchers, isEmpty);
    },
  );

  test('disposing the controller cancels the watch', () async {
    container = build(_connected());
    await pump();

    container.dispose();
    await pump();

    expect(repository.latest.hasListener, isFalse);
  });
}
