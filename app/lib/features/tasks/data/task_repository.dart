import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/tasks.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/tasks.pbenum.dart' as pbenum;
import '../domain/task_models.dart';

abstract interface class TaskRepository {
  Stream<TaskWatchEvent> watchTasks();

  Future<TaskResult<RunPage>> listRuns({
    String jobId = '',
    List<RunStatus> statuses = const [],
    int pageSize = 100,
    String pageToken = '',
  });

  Future<TaskResult<RunModel>> getRun(String runId);

  Stream<RunLogEvent> streamRunLogs(String runId, {int fromSeq = 0});

  Future<TaskResult<String>> runJobNow(String jobId, {bool confirmed = false});

  Future<TaskFailure?> cancelRun(String runId);

  Future<TaskResult<JobModel>> setJobEnabled(
    String jobId, {
    required bool enabled,
    bool confirmed = false,
  });

  Future<TaskFailure?> deleteJob(String jobId);

  Future<TaskResult<int>> pruneRuns({String jobId = ''});
}

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcTaskRepository(() => supervisor.connection);
});

class GrpcTaskRepository implements TaskRepository {
  GrpcTaskRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _options = CallOptions(timeout: const Duration(seconds: 15));

  CoreConnection get _conn =>
      _connection() ?? (throw StateError('Core is not connected'));

  @override
  Stream<TaskWatchEvent> watchTasks() => _conn.taskService
      .watchTasks(pb.WatchTasksRequest())
      .expand(_watchEventFromProto);

  @override
  Future<TaskResult<RunPage>> listRuns({
    String jobId = '',
    List<RunStatus> statuses = const [],
    int pageSize = 100,
    String pageToken = '',
  }) => _guard(() async {
    final r = await _conn.taskService.listRuns(
      pb.ListRunsRequest(
        jobId: jobId,
        statuses: [
          for (final s in statuses) pbenum.RunStatus.valueOf(s.index)!,
        ],
        pageSize: pageSize,
        pageToken: pageToken,
      ),
      options: _options,
    );
    return TaskResult.ok(
      RunPage(
        runs: [for (final run in r.runs) runFromProto(run)],
        nextPageToken: r.nextPageToken,
      ),
    );
  });

  @override
  Future<TaskResult<RunModel>> getRun(String runId) => _guard(() async {
    final r = await _conn.taskService.getRun(
      pb.GetRunRequest(runId: runId),
      options: _options,
    );
    return TaskResult.ok(runFromProto(r.run));
  });

  @override
  Stream<RunLogEvent> streamRunLogs(String runId, {int fromSeq = 0}) => _conn
      .taskService
      .streamRunLogs(
        pb.StreamRunLogsRequest(runId: runId, fromSeq: Int64(fromSeq)),
      )
      .map(_logEventFromProto);

  @override
  Future<TaskResult<String>> runJobNow(
    String jobId, {
    bool confirmed = false,
  }) => _guard(() async {
    final r = await _conn.taskService.runJobNow(
      pb.RunJobNowRequest(jobId: jobId, confirmed: confirmed),
      options: _options,
    );
    if (r.hasError()) return TaskResult.failed(failureFromProto(r.error));
    return TaskResult.ok(r.runId);
  });

  @override
  Future<TaskFailure?> cancelRun(String runId) async {
    try {
      await _conn.taskService.cancelRun(
        pb.CancelRunRequest(runId: runId),
        options: _options,
      );
      return null;
    } on GrpcError catch (e) {
      return _grpcFailure(e);
    }
  }

  @override
  Future<TaskResult<JobModel>> setJobEnabled(
    String jobId, {
    required bool enabled,
    bool confirmed = false,
  }) => _guard(() async {
    final r = await _conn.taskService.setJobEnabled(
      pb.SetJobEnabledRequest(
        jobId: jobId,
        enabled: enabled,
        confirmed: confirmed,
      ),
      options: _options,
    );
    if (r.hasError()) return TaskResult.failed(failureFromProto(r.error));
    return TaskResult.ok(jobFromProto(r.job));
  });

  @override
  Future<TaskFailure?> deleteJob(String jobId) async {
    try {
      await _conn.taskService.deleteJob(
        pb.DeleteJobRequest(jobId: jobId),
        options: _options,
      );
      return null;
    } on GrpcError catch (e) {
      return _grpcFailure(e);
    }
  }

  @override
  Future<TaskResult<int>> pruneRuns({String jobId = ''}) => _guard(() async {
    final r = await _conn.taskService.pruneRuns(
      pb.PruneRunsRequest(jobId: jobId),
      options: _options,
    );
    return TaskResult.ok(r.deleted);
  });

  Future<TaskResult<T>> _guard<T>(Future<TaskResult<T>> Function() call) async {
    try {
      return await call();
    } on GrpcError catch (e) {
      return TaskResult.failed(_grpcFailure(e));
    }
  }

  static TaskFailure _grpcFailure(GrpcError e) => TaskFailure(
    kind: e.code == StatusCode.failedPrecondition
        ? TaskFailureKind.unsupported
        : TaskFailureKind.other,
    code: e.codeName,
    message: e.message ?? e.codeName,
  );
}

TaskFailure failureFromProto(pb.TaskError e) => TaskFailure(
  kind: switch (e.kind) {
    pbenum.TaskErrorKind.TASK_ERROR_KIND_CONFIRMATION_REQUIRED =>
      TaskFailureKind.confirmationRequired,
    pbenum.TaskErrorKind.TASK_ERROR_KIND_INVALID => TaskFailureKind.invalid,
    pbenum.TaskErrorKind.TASK_ERROR_KIND_CONFLICT => TaskFailureKind.conflict,
    pbenum.TaskErrorKind.TASK_ERROR_KIND_UNSUPPORTED =>
      TaskFailureKind.unsupported,
    pbenum.TaskErrorKind.TASK_ERROR_KIND_SECRETS_LOCKED =>
      TaskFailureKind.secretsLocked,
    pbenum.TaskErrorKind.TASK_ERROR_KIND_PATH_ESCAPES_ROOT =>
      TaskFailureKind.pathEscapesRoot,
    pbenum.TaskErrorKind.TASK_ERROR_KIND_AGENT_UNAVAILABLE =>
      TaskFailureKind.agentUnavailable,
    pbenum.TaskErrorKind.TASK_ERROR_KIND_UNSPECIFIED =>
      TaskFailureKind.unspecified,
    _ => TaskFailureKind.other,
  },
  code: e.kind.name,
  message: e.message,
  hint: e.hint,
);

T _enumByValue<T>(List<T> values, int value) =>
    value >= 0 && value < values.length ? values[value] : values.first;

JobModel jobFromProto(pb.Job j) => JobModel(
  id: j.id,
  name: j.name,
  enabled: j.enabled,
  connectionId: j.connectionId,
  kind: _enumByValue(JobKind.values, j.kind.value),
  triggers: [for (final t in j.triggers) _triggerFromProto(t)],
  version: j.version.toInt(),
  updatedAt: j.hasUpdatedAt() ? j.updatedAt.toDateTime() : null,
  definitionError: j.hasDefinitionError()
      ? failureFromProto(j.definitionError)
      : null,
);

TriggerModel _triggerFromProto(pb.Trigger t) => switch (t.whichSchedule()) {
  pb.Trigger_Schedule.cron => TriggerModel(
    id: t.id,
    enabled: t.enabled,
    kind: TriggerKind.cron,
    expression: t.cron.expression,
    timeZone: t.cron.timeZone,
  ),
  pb.Trigger_Schedule.interval => TriggerModel(
    id: t.id,
    enabled: t.enabled,
    kind: TriggerKind.interval,
    everySeconds: t.interval.everySeconds,
    at: t.interval.hasAnchor() ? t.interval.anchor.toDateTime() : null,
  ),
  pb.Trigger_Schedule.once => TriggerModel(
    id: t.id,
    enabled: t.enabled,
    kind: TriggerKind.once,
    at: t.once.hasAt() ? t.once.at.toDateTime() : null,
  ),
  pb.Trigger_Schedule.notSet => TriggerModel(
    id: t.id,
    enabled: false,
    kind: TriggerKind.cron,
  ),
};

RunModel runFromProto(pb.Run r) => RunModel(
  id: r.id,
  jobId: r.jobId,
  jobName: r.jobName,
  kind: _enumByValue(JobKind.values, r.kind.value),
  status: _enumByValue(RunStatus.values, r.status.value),
  attempt: r.attempt,
  triggerKind: _enumByValue(RunTriggerKind.values, r.triggerKind.value),
  scheduledAt: r.hasScheduledAt() ? r.scheduledAt.toDateTime() : null,
  startedAt: r.hasStartedAt() ? r.startedAt.toDateTime() : null,
  finishedAt: r.hasFinishedAt() ? r.finishedAt.toDateTime() : null,
  summary: RunSummaryModel(
    rows: r.summary.rows.toInt(),
    bytes: r.summary.bytes.toInt(),
    statements: r.summary.statements,
    outputPath: r.summary.outputPath,
    rowsSkipped: r.summary.rowsSkipped.toInt(),
  ),
  error: r.hasError() ? failureFromProto(r.error) : null,
  reason: r.reason,
  deliveries: [
    for (final d in r.deliveries)
      NotificationDeliveryModel(
        channelName: d.channelName,
        status: _enumByValue(DeliveryStatus.values, d.status.value),
        attempts: d.attempts,
        lastHttpStatus: d.lastHttpStatus,
        lastAttemptAt: d.hasLastAttemptAt()
            ? d.lastAttemptAt.toDateTime()
            : null,
      ),
  ],
);

Iterable<TaskWatchEvent> _watchEventFromProto(pb.WatchTasksResponse r) {
  if (r.hasSnapshot()) {
    return [
      TaskSnapshotEvent(
        jobs: [for (final j in r.snapshot.jobs) jobFromProto(j)],
        activeRuns: [
          for (final run in r.snapshot.activeRuns) runFromProto(run),
        ],
      ),
    ];
  }
  final change = r.change;
  return switch (change.whichChange()) {
    pb.TaskEvent_Change.jobChanged => [
      JobChangedEvent(jobFromProto(change.jobChanged)),
    ],
    pb.TaskEvent_Change.jobRemoved => [JobRemovedEvent(change.jobRemoved)],
    pb.TaskEvent_Change.runChanged => [
      RunChangedEvent(runFromProto(change.runChanged)),
    ],
    pb.TaskEvent_Change.notSet => const <TaskWatchEvent>[],
  };
}

RunLogEvent _logEventFromProto(pb.StreamRunLogsResponse r) {
  if (r.hasGap()) return LogGapEvent(r.gap.omitted.toInt());
  final e = r.entry;
  return LogLineEvent(
    seq: e.seq.toInt(),
    level: switch (e.level) {
      pbenum.LogLevel.LOG_LEVEL_WARN => LogLevel.warn,
      pbenum.LogLevel.LOG_LEVEL_ERROR => LogLevel.error,
      _ => LogLevel.info,
    },
    message: e.message,
    time: e.hasTime() ? e.time.toDateTime() : null,
  );
}
