// This is a generated file - do not edit.
//
// Generated from queravue/v1/tasks.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// JobKind says what a job does. The spec oneof of Job matches it.
class JobKind extends $pb.ProtobufEnum {
  /// Not set. Rejected.
  static const JobKind JOB_KIND_UNSPECIFIED =
      JobKind._(0, _omitEnumNames ? '' : 'JOB_KIND_UNSPECIFIED');

  /// Run a SQL or Mongo script.
  static const JobKind JOB_KIND_SCRIPT =
      JobKind._(1, _omitEnumNames ? '' : 'JOB_KIND_SCRIPT');

  /// Export a table, collection or saved query to a file.
  static const JobKind JOB_KIND_EXPORT =
      JobKind._(2, _omitEnumNames ? '' : 'JOB_KIND_EXPORT');

  /// Import a file into a table or collection.
  static const JobKind JOB_KIND_IMPORT =
      JobKind._(3, _omitEnumNames ? '' : 'JOB_KIND_IMPORT');

  /// Compare schemas, data or both on a schedule (ADR 0034, 0035).
  static const JobKind JOB_KIND_COMPARE =
      JobKind._(4, _omitEnumNames ? '' : 'JOB_KIND_COMPARE');

  /// Continuous real-time sync (ADR 0036).
  static const JobKind JOB_KIND_SYNC =
      JobKind._(5, _omitEnumNames ? '' : 'JOB_KIND_SYNC');

  static const $core.List<JobKind> values = <JobKind>[
    JOB_KIND_UNSPECIFIED,
    JOB_KIND_SCRIPT,
    JOB_KIND_EXPORT,
    JOB_KIND_IMPORT,
    JOB_KIND_COMPARE,
    JOB_KIND_SYNC,
  ];

  static final $core.List<JobKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static JobKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const JobKind._(super.value, super.name);
}

/// OverlapPolicy says what a fire does while the job still runs.
class OverlapPolicy extends $pb.ProtobufEnum {
  /// Not set. Treated as SKIP.
  static const OverlapPolicy OVERLAP_POLICY_UNSPECIFIED =
      OverlapPolicy._(0, _omitEnumNames ? '' : 'OVERLAP_POLICY_UNSPECIFIED');

  /// Record the new fire as SKIPPED.
  static const OverlapPolicy OVERLAP_POLICY_SKIP =
      OverlapPolicy._(1, _omitEnumNames ? '' : 'OVERLAP_POLICY_SKIP');

  /// Keep at most one waiting run.
  static const OverlapPolicy OVERLAP_POLICY_QUEUE =
      OverlapPolicy._(2, _omitEnumNames ? '' : 'OVERLAP_POLICY_QUEUE');

  static const $core.List<OverlapPolicy> values = <OverlapPolicy>[
    OVERLAP_POLICY_UNSPECIFIED,
    OVERLAP_POLICY_SKIP,
    OVERLAP_POLICY_QUEUE,
  ];

  static final $core.List<OverlapPolicy?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static OverlapPolicy? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const OverlapPolicy._(super.value, super.name);
}

/// CatchUpPolicy says what a missed fire does.
class CatchUpPolicy extends $pb.ProtobufEnum {
  /// Not set. Treated as RUN_ONCE.
  static const CatchUpPolicy CATCH_UP_POLICY_UNSPECIFIED =
      CatchUpPolicy._(0, _omitEnumNames ? '' : 'CATCH_UP_POLICY_UNSPECIFIED');

  /// Record MISSED runs only.
  static const CatchUpPolicy CATCH_UP_POLICY_SKIP =
      CatchUpPolicy._(1, _omitEnumNames ? '' : 'CATCH_UP_POLICY_SKIP');

  /// Run once when the latest missed fire is inside the catch-up window.
  static const CatchUpPolicy CATCH_UP_POLICY_RUN_ONCE =
      CatchUpPolicy._(2, _omitEnumNames ? '' : 'CATCH_UP_POLICY_RUN_ONCE');

  static const $core.List<CatchUpPolicy> values = <CatchUpPolicy>[
    CATCH_UP_POLICY_UNSPECIFIED,
    CATCH_UP_POLICY_SKIP,
    CATCH_UP_POLICY_RUN_ONCE,
  ];

  static final $core.List<CatchUpPolicy?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static CatchUpPolicy? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CatchUpPolicy._(super.value, super.name);
}

/// MissingFilePolicy says what an import does when its file is absent.
class MissingFilePolicy extends $pb.ProtobufEnum {
  /// Not set. Treated as FAIL.
  static const MissingFilePolicy MISSING_FILE_POLICY_UNSPECIFIED =
      MissingFilePolicy._(
          0, _omitEnumNames ? '' : 'MISSING_FILE_POLICY_UNSPECIFIED');

  /// The run fails.
  static const MissingFilePolicy MISSING_FILE_POLICY_FAIL =
      MissingFilePolicy._(1, _omitEnumNames ? '' : 'MISSING_FILE_POLICY_FAIL');

  /// The run is recorded SKIPPED.
  static const MissingFilePolicy MISSING_FILE_POLICY_SKIP =
      MissingFilePolicy._(2, _omitEnumNames ? '' : 'MISSING_FILE_POLICY_SKIP');

  static const $core.List<MissingFilePolicy> values = <MissingFilePolicy>[
    MISSING_FILE_POLICY_UNSPECIFIED,
    MISSING_FILE_POLICY_FAIL,
    MISSING_FILE_POLICY_SKIP,
  ];

  static final $core.List<MissingFilePolicy?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static MissingFilePolicy? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MissingFilePolicy._(super.value, super.name);
}

/// RunStatus is the state of a run.
class RunStatus extends $pb.ProtobufEnum {
  /// Not set.
  static const RunStatus RUN_STATUS_UNSPECIFIED =
      RunStatus._(0, _omitEnumNames ? '' : 'RUN_STATUS_UNSPECIFIED');

  /// Inserted for a fire; waiting for a slot.
  static const RunStatus RUN_STATUS_QUEUED =
      RunStatus._(1, _omitEnumNames ? '' : 'RUN_STATUS_QUEUED');

  /// Executing.
  static const RunStatus RUN_STATUS_RUNNING =
      RunStatus._(2, _omitEnumNames ? '' : 'RUN_STATUS_RUNNING');

  /// Finished without error.
  static const RunStatus RUN_STATUS_SUCCEEDED =
      RunStatus._(3, _omitEnumNames ? '' : 'RUN_STATUS_SUCCEEDED');

  /// Finished with an error after its attempts.
  static const RunStatus RUN_STATUS_FAILED =
      RunStatus._(4, _omitEnumNames ? '' : 'RUN_STATUS_FAILED');

  /// Cancelled by the user.
  static const RunStatus RUN_STATUS_CANCELED =
      RunStatus._(5, _omitEnumNames ? '' : 'RUN_STATUS_CANCELED');

  /// Exceeded its timeout.
  static const RunStatus RUN_STATUS_TIMED_OUT =
      RunStatus._(6, _omitEnumNames ? '' : 'RUN_STATUS_TIMED_OUT');

  /// Not run: overlap, queue limit or wait limit.
  static const RunStatus RUN_STATUS_SKIPPED =
      RunStatus._(7, _omitEnumNames ? '' : 'RUN_STATUS_SKIPPED');

  /// A fire the agent was not running for and the catch-up policy dropped.
  static const RunStatus RUN_STATUS_MISSED =
      RunStatus._(8, _omitEnumNames ? '' : 'RUN_STATUS_MISSED');

  /// Found RUNNING at start; not re-run.
  static const RunStatus RUN_STATUS_INTERRUPTED =
      RunStatus._(9, _omitEnumNames ? '' : 'RUN_STATUS_INTERRUPTED');

  /// Did not return 30 s after cancel or timeout.
  static const RunStatus RUN_STATUS_ABANDONED =
      RunStatus._(10, _omitEnumNames ? '' : 'RUN_STATUS_ABANDONED');

  /// A continuous run stopped until the user acts (ADR 0036).
  static const RunStatus RUN_STATUS_NEEDS_ATTENTION =
      RunStatus._(11, _omitEnumNames ? '' : 'RUN_STATUS_NEEDS_ATTENTION');

  static const $core.List<RunStatus> values = <RunStatus>[
    RUN_STATUS_UNSPECIFIED,
    RUN_STATUS_QUEUED,
    RUN_STATUS_RUNNING,
    RUN_STATUS_SUCCEEDED,
    RUN_STATUS_FAILED,
    RUN_STATUS_CANCELED,
    RUN_STATUS_TIMED_OUT,
    RUN_STATUS_SKIPPED,
    RUN_STATUS_MISSED,
    RUN_STATUS_INTERRUPTED,
    RUN_STATUS_ABANDONED,
    RUN_STATUS_NEEDS_ATTENTION,
  ];

  static final $core.List<RunStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 11);
  static RunStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RunStatus._(super.value, super.name);
}

/// RunTriggerKind says why a run exists.
class RunTriggerKind extends $pb.ProtobufEnum {
  /// Not set.
  static const RunTriggerKind RUN_TRIGGER_KIND_UNSPECIFIED =
      RunTriggerKind._(0, _omitEnumNames ? '' : 'RUN_TRIGGER_KIND_UNSPECIFIED');

  /// A cron trigger fired.
  static const RunTriggerKind RUN_TRIGGER_KIND_CRON =
      RunTriggerKind._(1, _omitEnumNames ? '' : 'RUN_TRIGGER_KIND_CRON');

  /// An interval trigger fired.
  static const RunTriggerKind RUN_TRIGGER_KIND_INTERVAL =
      RunTriggerKind._(2, _omitEnumNames ? '' : 'RUN_TRIGGER_KIND_INTERVAL');

  /// A one-off trigger fired.
  static const RunTriggerKind RUN_TRIGGER_KIND_ONCE =
      RunTriggerKind._(3, _omitEnumNames ? '' : 'RUN_TRIGGER_KIND_ONCE');

  /// A missed fire ran under RUN_ONCE.
  static const RunTriggerKind RUN_TRIGGER_KIND_CATCH_UP =
      RunTriggerKind._(4, _omitEnumNames ? '' : 'RUN_TRIGGER_KIND_CATCH_UP');

  /// RunJobNow.
  static const RunTriggerKind RUN_TRIGGER_KIND_MANUAL =
      RunTriggerKind._(5, _omitEnumNames ? '' : 'RUN_TRIGGER_KIND_MANUAL');

  static const $core.List<RunTriggerKind> values = <RunTriggerKind>[
    RUN_TRIGGER_KIND_UNSPECIFIED,
    RUN_TRIGGER_KIND_CRON,
    RUN_TRIGGER_KIND_INTERVAL,
    RUN_TRIGGER_KIND_ONCE,
    RUN_TRIGGER_KIND_CATCH_UP,
    RUN_TRIGGER_KIND_MANUAL,
  ];

  static final $core.List<RunTriggerKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static RunTriggerKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RunTriggerKind._(super.value, super.name);
}

/// NotifyEvent is an outcome a rule listens for.
class NotifyEvent extends $pb.ProtobufEnum {
  /// Not set. Ignored.
  static const NotifyEvent NOTIFY_EVENT_UNSPECIFIED =
      NotifyEvent._(0, _omitEnumNames ? '' : 'NOTIFY_EVENT_UNSPECIFIED');

  /// Failed, timed out or interrupted.
  static const NotifyEvent NOTIFY_EVENT_FAILURE =
      NotifyEvent._(1, _omitEnumNames ? '' : 'NOTIFY_EVENT_FAILURE');

  /// Succeeded.
  static const NotifyEvent NOTIFY_EVENT_SUCCESS =
      NotifyEvent._(2, _omitEnumNames ? '' : 'NOTIFY_EVENT_SUCCESS');

  /// A fire was missed.
  static const NotifyEvent NOTIFY_EVENT_MISSED =
      NotifyEvent._(3, _omitEnumNames ? '' : 'NOTIFY_EVENT_MISSED');

  static const $core.List<NotifyEvent> values = <NotifyEvent>[
    NOTIFY_EVENT_UNSPECIFIED,
    NOTIFY_EVENT_FAILURE,
    NOTIFY_EVENT_SUCCESS,
    NOTIFY_EVENT_MISSED,
  ];

  static final $core.List<NotifyEvent?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static NotifyEvent? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const NotifyEvent._(super.value, super.name);
}

/// ChannelKind is a notification transport.
class ChannelKind extends $pb.ProtobufEnum {
  /// Not set. Rejected.
  static const ChannelKind CHANNEL_KIND_UNSPECIFIED =
      ChannelKind._(0, _omitEnumNames ? '' : 'CHANNEL_KIND_UNSPECIFIED');

  /// OS notification shown by core.
  static const ChannelKind CHANNEL_KIND_DESKTOP =
      ChannelKind._(1, _omitEnumNames ? '' : 'CHANNEL_KIND_DESKTOP');

  /// Generic JSON webhook.
  static const ChannelKind CHANNEL_KIND_WEBHOOK =
      ChannelKind._(2, _omitEnumNames ? '' : 'CHANNEL_KIND_WEBHOOK');

  /// Slack incoming webhook.
  static const ChannelKind CHANNEL_KIND_SLACK =
      ChannelKind._(3, _omitEnumNames ? '' : 'CHANNEL_KIND_SLACK');

  static const $core.List<ChannelKind> values = <ChannelKind>[
    CHANNEL_KIND_UNSPECIFIED,
    CHANNEL_KIND_DESKTOP,
    CHANNEL_KIND_WEBHOOK,
    CHANNEL_KIND_SLACK,
  ];

  static final $core.List<ChannelKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static ChannelKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ChannelKind._(super.value, super.name);
}

/// DeliveryStatus is the state of one notification delivery.
class DeliveryStatus extends $pb.ProtobufEnum {
  /// Not set.
  static const DeliveryStatus DELIVERY_STATUS_UNSPECIFIED =
      DeliveryStatus._(0, _omitEnumNames ? '' : 'DELIVERY_STATUS_UNSPECIFIED');

  /// Waiting for an attempt or a retry.
  static const DeliveryStatus DELIVERY_STATUS_PENDING =
      DeliveryStatus._(1, _omitEnumNames ? '' : 'DELIVERY_STATUS_PENDING');

  /// Delivered.
  static const DeliveryStatus DELIVERY_STATUS_SENT =
      DeliveryStatus._(2, _omitEnumNames ? '' : 'DELIVERY_STATUS_SENT');

  /// Gave up: attempts used, final 4xx or expired.
  static const DeliveryStatus DELIVERY_STATUS_FAILED =
      DeliveryStatus._(3, _omitEnumNames ? '' : 'DELIVERY_STATUS_FAILED');

  /// Held back by the failure rate limit.
  static const DeliveryStatus DELIVERY_STATUS_SUPPRESSED =
      DeliveryStatus._(4, _omitEnumNames ? '' : 'DELIVERY_STATUS_SUPPRESSED');

  static const $core.List<DeliveryStatus> values = <DeliveryStatus>[
    DELIVERY_STATUS_UNSPECIFIED,
    DELIVERY_STATUS_PENDING,
    DELIVERY_STATUS_SENT,
    DELIVERY_STATUS_FAILED,
    DELIVERY_STATUS_SUPPRESSED,
  ];

  static final $core.List<DeliveryStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static DeliveryStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DeliveryStatus._(super.value, super.name);
}

/// LogLevel is the severity of a run log line.
class LogLevel extends $pb.ProtobufEnum {
  /// Not set. Treated as INFO.
  static const LogLevel LOG_LEVEL_UNSPECIFIED =
      LogLevel._(0, _omitEnumNames ? '' : 'LOG_LEVEL_UNSPECIFIED');

  /// Progress.
  static const LogLevel LOG_LEVEL_INFO =
      LogLevel._(1, _omitEnumNames ? '' : 'LOG_LEVEL_INFO');

  /// Something to look at.
  static const LogLevel LOG_LEVEL_WARN =
      LogLevel._(2, _omitEnumNames ? '' : 'LOG_LEVEL_WARN');

  /// A failure.
  static const LogLevel LOG_LEVEL_ERROR =
      LogLevel._(3, _omitEnumNames ? '' : 'LOG_LEVEL_ERROR');

  static const $core.List<LogLevel> values = <LogLevel>[
    LOG_LEVEL_UNSPECIFIED,
    LOG_LEVEL_INFO,
    LOG_LEVEL_WARN,
    LOG_LEVEL_ERROR,
  ];

  static final $core.List<LogLevel?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static LogLevel? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const LogLevel._(super.value, super.name);
}

/// TaskErrorKind classifies a failure of a call or of a run.
class TaskErrorKind extends $pb.ProtobufEnum {
  /// Unclassified failure.
  static const TaskErrorKind TASK_ERROR_KIND_UNSPECIFIED =
      TaskErrorKind._(0, _omitEnumNames ? '' : 'TASK_ERROR_KIND_UNSPECIFIED');

  /// The call would write to a production connection and was not confirmed.
  /// Nothing was changed.
  static const TaskErrorKind TASK_ERROR_KIND_CONFIRMATION_REQUIRED =
      TaskErrorKind._(
          1, _omitEnumNames ? '' : 'TASK_ERROR_KIND_CONFIRMATION_REQUIRED');

  /// The job or request is invalid.
  static const TaskErrorKind TASK_ERROR_KIND_INVALID =
      TaskErrorKind._(2, _omitEnumNames ? '' : 'TASK_ERROR_KIND_INVALID');

  /// expected_version did not match.
  static const TaskErrorKind TASK_ERROR_KIND_CONFLICT =
      TaskErrorKind._(3, _omitEnumNames ? '' : 'TASK_ERROR_KIND_CONFLICT');

  /// The core, engine, kind or format does not support it.
  static const TaskErrorKind TASK_ERROR_KIND_UNSUPPORTED =
      TaskErrorKind._(4, _omitEnumNames ? '' : 'TASK_ERROR_KIND_UNSUPPORTED');

  /// The keychain is locked, absent or did not answer in time. Retryable.
  static const TaskErrorKind TASK_ERROR_KIND_SECRETS_LOCKED = TaskErrorKind._(
      5, _omitEnumNames ? '' : 'TASK_ERROR_KIND_SECRETS_LOCKED');

  /// A path leaves its output root.
  static const TaskErrorKind TASK_ERROR_KIND_PATH_ESCAPES_ROOT =
      TaskErrorKind._(
          6, _omitEnumNames ? '' : 'TASK_ERROR_KIND_PATH_ESCAPES_ROOT');

  /// The background agent is not running.
  static const TaskErrorKind TASK_ERROR_KIND_AGENT_UNAVAILABLE =
      TaskErrorKind._(
          7, _omitEnumNames ? '' : 'TASK_ERROR_KIND_AGENT_UNAVAILABLE');

  /// Server unreachable or connection lost. Retryable.
  static const TaskErrorKind TASK_ERROR_KIND_NETWORK =
      TaskErrorKind._(8, _omitEnumNames ? '' : 'TASK_ERROR_KIND_NETWORK');

  /// SSH tunnel lost. Retryable.
  static const TaskErrorKind TASK_ERROR_KIND_TUNNEL_LOST =
      TaskErrorKind._(9, _omitEnumNames ? '' : 'TASK_ERROR_KIND_TUNNEL_LOST');

  /// Bad credentials or not permitted. Never retried.
  static const TaskErrorKind TASK_ERROR_KIND_AUTH =
      TaskErrorKind._(10, _omitEnumNames ? '' : 'TASK_ERROR_KIND_AUTH');

  /// A time limit was exceeded.
  static const TaskErrorKind TASK_ERROR_KIND_TIMEOUT =
      TaskErrorKind._(11, _omitEnumNames ? '' : 'TASK_ERROR_KIND_TIMEOUT');

  /// The run was cancelled.
  static const TaskErrorKind TASK_ERROR_KIND_CANCELED =
      TaskErrorKind._(12, _omitEnumNames ? '' : 'TASK_ERROR_KIND_CANCELED');

  /// The input is malformed for its format or language.
  static const TaskErrorKind TASK_ERROR_KIND_PARSE =
      TaskErrorKind._(13, _omitEnumNames ? '' : 'TASK_ERROR_KIND_PARSE');

  /// The mapping names a missing column or a value cannot be coerced.
  static const TaskErrorKind TASK_ERROR_KIND_MAPPING =
      TaskErrorKind._(14, _omitEnumNames ? '' : 'TASK_ERROR_KIND_MAPPING');

  /// The server rejected a row for a constraint.
  static const TaskErrorKind TASK_ERROR_KIND_CONSTRAINT =
      TaskErrorKind._(15, _omitEnumNames ? '' : 'TASK_ERROR_KIND_CONSTRAINT');

  /// The server rejected the operation.
  static const TaskErrorKind TASK_ERROR_KIND_SERVER =
      TaskErrorKind._(16, _omitEnumNames ? '' : 'TASK_ERROR_KIND_SERVER');

  /// The script changed after the production confirmation.
  static const TaskErrorKind TASK_ERROR_KIND_SCRIPT_CHANGED = TaskErrorKind._(
      17, _omitEnumNames ? '' : 'TASK_ERROR_KIND_SCRIPT_CHANGED');

  /// A statement writes and the job has allow_writes off.
  static const TaskErrorKind TASK_ERROR_KIND_WRITE_NOT_ALLOWED =
      TaskErrorKind._(
          18, _omitEnumNames ? '' : 'TASK_ERROR_KIND_WRITE_NOT_ALLOWED');

  /// The binary does not know the job kind.
  static const TaskErrorKind TASK_ERROR_KIND_UNSUPPORTED_KIND = TaskErrorKind._(
      19, _omitEnumNames ? '' : 'TASK_ERROR_KIND_UNSUPPORTED_KIND');

  /// The SSH agent socket is missing.
  static const TaskErrorKind TASK_ERROR_KIND_SSH_AGENT_UNAVAILABLE =
      TaskErrorKind._(
          20, _omitEnumNames ? '' : 'TASK_ERROR_KIND_SSH_AGENT_UNAVAILABLE');

  /// The SSH host key is not trusted yet.
  static const TaskErrorKind TASK_ERROR_KIND_SSH_HOST_KEY_UNKNOWN =
      TaskErrorKind._(
          21, _omitEnumNames ? '' : 'TASK_ERROR_KIND_SSH_HOST_KEY_UNKNOWN');

  /// The SSH host key changed.
  static const TaskErrorKind TASK_ERROR_KIND_SSH_HOST_KEY_CHANGED =
      TaskErrorKind._(
          22, _omitEnumNames ? '' : 'TASK_ERROR_KIND_SSH_HOST_KEY_CHANGED');

  /// The input file is missing.
  static const TaskErrorKind TASK_ERROR_KIND_FILE_MISSING =
      TaskErrorKind._(23, _omitEnumNames ? '' : 'TASK_ERROR_KIND_FILE_MISSING');

  /// A bug in core; the run recovered from a panic.
  static const TaskErrorKind TASK_ERROR_KIND_INTERNAL =
      TaskErrorKind._(24, _omitEnumNames ? '' : 'TASK_ERROR_KIND_INTERNAL');

  static const $core.List<TaskErrorKind> values = <TaskErrorKind>[
    TASK_ERROR_KIND_UNSPECIFIED,
    TASK_ERROR_KIND_CONFIRMATION_REQUIRED,
    TASK_ERROR_KIND_INVALID,
    TASK_ERROR_KIND_CONFLICT,
    TASK_ERROR_KIND_UNSUPPORTED,
    TASK_ERROR_KIND_SECRETS_LOCKED,
    TASK_ERROR_KIND_PATH_ESCAPES_ROOT,
    TASK_ERROR_KIND_AGENT_UNAVAILABLE,
    TASK_ERROR_KIND_NETWORK,
    TASK_ERROR_KIND_TUNNEL_LOST,
    TASK_ERROR_KIND_AUTH,
    TASK_ERROR_KIND_TIMEOUT,
    TASK_ERROR_KIND_CANCELED,
    TASK_ERROR_KIND_PARSE,
    TASK_ERROR_KIND_MAPPING,
    TASK_ERROR_KIND_CONSTRAINT,
    TASK_ERROR_KIND_SERVER,
    TASK_ERROR_KIND_SCRIPT_CHANGED,
    TASK_ERROR_KIND_WRITE_NOT_ALLOWED,
    TASK_ERROR_KIND_UNSUPPORTED_KIND,
    TASK_ERROR_KIND_SSH_AGENT_UNAVAILABLE,
    TASK_ERROR_KIND_SSH_HOST_KEY_UNKNOWN,
    TASK_ERROR_KIND_SSH_HOST_KEY_CHANGED,
    TASK_ERROR_KIND_FILE_MISSING,
    TASK_ERROR_KIND_INTERNAL,
  ];

  static final $core.List<TaskErrorKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 24);
  static TaskErrorKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TaskErrorKind._(super.value, super.name);
}

/// InitialCopyMode says how a sync fills a target that may hold data.
class InitialCopyMode extends $pb.ProtobufEnum {
  /// Not set; means COPY.
  static const InitialCopyMode INITIAL_COPY_MODE_UNSPECIFIED =
      InitialCopyMode._(
          0, _omitEnumNames ? '' : 'INITIAL_COPY_MODE_UNSPECIFIED');

  /// Copy every row from the slot snapshot.
  static const InitialCopyMode INITIAL_COPY_MODE_COPY =
      InitialCopyMode._(1, _omitEnumNames ? '' : 'INITIAL_COPY_MODE_COPY');

  /// Reconcile an existing target with a data diff first.
  static const InitialCopyMode INITIAL_COPY_MODE_RECONCILE =
      InitialCopyMode._(2, _omitEnumNames ? '' : 'INITIAL_COPY_MODE_RECONCILE');

  /// Skip the copy; the target already matches.
  static const InitialCopyMode INITIAL_COPY_MODE_SKIP =
      InitialCopyMode._(3, _omitEnumNames ? '' : 'INITIAL_COPY_MODE_SKIP');

  static const $core.List<InitialCopyMode> values = <InitialCopyMode>[
    INITIAL_COPY_MODE_UNSPECIFIED,
    INITIAL_COPY_MODE_COPY,
    INITIAL_COPY_MODE_RECONCILE,
    INITIAL_COPY_MODE_SKIP,
  ];

  static final $core.List<InitialCopyMode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static InitialCopyMode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const InitialCopyMode._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
