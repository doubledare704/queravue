import 'package:flutter/foundation.dart';

enum JobKind { unspecified, script, export, import, compare, sync }

enum RunStatus {
  unspecified,
  queued,
  running,
  succeeded,
  failed,
  canceled,
  timedOut,
  skipped,
  missed,
  interrupted,
  abandoned,
  needsAttention;

  bool get isActive => this == queued || this == running;
}

enum RunTriggerKind { unspecified, cron, interval, once, catchUp, manual }

enum LogLevel { info, warn, error }

enum DeliveryStatus { unspecified, pending, sent, failed, suppressed }

enum TaskFailureKind {
  unspecified,
  confirmationRequired,
  invalid,
  conflict,
  unsupported,
  secretsLocked,
  pathEscapesRoot,
  agentUnavailable,
  other,
}

enum TriggerKind { cron, interval, once }

@immutable
class TaskFailure {
  const TaskFailure({
    required this.kind,
    required this.code,
    required this.message,
    this.hint = '',
  });

  final TaskFailureKind kind;
  final String code;
  final String message;
  final String hint;

  bool get needsConfirmation => kind == TaskFailureKind.confirmationRequired;
  bool get isConflict => kind == TaskFailureKind.conflict;
}

@immutable
class TaskResult<T> {
  const TaskResult.ok(T this.value) : error = null;
  const TaskResult.failed(TaskFailure this.error) : value = null;

  final T? value;
  final TaskFailure? error;

  bool get isOk => error == null;
}

@immutable
class TriggerModel {
  const TriggerModel({
    required this.id,
    required this.enabled,
    required this.kind,
    this.expression = '',
    this.timeZone = '',
    this.everySeconds = 0,
    this.at,
  });

  final String id;
  final bool enabled;
  final TriggerKind kind;
  final String expression;
  final String timeZone;
  final int everySeconds;
  final DateTime? at;
}

@immutable
class JobModel {
  const JobModel({
    required this.id,
    required this.name,
    required this.enabled,
    required this.connectionId,
    required this.kind,
    required this.triggers,
    required this.version,
    this.updatedAt,
    this.definitionError,
  });

  final String id;
  final String name;
  final bool enabled;
  final String connectionId;
  final JobKind kind;
  final List<TriggerModel> triggers;
  final int version;
  final DateTime? updatedAt;
  final TaskFailure? definitionError;

  bool get isInvalid => definitionError != null;
}

@immutable
class RunSummaryModel {
  const RunSummaryModel({
    this.rows = 0,
    this.bytes = 0,
    this.statements = 0,
    this.outputPath = '',
    this.rowsSkipped = 0,
  });

  final int rows;
  final int bytes;
  final int statements;
  final String outputPath;
  final int rowsSkipped;
}

@immutable
class NotificationDeliveryModel {
  const NotificationDeliveryModel({
    required this.channelName,
    required this.status,
    this.attempts = 0,
    this.lastHttpStatus = 0,
    this.lastAttemptAt,
  });

  final String channelName;
  final DeliveryStatus status;
  final int attempts;
  final int lastHttpStatus;
  final DateTime? lastAttemptAt;
}

@immutable
class RunModel {
  const RunModel({
    required this.id,
    required this.jobId,
    required this.jobName,
    required this.kind,
    required this.status,
    required this.attempt,
    required this.triggerKind,
    this.scheduledAt,
    this.startedAt,
    this.finishedAt,
    this.summary = const RunSummaryModel(),
    this.error,
    this.reason = '',
    this.deliveries = const [],
  });

  final String id;
  final String jobId;
  final String jobName;
  final JobKind kind;
  final RunStatus status;
  final int attempt;
  final RunTriggerKind triggerKind;
  final DateTime? scheduledAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final RunSummaryModel summary;
  final TaskFailure? error;
  final String reason;
  final List<NotificationDeliveryModel> deliveries;
}

@immutable
class RunPage {
  const RunPage({required this.runs, this.nextPageToken = ''});

  final List<RunModel> runs;
  final String nextPageToken;
}

sealed class RunLogEvent {
  const RunLogEvent();
}

@immutable
final class LogLineEvent extends RunLogEvent {
  const LogLineEvent({
    required this.seq,
    required this.level,
    required this.message,
    this.time,
  });

  final int seq;
  final LogLevel level;
  final String message;
  final DateTime? time;
}

@immutable
final class LogGapEvent extends RunLogEvent {
  const LogGapEvent(this.omitted);

  final int omitted;
}

sealed class TaskWatchEvent {
  const TaskWatchEvent();
}

final class TaskSnapshotEvent extends TaskWatchEvent {
  const TaskSnapshotEvent({required this.jobs, required this.activeRuns});

  final List<JobModel> jobs;
  final List<RunModel> activeRuns;
}

final class JobChangedEvent extends TaskWatchEvent {
  const JobChangedEvent(this.job);

  final JobModel job;
}

final class JobRemovedEvent extends TaskWatchEvent {
  const JobRemovedEvent(this.jobId);

  final String jobId;
}

final class RunChangedEvent extends TaskWatchEvent {
  const RunChangedEvent(this.run);

  final RunModel run;
}
