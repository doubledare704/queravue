import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/agent/application/agent_log_reveal.dart';
import 'package:queravue/features/agent/data/agent_repository.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/core_client/agent_launcher.dart';
import 'package:queravue/features/tasks/application/run_log_controller.dart';
import 'package:queravue/features/tasks/application/tasks_controller.dart';
import 'package:queravue/features/tasks/data/task_repository.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';
import 'package:queravue/features/tasks/presentation/task_manager_tab_view.dart';

import 'fake_connections_repository.dart';
import 'fakes.dart';
import 'shell_workspace_fakes.dart';

class TaskStatusStub extends CoreStatusController {
  static CoreStatus initial = const CoreStarting();

  @override
  CoreStatus build() => initial;
}

CoreStatus connectedWith(Set<String> capabilities) => CoreConnected(
  CoreInfo(version: '1.0.0', protocolVersion: 15, capabilities: capabilities),
);

JobModel fakeJob(
  String id, {
  String? name,
  bool enabled = true,
  String connectionId = 'c2',
  JobKind kind = JobKind.script,
  List<TriggerModel> triggers = const [],
  TaskFailure? definitionError,
}) => JobModel(
  id: id,
  name: name ?? id,
  enabled: enabled,
  connectionId: connectionId,
  kind: kind,
  triggers: triggers,
  version: 1,
  definitionError: definitionError,
);

RunModel fakeRun(
  String id, {
  String jobId = 'a',
  RunStatus status = RunStatus.succeeded,
  DateTime? startedAt,
  DateTime? finishedAt,
  RunSummaryModel summary = const RunSummaryModel(),
  TaskFailure? error,
  List<NotificationDeliveryModel> deliveries = const [],
}) => RunModel(
  id: id,
  jobId: jobId,
  jobName: jobId,
  kind: JobKind.script,
  status: status,
  attempt: 1,
  triggerKind: RunTriggerKind.manual,
  startedAt: startedAt,
  finishedAt: finishedAt,
  summary: summary,
  error: error,
  deliveries: deliveries,
);

const productionConfirmation = TaskFailure(
  kind: TaskFailureKind.confirmationRequired,
  code: 'CONFIRMATION_REQUIRED',
  message: 'This job writes to a production connection.',
  hint: 'UPDATE orders',
);

class ScriptedTaskRepository extends FakeTaskRepository {
  final runsByJob = <String, List<RunModel>>{};
  final runDetails = <String, RunModel>{};
  final logControllers = <String, List<StreamController<RunLogEvent>>>{};
  final logFromSeq = <int>[];
  final listCalls =
      <({String jobId, List<RunStatus> statuses, String token})>[];
  final runNowCalls = <bool>[];
  final enabledCalls = <({String id, bool enabled, bool confirmed})>[];
  final deleted = <String>[];
  final pruned = <String>[];
  TaskFailure? listFailure;
  TaskFailure? runNowFailureUnlessConfirmed;
  int pageSize = 100;

  @override
  Future<TaskResult<RunPage>> listRuns({
    String jobId = '',
    List<RunStatus> statuses = const [],
    int pageSize = 100,
    String pageToken = '',
  }) async {
    listCalls.add((jobId: jobId, statuses: statuses, token: pageToken));
    if (listFailure != null) return TaskResult.failed(listFailure!);
    final all = [
      for (final run in runsByJob[jobId] ?? const <RunModel>[])
        if (statuses.isEmpty || statuses.contains(run.status)) run,
    ];
    final start = pageToken.isEmpty ? 0 : int.parse(pageToken);
    final end = (start + this.pageSize).clamp(0, all.length);
    return TaskResult.ok(
      RunPage(
        runs: all.sublist(start, end),
        nextPageToken: end < all.length ? '$end' : '',
      ),
    );
  }

  @override
  Future<TaskResult<RunModel>> getRun(String runId) async {
    final run = runDetails[runId];
    if (run != null) return TaskResult.ok(run);
    for (final runs in runsByJob.values) {
      for (final candidate in runs) {
        if (candidate.id == runId) return TaskResult.ok(candidate);
      }
    }
    return const TaskResult.failed(
      TaskFailure(kind: TaskFailureKind.other, code: 'NOT_FOUND', message: 'x'),
    );
  }

  @override
  Stream<RunLogEvent> streamRunLogs(String runId, {int fromSeq = 0}) {
    logFromSeq.add(fromSeq);
    final controller = StreamController<RunLogEvent>();
    logControllers.putIfAbsent(runId, () => []).add(controller);
    return controller.stream;
  }

  StreamController<RunLogEvent> logOf(String runId) =>
      logControllers[runId]!.last;

  @override
  Future<TaskResult<String>> runJobNow(
    String jobId, {
    bool confirmed = false,
  }) async {
    runNowCalls.add(confirmed);
    if (!confirmed && runNowFailureUnlessConfirmed != null) {
      return TaskResult.failed(runNowFailureUnlessConfirmed!);
    }
    return const TaskResult.ok('run-new');
  }

  @override
  Future<TaskResult<JobModel>> setJobEnabled(
    String jobId, {
    required bool enabled,
    bool confirmed = false,
  }) async {
    enabledCalls.add((id: jobId, enabled: enabled, confirmed: confirmed));
    if (!confirmed && runNowFailureUnlessConfirmed != null) {
      return TaskResult.failed(runNowFailureUnlessConfirmed!);
    }
    return TaskResult.ok(fakeJob(jobId, enabled: enabled));
  }

  @override
  Future<TaskFailure?> deleteJob(String jobId) async {
    deleted.add(jobId);
    return null;
  }

  @override
  Future<TaskResult<int>> pruneRuns({String jobId = ''}) async {
    pruned.add(jobId);
    return const TaskResult.ok(3);
  }
}

List<Override> taskOverrides({
  required ScriptedTaskRepository tasks,
  required FakeAgentRepository agent,
  required FakeAgentAttachControl control,
  FakeConnectionsRepository? connections,
  Set<String> capabilities = const {'tasks', 'agent'},
}) {
  TaskStatusStub.initial = connectedWith(capabilities);
  return [
    taskRepositoryProvider.overrideWithValue(tasks),
    agentRepositoryProvider.overrideWithValue(agent),
    agentAttachControlProvider.overrideWithValue(control),
    coreStatusProvider.overrideWith(TaskStatusStub.new),
    connectionsRepositoryProvider.overrideWithValue(
      connections ?? fakeConnections(production: true),
    ),
    coreReadyProvider.overrideWithValue(true),
    agentLogRevealProvider.overrideWithValue(() async {}),
    tasksResubscribeDelayProvider.overrideWithValue(
      (_) => const Duration(milliseconds: 5),
    ),
    runLogResubscribeDelayProvider.overrideWithValue(
      (_) => const Duration(milliseconds: 5),
    ),
  ];
}

class TaskHarness {
  TaskHarness({
    ScriptedTaskRepository? tasks,
    FakeAgentRepository? agent,
    FakeAgentAttachControl? control,
  }) : tasks = tasks ?? ScriptedTaskRepository(),
       agent = agent ?? FakeAgentRepository(),
       control = control ?? FakeAgentAttachControl();

  final ScriptedTaskRepository tasks;
  final FakeAgentRepository agent;
  final FakeAgentAttachControl control;

  Future<void> pump(
    WidgetTester tester, {
    Set<String> capabilities = const {'tasks', 'agent'},
    Widget? home,
    ThemeData? theme,
    Size size = const Size(1280, 800),
    List<Override> extraOverrides = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...taskOverrides(
            tasks: tasks,
            agent: agent,
            control: control,
            capabilities: capabilities,
          ),
          ...extraOverrides,
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme:
              theme ??
              ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
          home: Scaffold(
            body: RepaintBoundary(
              key: const Key('task-golden'),
              child: home ?? const TaskManagerTabView(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> emitSnapshot(
    WidgetTester tester, {
    List<JobModel> jobs = const [],
    List<RunModel> active = const [],
  }) async {
    tasks.latest.add(TaskSnapshotEvent(jobs: jobs, activeRuns: active));
    await tester.pump();
    await tester.pump();
  }
}
