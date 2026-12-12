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

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $1;

import 'compare.pb.dart' as $5;
import 'schema.pb.dart' as $2;
import 'table.pb.dart' as $3;
import 'tasks.pbenum.dart';
import 'transfer.pb.dart' as $4;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'tasks.pbenum.dart';

/// TaskError is a typed failure. The message never contains secrets, row data,
/// statement text or absolute paths.
class TaskError extends $pb.GeneratedMessage {
  factory TaskError({
    TaskErrorKind? kind,
    $core.String? message,
    $core.String? hint,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (message != null) result.message = message;
    if (hint != null) result.hint = hint;
    return result;
  }

  TaskError._();

  factory TaskError.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TaskError.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TaskError',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<TaskErrorKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: TaskErrorKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..aOS(3, _omitFieldNames ? '' : 'hint')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TaskError clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TaskError copyWith(void Function(TaskError) updates) =>
      super.copyWith((message) => updates(message as TaskError)) as TaskError;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TaskError create() => TaskError._();
  @$core.override
  TaskError createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TaskError getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TaskError>(create);
  static TaskError? _defaultInstance;

  /// Failure class.
  @$pb.TagNumber(1)
  TaskErrorKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(TaskErrorKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Human-readable detail.
  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);

  /// What the user can do about it.
  @$pb.TagNumber(3)
  $core.String get hint => $_getSZ(2);
  @$pb.TagNumber(3)
  set hint($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHint() => $_has(2);
  @$pb.TagNumber(3)
  void clearHint() => $_clearField(3);
}

enum Trigger_Schedule { cron, interval, once, notSet }

/// Trigger says when a job fires.
class Trigger extends $pb.GeneratedMessage {
  factory Trigger({
    $core.String? id,
    $core.bool? enabled,
    CronSchedule? cron,
    IntervalSchedule? interval,
    OnceSchedule? once,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (enabled != null) result.enabled = enabled;
    if (cron != null) result.cron = cron;
    if (interval != null) result.interval = interval;
    if (once != null) result.once = once;
    return result;
  }

  Trigger._();

  factory Trigger.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Trigger.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Trigger_Schedule> _Trigger_ScheduleByTag = {
    10: Trigger_Schedule.cron,
    11: Trigger_Schedule.interval,
    12: Trigger_Schedule.once,
    0: Trigger_Schedule.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Trigger',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [10, 11, 12])
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOB(2, _omitFieldNames ? '' : 'enabled')
    ..aOM<CronSchedule>(10, _omitFieldNames ? '' : 'cron',
        subBuilder: CronSchedule.create)
    ..aOM<IntervalSchedule>(11, _omitFieldNames ? '' : 'interval',
        subBuilder: IntervalSchedule.create)
    ..aOM<OnceSchedule>(12, _omitFieldNames ? '' : 'once',
        subBuilder: OnceSchedule.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Trigger clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Trigger copyWith(void Function(Trigger) updates) =>
      super.copyWith((message) => updates(message as Trigger)) as Trigger;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Trigger create() => Trigger._();
  @$core.override
  Trigger createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Trigger getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Trigger>(create);
  static Trigger? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  Trigger_Schedule whichSchedule() => _Trigger_ScheduleByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  void clearSchedule() => $_clearField($_whichOneof(0));

  /// Stable id within the job.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Disabled triggers never fire.
  @$pb.TagNumber(2)
  $core.bool get enabled => $_getBF(1);
  @$pb.TagNumber(2)
  set enabled($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEnabled() => $_has(1);
  @$pb.TagNumber(2)
  void clearEnabled() => $_clearField(2);

  /// Cron expression in a time zone.
  @$pb.TagNumber(10)
  CronSchedule get cron => $_getN(2);
  @$pb.TagNumber(10)
  set cron(CronSchedule value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasCron() => $_has(2);
  @$pb.TagNumber(10)
  void clearCron() => $_clearField(10);
  @$pb.TagNumber(10)
  CronSchedule ensureCron() => $_ensure(2);

  /// Fixed-rate interval.
  @$pb.TagNumber(11)
  IntervalSchedule get interval => $_getN(3);
  @$pb.TagNumber(11)
  set interval(IntervalSchedule value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasInterval() => $_has(3);
  @$pb.TagNumber(11)
  void clearInterval() => $_clearField(11);
  @$pb.TagNumber(11)
  IntervalSchedule ensureInterval() => $_ensure(3);

  /// One instant; the trigger disables itself after firing.
  @$pb.TagNumber(12)
  OnceSchedule get once => $_getN(4);
  @$pb.TagNumber(12)
  set once(OnceSchedule value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasOnce() => $_has(4);
  @$pb.TagNumber(12)
  void clearOnce() => $_clearField(12);
  @$pb.TagNumber(12)
  OnceSchedule ensureOnce() => $_ensure(4);
}

/// CronSchedule is a five-field cron expression or an @alias.
class CronSchedule extends $pb.GeneratedMessage {
  factory CronSchedule({
    $core.String? expression,
    $core.String? timeZone,
  }) {
    final result = create();
    if (expression != null) result.expression = expression;
    if (timeZone != null) result.timeZone = timeZone;
    return result;
  }

  CronSchedule._();

  factory CronSchedule.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CronSchedule.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CronSchedule',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'expression')
    ..aOS(2, _omitFieldNames ? '' : 'timeZone')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CronSchedule clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CronSchedule copyWith(void Function(CronSchedule) updates) =>
      super.copyWith((message) => updates(message as CronSchedule))
          as CronSchedule;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CronSchedule create() => CronSchedule._();
  @$core.override
  CronSchedule createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CronSchedule getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CronSchedule>(create);
  static CronSchedule? _defaultInstance;

  /// Expression, e.g. "0 2 * * *" or "@daily".
  @$pb.TagNumber(1)
  $core.String get expression => $_getSZ(0);
  @$pb.TagNumber(1)
  set expression($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasExpression() => $_has(0);
  @$pb.TagNumber(1)
  void clearExpression() => $_clearField(1);

  /// IANA zone name. Never "local".
  @$pb.TagNumber(2)
  $core.String get timeZone => $_getSZ(1);
  @$pb.TagNumber(2)
  set timeZone($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTimeZone() => $_has(1);
  @$pb.TagNumber(2)
  void clearTimeZone() => $_clearField(2);
}

/// IntervalSchedule fires every N seconds from an anchor, without drift.
class IntervalSchedule extends $pb.GeneratedMessage {
  factory IntervalSchedule({
    $core.int? everySeconds,
    $1.Timestamp? anchor,
  }) {
    final result = create();
    if (everySeconds != null) result.everySeconds = everySeconds;
    if (anchor != null) result.anchor = anchor;
    return result;
  }

  IntervalSchedule._();

  factory IntervalSchedule.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory IntervalSchedule.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'IntervalSchedule',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'everySeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..aOM<$1.Timestamp>(2, _omitFieldNames ? '' : 'anchor',
        subBuilder: $1.Timestamp.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  IntervalSchedule clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  IntervalSchedule copyWith(void Function(IntervalSchedule) updates) =>
      super.copyWith((message) => updates(message as IntervalSchedule))
          as IntervalSchedule;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static IntervalSchedule create() => IntervalSchedule._();
  @$core.override
  IntervalSchedule createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static IntervalSchedule getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<IntervalSchedule>(create);
  static IntervalSchedule? _defaultInstance;

  /// Seconds between fires; at least 60.
  @$pb.TagNumber(1)
  $core.int get everySeconds => $_getIZ(0);
  @$pb.TagNumber(1)
  set everySeconds($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEverySeconds() => $_has(0);
  @$pb.TagNumber(1)
  void clearEverySeconds() => $_clearField(1);

  /// First fire; later fires are anchor plus multiples of the interval.
  @$pb.TagNumber(2)
  $1.Timestamp get anchor => $_getN(1);
  @$pb.TagNumber(2)
  set anchor($1.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasAnchor() => $_has(1);
  @$pb.TagNumber(2)
  void clearAnchor() => $_clearField(2);
  @$pb.TagNumber(2)
  $1.Timestamp ensureAnchor() => $_ensure(1);
}

/// OnceSchedule fires once.
class OnceSchedule extends $pb.GeneratedMessage {
  factory OnceSchedule({
    $1.Timestamp? at,
  }) {
    final result = create();
    if (at != null) result.at = at;
    return result;
  }

  OnceSchedule._();

  factory OnceSchedule.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory OnceSchedule.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OnceSchedule',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<$1.Timestamp>(1, _omitFieldNames ? '' : 'at',
        subBuilder: $1.Timestamp.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OnceSchedule clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OnceSchedule copyWith(void Function(OnceSchedule) updates) =>
      super.copyWith((message) => updates(message as OnceSchedule))
          as OnceSchedule;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static OnceSchedule create() => OnceSchedule._();
  @$core.override
  OnceSchedule createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static OnceSchedule getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<OnceSchedule>(create);
  static OnceSchedule? _defaultInstance;

  /// Instant to fire at.
  @$pb.TagNumber(1)
  $1.Timestamp get at => $_getN(0);
  @$pb.TagNumber(1)
  set at($1.Timestamp value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasAt() => $_has(0);
  @$pb.TagNumber(1)
  void clearAt() => $_clearField(1);
  @$pb.TagNumber(1)
  $1.Timestamp ensureAt() => $_ensure(0);
}

/// RetryPolicy retries transient failures within one run.
class RetryPolicy extends $pb.GeneratedMessage {
  factory RetryPolicy({
    $core.int? maxAttempts,
    $core.int? initialBackoffSeconds,
    $core.double? factor,
    $core.int? maxBackoffSeconds,
  }) {
    final result = create();
    if (maxAttempts != null) result.maxAttempts = maxAttempts;
    if (initialBackoffSeconds != null)
      result.initialBackoffSeconds = initialBackoffSeconds;
    if (factor != null) result.factor = factor;
    if (maxBackoffSeconds != null) result.maxBackoffSeconds = maxBackoffSeconds;
    return result;
  }

  RetryPolicy._();

  factory RetryPolicy.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RetryPolicy.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RetryPolicy',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'maxAttempts',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'initialBackoffSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..aD(3, _omitFieldNames ? '' : 'factor')
    ..aI(4, _omitFieldNames ? '' : 'maxBackoffSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RetryPolicy clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RetryPolicy copyWith(void Function(RetryPolicy) updates) =>
      super.copyWith((message) => updates(message as RetryPolicy))
          as RetryPolicy;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RetryPolicy create() => RetryPolicy._();
  @$core.override
  RetryPolicy createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RetryPolicy getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RetryPolicy>(create);
  static RetryPolicy? _defaultInstance;

  /// Total attempts; 0 means the kind's default.
  @$pb.TagNumber(1)
  $core.int get maxAttempts => $_getIZ(0);
  @$pb.TagNumber(1)
  set maxAttempts($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMaxAttempts() => $_has(0);
  @$pb.TagNumber(1)
  void clearMaxAttempts() => $_clearField(1);

  /// Wait before the second attempt in seconds; 0 means 30.
  @$pb.TagNumber(2)
  $core.int get initialBackoffSeconds => $_getIZ(1);
  @$pb.TagNumber(2)
  set initialBackoffSeconds($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasInitialBackoffSeconds() => $_has(1);
  @$pb.TagNumber(2)
  void clearInitialBackoffSeconds() => $_clearField(2);

  /// Backoff multiplier; 0 means 2.
  @$pb.TagNumber(3)
  $core.double get factor => $_getN(2);
  @$pb.TagNumber(3)
  set factor($core.double value) => $_setDouble(2, value);
  @$pb.TagNumber(3)
  $core.bool hasFactor() => $_has(2);
  @$pb.TagNumber(3)
  void clearFactor() => $_clearField(3);

  /// Largest wait in seconds; 0 means 600.
  @$pb.TagNumber(4)
  $core.int get maxBackoffSeconds => $_getIZ(3);
  @$pb.TagNumber(4)
  set maxBackoffSeconds($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMaxBackoffSeconds() => $_has(3);
  @$pb.TagNumber(4)
  void clearMaxBackoffSeconds() => $_clearField(4);
}

/// JobPolicy tunes execution.
class JobPolicy extends $pb.GeneratedMessage {
  factory JobPolicy({
    OverlapPolicy? overlap,
    $core.int? timeoutSeconds,
    RetryPolicy? retry,
    CatchUpPolicy? catchUp,
    $core.int? catchUpWindowSeconds,
  }) {
    final result = create();
    if (overlap != null) result.overlap = overlap;
    if (timeoutSeconds != null) result.timeoutSeconds = timeoutSeconds;
    if (retry != null) result.retry = retry;
    if (catchUp != null) result.catchUp = catchUp;
    if (catchUpWindowSeconds != null)
      result.catchUpWindowSeconds = catchUpWindowSeconds;
    return result;
  }

  JobPolicy._();

  factory JobPolicy.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory JobPolicy.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'JobPolicy',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<OverlapPolicy>(1, _omitFieldNames ? '' : 'overlap',
        enumValues: OverlapPolicy.values)
    ..aI(2, _omitFieldNames ? '' : 'timeoutSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..aOM<RetryPolicy>(3, _omitFieldNames ? '' : 'retry',
        subBuilder: RetryPolicy.create)
    ..aE<CatchUpPolicy>(4, _omitFieldNames ? '' : 'catchUp',
        enumValues: CatchUpPolicy.values)
    ..aI(5, _omitFieldNames ? '' : 'catchUpWindowSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  JobPolicy clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  JobPolicy copyWith(void Function(JobPolicy) updates) =>
      super.copyWith((message) => updates(message as JobPolicy)) as JobPolicy;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static JobPolicy create() => JobPolicy._();
  @$core.override
  JobPolicy createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static JobPolicy getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<JobPolicy>(create);
  static JobPolicy? _defaultInstance;

  /// What a fire does while the job runs.
  @$pb.TagNumber(1)
  OverlapPolicy get overlap => $_getN(0);
  @$pb.TagNumber(1)
  set overlap(OverlapPolicy value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasOverlap() => $_has(0);
  @$pb.TagNumber(1)
  void clearOverlap() => $_clearField(1);

  /// Per-run timeout in seconds; 0 means 3600; allowed 10 to 86400.
  @$pb.TagNumber(2)
  $core.int get timeoutSeconds => $_getIZ(1);
  @$pb.TagNumber(2)
  set timeoutSeconds($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTimeoutSeconds() => $_has(1);
  @$pb.TagNumber(2)
  void clearTimeoutSeconds() => $_clearField(2);

  /// Retries.
  @$pb.TagNumber(3)
  RetryPolicy get retry => $_getN(2);
  @$pb.TagNumber(3)
  set retry(RetryPolicy value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasRetry() => $_has(2);
  @$pb.TagNumber(3)
  void clearRetry() => $_clearField(3);
  @$pb.TagNumber(3)
  RetryPolicy ensureRetry() => $_ensure(2);

  /// What a missed fire does.
  @$pb.TagNumber(4)
  CatchUpPolicy get catchUp => $_getN(3);
  @$pb.TagNumber(4)
  set catchUp(CatchUpPolicy value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasCatchUp() => $_has(3);
  @$pb.TagNumber(4)
  void clearCatchUp() => $_clearField(4);

  /// Longest age of a missed fire that still runs, in seconds; 0 means 21600.
  @$pb.TagNumber(5)
  $core.int get catchUpWindowSeconds => $_getIZ(4);
  @$pb.TagNumber(5)
  set catchUpWindowSeconds($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasCatchUpWindowSeconds() => $_has(4);
  @$pb.TagNumber(5)
  void clearCatchUpWindowSeconds() => $_clearField(5);
}

/// NotifyRule sends run outcomes to a channel.
class NotifyRule extends $pb.GeneratedMessage {
  factory NotifyRule({
    $core.String? channelId,
    $core.Iterable<NotifyEvent>? events,
  }) {
    final result = create();
    if (channelId != null) result.channelId = channelId;
    if (events != null) result.events.addAll(events);
    return result;
  }

  NotifyRule._();

  factory NotifyRule.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory NotifyRule.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'NotifyRule',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'channelId')
    ..pc<NotifyEvent>(2, _omitFieldNames ? '' : 'events', $pb.PbFieldType.KE,
        valueOf: NotifyEvent.valueOf,
        enumValues: NotifyEvent.values,
        defaultEnumValue: NotifyEvent.NOTIFY_EVENT_UNSPECIFIED)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NotifyRule clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NotifyRule copyWith(void Function(NotifyRule) updates) =>
      super.copyWith((message) => updates(message as NotifyRule)) as NotifyRule;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static NotifyRule create() => NotifyRule._();
  @$core.override
  NotifyRule createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static NotifyRule getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<NotifyRule>(create);
  static NotifyRule? _defaultInstance;

  /// Channel id.
  @$pb.TagNumber(1)
  $core.String get channelId => $_getSZ(0);
  @$pb.TagNumber(1)
  set channelId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasChannelId() => $_has(0);
  @$pb.TagNumber(1)
  void clearChannelId() => $_clearField(1);

  /// Outcomes that notify.
  @$pb.TagNumber(2)
  $pb.PbList<NotifyEvent> get events => $_getList(1);
}

enum ScriptSpec_Source { file, inlineText, notSet }

/// ScriptSpec runs a script on the job's connection.
class ScriptSpec extends $pb.GeneratedMessage {
  factory ScriptSpec({
    WorkspaceFileRef? file,
    $core.String? inlineText,
    $core.bool? allowWrites,
  }) {
    final result = create();
    if (file != null) result.file = file;
    if (inlineText != null) result.inlineText = inlineText;
    if (allowWrites != null) result.allowWrites = allowWrites;
    return result;
  }

  ScriptSpec._();

  factory ScriptSpec.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ScriptSpec.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ScriptSpec_Source> _ScriptSpec_SourceByTag =
      {
    1: ScriptSpec_Source.file,
    2: ScriptSpec_Source.inlineText,
    0: ScriptSpec_Source.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ScriptSpec',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2])
    ..aOM<WorkspaceFileRef>(1, _omitFieldNames ? '' : 'file',
        subBuilder: WorkspaceFileRef.create)
    ..aOS(2, _omitFieldNames ? '' : 'inlineText')
    ..aOB(3, _omitFieldNames ? '' : 'allowWrites')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ScriptSpec clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ScriptSpec copyWith(void Function(ScriptSpec) updates) =>
      super.copyWith((message) => updates(message as ScriptSpec)) as ScriptSpec;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ScriptSpec create() => ScriptSpec._();
  @$core.override
  ScriptSpec createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ScriptSpec getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ScriptSpec>(create);
  static ScriptSpec? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  ScriptSpec_Source whichSource() => _ScriptSpec_SourceByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearSource() => $_clearField($_whichOneof(0));

  /// A workspace file.
  @$pb.TagNumber(1)
  WorkspaceFileRef get file => $_getN(0);
  @$pb.TagNumber(1)
  set file(WorkspaceFileRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasFile() => $_has(0);
  @$pb.TagNumber(1)
  void clearFile() => $_clearField(1);
  @$pb.TagNumber(1)
  WorkspaceFileRef ensureFile() => $_ensure(0);

  /// Script text, hashed at save.
  @$pb.TagNumber(2)
  $core.String get inlineText => $_getSZ(1);
  @$pb.TagNumber(2)
  set inlineText($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasInlineText() => $_has(1);
  @$pb.TagNumber(2)
  void clearInlineText() => $_clearField(2);

  /// Statements that write are allowed. Defaults to false on production.
  @$pb.TagNumber(3)
  $core.bool get allowWrites => $_getBF(2);
  @$pb.TagNumber(3)
  set allowWrites($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAllowWrites() => $_has(2);
  @$pb.TagNumber(3)
  void clearAllowWrites() => $_clearField(3);
}

/// WorkspaceFileRef names a saved script.
class WorkspaceFileRef extends $pb.GeneratedMessage {
  factory WorkspaceFileRef({
    $core.String? rootId,
    $core.String? path,
  }) {
    final result = create();
    if (rootId != null) result.rootId = rootId;
    if (path != null) result.path = path;
    return result;
  }

  WorkspaceFileRef._();

  factory WorkspaceFileRef.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory WorkspaceFileRef.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'WorkspaceFileRef',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'rootId')
    ..aOS(2, _omitFieldNames ? '' : 'path')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WorkspaceFileRef clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WorkspaceFileRef copyWith(void Function(WorkspaceFileRef) updates) =>
      super.copyWith((message) => updates(message as WorkspaceFileRef))
          as WorkspaceFileRef;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static WorkspaceFileRef create() => WorkspaceFileRef._();
  @$core.override
  WorkspaceFileRef createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static WorkspaceFileRef getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<WorkspaceFileRef>(create);
  static WorkspaceFileRef? _defaultInstance;

  /// Workspace root id.
  @$pb.TagNumber(1)
  $core.String get rootId => $_getSZ(0);
  @$pb.TagNumber(1)
  set rootId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRootId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRootId() => $_clearField(1);

  /// Path relative to the root.
  @$pb.TagNumber(2)
  $core.String get path => $_getSZ(1);
  @$pb.TagNumber(2)
  set path($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPath() => $_has(1);
  @$pb.TagNumber(2)
  void clearPath() => $_clearField(2);
}

enum ExportSource_Source { table, collection, savedQuery, notSet }

/// ExportSource selects what an export job writes.
class ExportSource extends $pb.GeneratedMessage {
  factory ExportSource({
    ExportTableSource? table,
    ExportCollectionSource? collection,
    WorkspaceFileRef? savedQuery,
  }) {
    final result = create();
    if (table != null) result.table = table;
    if (collection != null) result.collection = collection;
    if (savedQuery != null) result.savedQuery = savedQuery;
    return result;
  }

  ExportSource._();

  factory ExportSource.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ExportSource.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ExportSource_Source>
      _ExportSource_SourceByTag = {
    1: ExportSource_Source.table,
    2: ExportSource_Source.collection,
    3: ExportSource_Source.savedQuery,
    0: ExportSource_Source.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExportSource',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3])
    ..aOM<ExportTableSource>(1, _omitFieldNames ? '' : 'table',
        subBuilder: ExportTableSource.create)
    ..aOM<ExportCollectionSource>(2, _omitFieldNames ? '' : 'collection',
        subBuilder: ExportCollectionSource.create)
    ..aOM<WorkspaceFileRef>(3, _omitFieldNames ? '' : 'savedQuery',
        subBuilder: WorkspaceFileRef.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExportSource clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExportSource copyWith(void Function(ExportSource) updates) =>
      super.copyWith((message) => updates(message as ExportSource))
          as ExportSource;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ExportSource create() => ExportSource._();
  @$core.override
  ExportSource createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ExportSource getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExportSource>(create);
  static ExportSource? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  ExportSource_Source whichSource() =>
      _ExportSource_SourceByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearSource() => $_clearField($_whichOneof(0));

  /// A table.
  @$pb.TagNumber(1)
  ExportTableSource get table => $_getN(0);
  @$pb.TagNumber(1)
  set table(ExportTableSource value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTable() => $_has(0);
  @$pb.TagNumber(1)
  void clearTable() => $_clearField(1);
  @$pb.TagNumber(1)
  ExportTableSource ensureTable() => $_ensure(0);

  /// A collection.
  @$pb.TagNumber(2)
  ExportCollectionSource get collection => $_getN(1);
  @$pb.TagNumber(2)
  set collection(ExportCollectionSource value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasCollection() => $_has(1);
  @$pb.TagNumber(2)
  void clearCollection() => $_clearField(2);
  @$pb.TagNumber(2)
  ExportCollectionSource ensureCollection() => $_ensure(1);

  /// A saved query.
  @$pb.TagNumber(3)
  WorkspaceFileRef get savedQuery => $_getN(2);
  @$pb.TagNumber(3)
  set savedQuery(WorkspaceFileRef value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasSavedQuery() => $_has(2);
  @$pb.TagNumber(3)
  void clearSavedQuery() => $_clearField(3);
  @$pb.TagNumber(3)
  WorkspaceFileRef ensureSavedQuery() => $_ensure(2);
}

/// ExportTableSource selects a table, as ExportTableRequest does.
class ExportTableSource extends $pb.GeneratedMessage {
  factory ExportTableSource({
    $2.TableRef? table,
    $3.TableFilter? filter,
    $core.Iterable<$3.SortClause>? sort,
    $core.Iterable<$core.String>? columns,
  }) {
    final result = create();
    if (table != null) result.table = table;
    if (filter != null) result.filter = filter;
    if (sort != null) result.sort.addAll(sort);
    if (columns != null) result.columns.addAll(columns);
    return result;
  }

  ExportTableSource._();

  factory ExportTableSource.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ExportTableSource.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExportTableSource',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<$2.TableRef>(1, _omitFieldNames ? '' : 'table',
        subBuilder: $2.TableRef.create)
    ..aOM<$3.TableFilter>(2, _omitFieldNames ? '' : 'filter',
        subBuilder: $3.TableFilter.create)
    ..pPM<$3.SortClause>(3, _omitFieldNames ? '' : 'sort',
        subBuilder: $3.SortClause.create)
    ..pPS(4, _omitFieldNames ? '' : 'columns')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExportTableSource clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExportTableSource copyWith(void Function(ExportTableSource) updates) =>
      super.copyWith((message) => updates(message as ExportTableSource))
          as ExportTableSource;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ExportTableSource create() => ExportTableSource._();
  @$core.override
  ExportTableSource createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ExportTableSource getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExportTableSource>(create);
  static ExportTableSource? _defaultInstance;

  /// Table to export.
  @$pb.TagNumber(1)
  $2.TableRef get table => $_getN(0);
  @$pb.TagNumber(1)
  set table($2.TableRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTable() => $_has(0);
  @$pb.TagNumber(1)
  void clearTable() => $_clearField(1);
  @$pb.TagNumber(1)
  $2.TableRef ensureTable() => $_ensure(0);

  /// Optional filter.
  @$pb.TagNumber(2)
  $3.TableFilter get filter => $_getN(1);
  @$pb.TagNumber(2)
  set filter($3.TableFilter value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasFilter() => $_has(1);
  @$pb.TagNumber(2)
  void clearFilter() => $_clearField(2);
  @$pb.TagNumber(2)
  $3.TableFilter ensureFilter() => $_ensure(1);

  /// Optional sort.
  @$pb.TagNumber(3)
  $pb.PbList<$3.SortClause> get sort => $_getList(2);

  /// Columns in output order; empty means all.
  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get columns => $_getList(3);
}

/// ExportCollectionSource selects documents, as ExportCollectionRequest does.
class ExportCollectionSource extends $pb.GeneratedMessage {
  factory ExportCollectionSource({
    $4.CollectionRef? collection,
    $core.String? filterEjson,
    $core.String? projectionEjson,
    $core.String? sortEjson,
    $core.Iterable<$core.String>? fieldPaths,
  }) {
    final result = create();
    if (collection != null) result.collection = collection;
    if (filterEjson != null) result.filterEjson = filterEjson;
    if (projectionEjson != null) result.projectionEjson = projectionEjson;
    if (sortEjson != null) result.sortEjson = sortEjson;
    if (fieldPaths != null) result.fieldPaths.addAll(fieldPaths);
    return result;
  }

  ExportCollectionSource._();

  factory ExportCollectionSource.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ExportCollectionSource.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExportCollectionSource',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<$4.CollectionRef>(1, _omitFieldNames ? '' : 'collection',
        subBuilder: $4.CollectionRef.create)
    ..aOS(2, _omitFieldNames ? '' : 'filterEjson')
    ..aOS(3, _omitFieldNames ? '' : 'projectionEjson')
    ..aOS(4, _omitFieldNames ? '' : 'sortEjson')
    ..pPS(5, _omitFieldNames ? '' : 'fieldPaths')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExportCollectionSource clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExportCollectionSource copyWith(
          void Function(ExportCollectionSource) updates) =>
      super.copyWith((message) => updates(message as ExportCollectionSource))
          as ExportCollectionSource;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ExportCollectionSource create() => ExportCollectionSource._();
  @$core.override
  ExportCollectionSource createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ExportCollectionSource getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExportCollectionSource>(create);
  static ExportCollectionSource? _defaultInstance;

  /// Collection to export.
  @$pb.TagNumber(1)
  $4.CollectionRef get collection => $_getN(0);
  @$pb.TagNumber(1)
  set collection($4.CollectionRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasCollection() => $_has(0);
  @$pb.TagNumber(1)
  void clearCollection() => $_clearField(1);
  @$pb.TagNumber(1)
  $4.CollectionRef ensureCollection() => $_ensure(0);

  /// Filter as relaxed EJSON.
  @$pb.TagNumber(2)
  $core.String get filterEjson => $_getSZ(1);
  @$pb.TagNumber(2)
  set filterEjson($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasFilterEjson() => $_has(1);
  @$pb.TagNumber(2)
  void clearFilterEjson() => $_clearField(2);

  /// Projection as relaxed EJSON.
  @$pb.TagNumber(3)
  $core.String get projectionEjson => $_getSZ(2);
  @$pb.TagNumber(3)
  set projectionEjson($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasProjectionEjson() => $_has(2);
  @$pb.TagNumber(3)
  void clearProjectionEjson() => $_clearField(3);

  /// Sort as relaxed EJSON.
  @$pb.TagNumber(4)
  $core.String get sortEjson => $_getSZ(3);
  @$pb.TagNumber(4)
  set sortEjson($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSortEjson() => $_has(3);
  @$pb.TagNumber(4)
  void clearSortEjson() => $_clearField(4);

  /// CSV, TSV and Parquet: dotted field paths that become columns.
  @$pb.TagNumber(5)
  $pb.PbList<$core.String> get fieldPaths => $_getList(4);
}

/// ExportSpec writes a file under an output root.
class ExportSpec extends $pb.GeneratedMessage {
  factory ExportSpec({
    ExportSource? source,
    $4.ExportOptions? options,
    $core.String? outputRootId,
    $core.String? nameTemplate,
    $core.int? keepLastN,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (options != null) result.options = options;
    if (outputRootId != null) result.outputRootId = outputRootId;
    if (nameTemplate != null) result.nameTemplate = nameTemplate;
    if (keepLastN != null) result.keepLastN = keepLastN;
    return result;
  }

  ExportSpec._();

  factory ExportSpec.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ExportSpec.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExportSpec',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<ExportSource>(1, _omitFieldNames ? '' : 'source',
        subBuilder: ExportSource.create)
    ..aOM<$4.ExportOptions>(2, _omitFieldNames ? '' : 'options',
        subBuilder: $4.ExportOptions.create)
    ..aOS(3, _omitFieldNames ? '' : 'outputRootId')
    ..aOS(4, _omitFieldNames ? '' : 'nameTemplate')
    ..aI(5, _omitFieldNames ? '' : 'keepLastN', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExportSpec clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExportSpec copyWith(void Function(ExportSpec) updates) =>
      super.copyWith((message) => updates(message as ExportSpec)) as ExportSpec;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ExportSpec create() => ExportSpec._();
  @$core.override
  ExportSpec createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ExportSpec getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExportSpec>(create);
  static ExportSpec? _defaultInstance;

  /// What to export.
  @$pb.TagNumber(1)
  ExportSource get source => $_getN(0);
  @$pb.TagNumber(1)
  set source(ExportSource value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);
  @$pb.TagNumber(1)
  ExportSource ensureSource() => $_ensure(0);

  /// Format and its options.
  @$pb.TagNumber(2)
  $4.ExportOptions get options => $_getN(1);
  @$pb.TagNumber(2)
  set options($4.ExportOptions value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasOptions() => $_has(1);
  @$pb.TagNumber(2)
  void clearOptions() => $_clearField(2);
  @$pb.TagNumber(2)
  $4.ExportOptions ensureOptions() => $_ensure(1);

  /// Output root id.
  @$pb.TagNumber(3)
  $core.String get outputRootId => $_getSZ(2);
  @$pb.TagNumber(3)
  set outputRootId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasOutputRootId() => $_has(2);
  @$pb.TagNumber(3)
  void clearOutputRootId() => $_clearField(3);

  /// File name template: {job} {date} {datetime} {run} {ext}, in the
  /// trigger's zone. A clash gets -2.
  @$pb.TagNumber(4)
  $core.String get nameTemplate => $_getSZ(3);
  @$pb.TagNumber(4)
  set nameTemplate($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNameTemplate() => $_has(3);
  @$pb.TagNumber(4)
  void clearNameTemplate() => $_clearField(4);

  /// Keep this many newest files of the job; 0 keeps all. Only files recorded
  /// by the job's own runs are deleted.
  @$pb.TagNumber(5)
  $core.int get keepLastN => $_getIZ(4);
  @$pb.TagNumber(5)
  set keepLastN($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasKeepLastN() => $_has(4);
  @$pb.TagNumber(5)
  void clearKeepLastN() => $_clearField(5);
}

enum ImportTarget_Target { existingTable, newTable, collection, notSet }

/// ImportTarget says where imported rows go.
class ImportTarget extends $pb.GeneratedMessage {
  factory ImportTarget({
    $2.TableRef? existingTable,
    $4.NewTable? newTable,
    $4.CollectionRef? collection,
  }) {
    final result = create();
    if (existingTable != null) result.existingTable = existingTable;
    if (newTable != null) result.newTable = newTable;
    if (collection != null) result.collection = collection;
    return result;
  }

  ImportTarget._();

  factory ImportTarget.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ImportTarget.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ImportTarget_Target>
      _ImportTarget_TargetByTag = {
    1: ImportTarget_Target.existingTable,
    2: ImportTarget_Target.newTable,
    3: ImportTarget_Target.collection,
    0: ImportTarget_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ImportTarget',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3])
    ..aOM<$2.TableRef>(1, _omitFieldNames ? '' : 'existingTable',
        subBuilder: $2.TableRef.create)
    ..aOM<$4.NewTable>(2, _omitFieldNames ? '' : 'newTable',
        subBuilder: $4.NewTable.create)
    ..aOM<$4.CollectionRef>(3, _omitFieldNames ? '' : 'collection',
        subBuilder: $4.CollectionRef.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ImportTarget clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ImportTarget copyWith(void Function(ImportTarget) updates) =>
      super.copyWith((message) => updates(message as ImportTarget))
          as ImportTarget;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ImportTarget create() => ImportTarget._();
  @$core.override
  ImportTarget createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ImportTarget getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ImportTarget>(create);
  static ImportTarget? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  ImportTarget_Target whichTarget() =>
      _ImportTarget_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearTarget() => $_clearField($_whichOneof(0));

  /// An existing table.
  @$pb.TagNumber(1)
  $2.TableRef get existingTable => $_getN(0);
  @$pb.TagNumber(1)
  set existingTable($2.TableRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasExistingTable() => $_has(0);
  @$pb.TagNumber(1)
  void clearExistingTable() => $_clearField(1);
  @$pb.TagNumber(1)
  $2.TableRef ensureExistingTable() => $_ensure(0);

  /// A table to create first.
  @$pb.TagNumber(2)
  $4.NewTable get newTable => $_getN(1);
  @$pb.TagNumber(2)
  set newTable($4.NewTable value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasNewTable() => $_has(1);
  @$pb.TagNumber(2)
  void clearNewTable() => $_clearField(2);
  @$pb.TagNumber(2)
  $4.NewTable ensureNewTable() => $_ensure(1);

  /// A collection.
  @$pb.TagNumber(3)
  $4.CollectionRef get collection => $_getN(2);
  @$pb.TagNumber(3)
  set collection($4.CollectionRef value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasCollection() => $_has(2);
  @$pb.TagNumber(3)
  void clearCollection() => $_clearField(3);
  @$pb.TagNumber(3)
  $4.CollectionRef ensureCollection() => $_ensure(2);
}

/// ImportSpec loads a file from an output root.
class ImportSpec extends $pb.GeneratedMessage {
  factory ImportSpec({
    $core.String? inputRootId,
    $core.String? path,
    $4.TransferFormat? format,
    $4.TransferFormatOptions? formatOptions,
    ImportTarget? target,
    $core.Iterable<$4.ColumnMapping>? mappings,
    $4.ImportErrorPolicy? errorPolicy,
    $core.int? maxRowErrors,
    MissingFilePolicy? missingFile,
  }) {
    final result = create();
    if (inputRootId != null) result.inputRootId = inputRootId;
    if (path != null) result.path = path;
    if (format != null) result.format = format;
    if (formatOptions != null) result.formatOptions = formatOptions;
    if (target != null) result.target = target;
    if (mappings != null) result.mappings.addAll(mappings);
    if (errorPolicy != null) result.errorPolicy = errorPolicy;
    if (maxRowErrors != null) result.maxRowErrors = maxRowErrors;
    if (missingFile != null) result.missingFile = missingFile;
    return result;
  }

  ImportSpec._();

  factory ImportSpec.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ImportSpec.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ImportSpec',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'inputRootId')
    ..aOS(2, _omitFieldNames ? '' : 'path')
    ..aE<$4.TransferFormat>(3, _omitFieldNames ? '' : 'format',
        enumValues: $4.TransferFormat.values)
    ..aOM<$4.TransferFormatOptions>(4, _omitFieldNames ? '' : 'formatOptions',
        subBuilder: $4.TransferFormatOptions.create)
    ..aOM<ImportTarget>(5, _omitFieldNames ? '' : 'target',
        subBuilder: ImportTarget.create)
    ..pPM<$4.ColumnMapping>(6, _omitFieldNames ? '' : 'mappings',
        subBuilder: $4.ColumnMapping.create)
    ..aE<$4.ImportErrorPolicy>(7, _omitFieldNames ? '' : 'errorPolicy',
        enumValues: $4.ImportErrorPolicy.values)
    ..aI(8, _omitFieldNames ? '' : 'maxRowErrors',
        fieldType: $pb.PbFieldType.OU3)
    ..aE<MissingFilePolicy>(9, _omitFieldNames ? '' : 'missingFile',
        enumValues: MissingFilePolicy.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ImportSpec clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ImportSpec copyWith(void Function(ImportSpec) updates) =>
      super.copyWith((message) => updates(message as ImportSpec)) as ImportSpec;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ImportSpec create() => ImportSpec._();
  @$core.override
  ImportSpec createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ImportSpec getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ImportSpec>(create);
  static ImportSpec? _defaultInstance;

  /// Input root id.
  @$pb.TagNumber(1)
  $core.String get inputRootId => $_getSZ(0);
  @$pb.TagNumber(1)
  set inputRootId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasInputRootId() => $_has(0);
  @$pb.TagNumber(1)
  void clearInputRootId() => $_clearField(1);

  /// File path relative to the root.
  @$pb.TagNumber(2)
  $core.String get path => $_getSZ(1);
  @$pb.TagNumber(2)
  set path($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPath() => $_has(1);
  @$pb.TagNumber(2)
  void clearPath() => $_clearField(2);

  /// File format.
  @$pb.TagNumber(3)
  $4.TransferFormat get format => $_getN(2);
  @$pb.TagNumber(3)
  set format($4.TransferFormat value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasFormat() => $_has(2);
  @$pb.TagNumber(3)
  void clearFormat() => $_clearField(3);

  /// Format details.
  @$pb.TagNumber(4)
  $4.TransferFormatOptions get formatOptions => $_getN(3);
  @$pb.TagNumber(4)
  set formatOptions($4.TransferFormatOptions value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasFormatOptions() => $_has(3);
  @$pb.TagNumber(4)
  void clearFormatOptions() => $_clearField(4);
  @$pb.TagNumber(4)
  $4.TransferFormatOptions ensureFormatOptions() => $_ensure(3);

  /// Where rows go.
  @$pb.TagNumber(5)
  ImportTarget get target => $_getN(4);
  @$pb.TagNumber(5)
  set target(ImportTarget value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasTarget() => $_has(4);
  @$pb.TagNumber(5)
  void clearTarget() => $_clearField(5);
  @$pb.TagNumber(5)
  ImportTarget ensureTarget() => $_ensure(4);

  /// Column mapping fixed at save.
  @$pb.TagNumber(6)
  $pb.PbList<$4.ColumnMapping> get mappings => $_getList(5);

  /// What a bad row does.
  @$pb.TagNumber(7)
  $4.ImportErrorPolicy get errorPolicy => $_getN(6);
  @$pb.TagNumber(7)
  set errorPolicy($4.ImportErrorPolicy value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasErrorPolicy() => $_has(6);
  @$pb.TagNumber(7)
  void clearErrorPolicy() => $_clearField(7);

  /// SKIP: stop after this many bad rows; 0 means 1000.
  @$pb.TagNumber(8)
  $core.int get maxRowErrors => $_getIZ(7);
  @$pb.TagNumber(8)
  set maxRowErrors($core.int value) => $_setUnsignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasMaxRowErrors() => $_has(7);
  @$pb.TagNumber(8)
  void clearMaxRowErrors() => $_clearField(8);

  /// What a missing file does.
  @$pb.TagNumber(9)
  MissingFilePolicy get missingFile => $_getN(8);
  @$pb.TagNumber(9)
  set missingFile(MissingFilePolicy value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasMissingFile() => $_has(8);
  @$pb.TagNumber(9)
  void clearMissingFile() => $_clearField(9);
}

/// ConfirmationPin records the production confirmation of a job.
class ConfirmationPin extends $pb.GeneratedMessage {
  factory ConfirmationPin({
    $core.String? contentHash,
    $1.Timestamp? confirmedAt,
    $core.Iterable<$core.String>? classes,
  }) {
    final result = create();
    if (contentHash != null) result.contentHash = contentHash;
    if (confirmedAt != null) result.confirmedAt = confirmedAt;
    if (classes != null) result.classes.addAll(classes);
    return result;
  }

  ConfirmationPin._();

  factory ConfirmationPin.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ConfirmationPin.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConfirmationPin',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'contentHash')
    ..aOM<$1.Timestamp>(2, _omitFieldNames ? '' : 'confirmedAt',
        subBuilder: $1.Timestamp.create)
    ..pPS(3, _omitFieldNames ? '' : 'classes')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConfirmationPin clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConfirmationPin copyWith(void Function(ConfirmationPin) updates) =>
      super.copyWith((message) => updates(message as ConfirmationPin))
          as ConfirmationPin;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ConfirmationPin create() => ConfirmationPin._();
  @$core.override
  ConfirmationPin createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ConfirmationPin getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ConfirmationPin>(create);
  static ConfirmationPin? _defaultInstance;

  /// SHA-256 of the script or import spec, hex.
  @$pb.TagNumber(1)
  $core.String get contentHash => $_getSZ(0);
  @$pb.TagNumber(1)
  set contentHash($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasContentHash() => $_has(0);
  @$pb.TagNumber(1)
  void clearContentHash() => $_clearField(1);

  /// When the user confirmed.
  @$pb.TagNumber(2)
  $1.Timestamp get confirmedAt => $_getN(1);
  @$pb.TagNumber(2)
  set confirmedAt($1.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasConfirmedAt() => $_has(1);
  @$pb.TagNumber(2)
  void clearConfirmedAt() => $_clearField(2);
  @$pb.TagNumber(2)
  $1.Timestamp ensureConfirmedAt() => $_ensure(1);

  /// Statement classes the user saw, e.g. "write", "ddl".
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get classes => $_getList(2);
}

enum Job_Spec { script, export, import, sync, compare, notSet }

/// Job is a scheduled unit of work. It stores the connection id, never
/// credentials.
class Job extends $pb.GeneratedMessage {
  factory Job({
    $core.String? id,
    $core.String? name,
    $core.bool? enabled,
    $core.String? connectionId,
    JobKind? kind,
    $core.Iterable<Trigger>? triggers,
    JobPolicy? policy,
    $core.Iterable<NotifyRule>? notify,
    $fixnum.Int64? version,
    ScriptSpec? script,
    ExportSpec? export,
    ImportSpec? import,
    $1.Timestamp? createdAt,
    $1.Timestamp? updatedAt,
    ConfirmationPin? pin,
    TaskError? definitionError,
    SyncSpec? sync,
    CompareSpec? compare,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (enabled != null) result.enabled = enabled;
    if (connectionId != null) result.connectionId = connectionId;
    if (kind != null) result.kind = kind;
    if (triggers != null) result.triggers.addAll(triggers);
    if (policy != null) result.policy = policy;
    if (notify != null) result.notify.addAll(notify);
    if (version != null) result.version = version;
    if (script != null) result.script = script;
    if (export != null) result.export = export;
    if (import != null) result.import = import;
    if (createdAt != null) result.createdAt = createdAt;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (pin != null) result.pin = pin;
    if (definitionError != null) result.definitionError = definitionError;
    if (sync != null) result.sync = sync;
    if (compare != null) result.compare = compare;
    return result;
  }

  Job._();

  factory Job.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Job.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Job_Spec> _Job_SpecByTag = {
    10: Job_Spec.script,
    11: Job_Spec.export,
    12: Job_Spec.import,
    18: Job_Spec.sync,
    19: Job_Spec.compare,
    0: Job_Spec.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Job',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [10, 11, 12, 18, 19])
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOB(3, _omitFieldNames ? '' : 'enabled')
    ..aOS(4, _omitFieldNames ? '' : 'connectionId')
    ..aE<JobKind>(5, _omitFieldNames ? '' : 'kind', enumValues: JobKind.values)
    ..pPM<Trigger>(6, _omitFieldNames ? '' : 'triggers',
        subBuilder: Trigger.create)
    ..aOM<JobPolicy>(7, _omitFieldNames ? '' : 'policy',
        subBuilder: JobPolicy.create)
    ..pPM<NotifyRule>(8, _omitFieldNames ? '' : 'notify',
        subBuilder: NotifyRule.create)
    ..a<$fixnum.Int64>(9, _omitFieldNames ? '' : 'version', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<ScriptSpec>(10, _omitFieldNames ? '' : 'script',
        subBuilder: ScriptSpec.create)
    ..aOM<ExportSpec>(11, _omitFieldNames ? '' : 'export',
        subBuilder: ExportSpec.create)
    ..aOM<ImportSpec>(12, _omitFieldNames ? '' : 'import',
        subBuilder: ImportSpec.create)
    ..aOM<$1.Timestamp>(14, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $1.Timestamp.create)
    ..aOM<$1.Timestamp>(15, _omitFieldNames ? '' : 'updatedAt',
        subBuilder: $1.Timestamp.create)
    ..aOM<ConfirmationPin>(16, _omitFieldNames ? '' : 'pin',
        subBuilder: ConfirmationPin.create)
    ..aOM<TaskError>(17, _omitFieldNames ? '' : 'definitionError',
        subBuilder: TaskError.create)
    ..aOM<SyncSpec>(18, _omitFieldNames ? '' : 'sync',
        subBuilder: SyncSpec.create)
    ..aOM<CompareSpec>(19, _omitFieldNames ? '' : 'compare',
        subBuilder: CompareSpec.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Job clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Job copyWith(void Function(Job) updates) =>
      super.copyWith((message) => updates(message as Job)) as Job;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Job create() => Job._();
  @$core.override
  Job createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Job getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Job>(create);
  static Job? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(18)
  @$pb.TagNumber(19)
  Job_Spec whichSpec() => _Job_SpecByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(18)
  @$pb.TagNumber(19)
  void clearSpec() => $_clearField($_whichOneof(0));

  /// Job id; assigned by core on create.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Display name.
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// Disabled jobs never fire.
  @$pb.TagNumber(3)
  $core.bool get enabled => $_getBF(2);
  @$pb.TagNumber(3)
  set enabled($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasEnabled() => $_has(2);
  @$pb.TagNumber(3)
  void clearEnabled() => $_clearField(3);

  /// Saved connection id.
  @$pb.TagNumber(4)
  $core.String get connectionId => $_getSZ(3);
  @$pb.TagNumber(4)
  set connectionId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasConnectionId() => $_has(3);
  @$pb.TagNumber(4)
  void clearConnectionId() => $_clearField(4);

  /// Kind; matches the spec.
  @$pb.TagNumber(5)
  JobKind get kind => $_getN(4);
  @$pb.TagNumber(5)
  set kind(JobKind value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasKind() => $_has(4);
  @$pb.TagNumber(5)
  void clearKind() => $_clearField(5);

  /// At most 8 triggers.
  @$pb.TagNumber(6)
  $pb.PbList<Trigger> get triggers => $_getList(5);

  /// Execution policy.
  @$pb.TagNumber(7)
  JobPolicy get policy => $_getN(6);
  @$pb.TagNumber(7)
  set policy(JobPolicy value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasPolicy() => $_has(6);
  @$pb.TagNumber(7)
  void clearPolicy() => $_clearField(7);
  @$pb.TagNumber(7)
  JobPolicy ensurePolicy() => $_ensure(6);

  /// Notification rules.
  @$pb.TagNumber(8)
  $pb.PbList<NotifyRule> get notify => $_getList(7);

  /// Optimistic concurrency counter; set by core.
  @$pb.TagNumber(9)
  $fixnum.Int64 get version => $_getI64(8);
  @$pb.TagNumber(9)
  set version($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasVersion() => $_has(8);
  @$pb.TagNumber(9)
  void clearVersion() => $_clearField(9);

  /// SCRIPT.
  @$pb.TagNumber(10)
  ScriptSpec get script => $_getN(9);
  @$pb.TagNumber(10)
  set script(ScriptSpec value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasScript() => $_has(9);
  @$pb.TagNumber(10)
  void clearScript() => $_clearField(10);
  @$pb.TagNumber(10)
  ScriptSpec ensureScript() => $_ensure(9);

  /// EXPORT.
  @$pb.TagNumber(11)
  ExportSpec get export => $_getN(10);
  @$pb.TagNumber(11)
  set export(ExportSpec value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasExport() => $_has(10);
  @$pb.TagNumber(11)
  void clearExport() => $_clearField(11);
  @$pb.TagNumber(11)
  ExportSpec ensureExport() => $_ensure(10);

  /// IMPORT.
  @$pb.TagNumber(12)
  ImportSpec get import => $_getN(11);
  @$pb.TagNumber(12)
  set import(ImportSpec value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasImport() => $_has(11);
  @$pb.TagNumber(12)
  void clearImport() => $_clearField(12);
  @$pb.TagNumber(12)
  ImportSpec ensureImport() => $_ensure(11);

  /// Set by core.
  @$pb.TagNumber(14)
  $1.Timestamp get createdAt => $_getN(12);
  @$pb.TagNumber(14)
  set createdAt($1.Timestamp value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasCreatedAt() => $_has(12);
  @$pb.TagNumber(14)
  void clearCreatedAt() => $_clearField(14);
  @$pb.TagNumber(14)
  $1.Timestamp ensureCreatedAt() => $_ensure(12);

  /// Set by core.
  @$pb.TagNumber(15)
  $1.Timestamp get updatedAt => $_getN(13);
  @$pb.TagNumber(15)
  set updatedAt($1.Timestamp value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasUpdatedAt() => $_has(13);
  @$pb.TagNumber(15)
  void clearUpdatedAt() => $_clearField(15);
  @$pb.TagNumber(15)
  $1.Timestamp ensureUpdatedAt() => $_ensure(13);

  /// Production confirmation; set by core, ignored on input.
  @$pb.TagNumber(16)
  ConfirmationPin get pin => $_getN(14);
  @$pb.TagNumber(16)
  set pin(ConfirmationPin value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasPin() => $_has(14);
  @$pb.TagNumber(16)
  void clearPin() => $_clearField(16);
  @$pb.TagNumber(16)
  ConfirmationPin ensurePin() => $_ensure(14);

  /// Set by core when the stored definition is invalid.
  @$pb.TagNumber(17)
  TaskError get definitionError => $_getN(15);
  @$pb.TagNumber(17)
  set definitionError(TaskError value) => $_setField(17, value);
  @$pb.TagNumber(17)
  $core.bool hasDefinitionError() => $_has(15);
  @$pb.TagNumber(17)
  void clearDefinitionError() => $_clearField(17);
  @$pb.TagNumber(17)
  TaskError ensureDefinitionError() => $_ensure(15);

  /// SYNC.
  @$pb.TagNumber(18)
  SyncSpec get sync => $_getN(16);
  @$pb.TagNumber(18)
  set sync(SyncSpec value) => $_setField(18, value);
  @$pb.TagNumber(18)
  $core.bool hasSync() => $_has(16);
  @$pb.TagNumber(18)
  void clearSync() => $_clearField(18);
  @$pb.TagNumber(18)
  SyncSpec ensureSync() => $_ensure(16);

  /// COMPARE. Field 13 stays reserved (buf breaking); 19 is used instead.
  @$pb.TagNumber(19)
  CompareSpec get compare => $_getN(17);
  @$pb.TagNumber(19)
  set compare(CompareSpec value) => $_setField(19, value);
  @$pb.TagNumber(19)
  $core.bool hasCompare() => $_has(17);
  @$pb.TagNumber(19)
  void clearCompare() => $_clearField(19);
  @$pb.TagNumber(19)
  CompareSpec ensureCompare() => $_ensure(17);
}

/// CompareSpec is a scheduled schema and/or data comparison. It never stores
/// diff results; each run writes counts to its log and summary.
class CompareSpec extends $pb.GeneratedMessage {
  factory CompareSpec({
    $core.String? sourceConnectionId,
    $core.String? targetConnectionId,
    $core.String? sourceDatabase,
    $core.String? targetDatabase,
    $core.bool? schema,
    $core.bool? data,
    $core.Iterable<$5.TablePair>? pairs,
    $fixnum.Int64? driftThreshold,
    $core.bool? notifyOnDrift,
  }) {
    final result = create();
    if (sourceConnectionId != null)
      result.sourceConnectionId = sourceConnectionId;
    if (targetConnectionId != null)
      result.targetConnectionId = targetConnectionId;
    if (sourceDatabase != null) result.sourceDatabase = sourceDatabase;
    if (targetDatabase != null) result.targetDatabase = targetDatabase;
    if (schema != null) result.schema = schema;
    if (data != null) result.data = data;
    if (pairs != null) result.pairs.addAll(pairs);
    if (driftThreshold != null) result.driftThreshold = driftThreshold;
    if (notifyOnDrift != null) result.notifyOnDrift = notifyOnDrift;
    return result;
  }

  CompareSpec._();

  factory CompareSpec.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CompareSpec.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CompareSpec',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sourceConnectionId')
    ..aOS(2, _omitFieldNames ? '' : 'targetConnectionId')
    ..aOS(3, _omitFieldNames ? '' : 'sourceDatabase')
    ..aOS(4, _omitFieldNames ? '' : 'targetDatabase')
    ..aOB(5, _omitFieldNames ? '' : 'schema')
    ..aOB(6, _omitFieldNames ? '' : 'data')
    ..pPM<$5.TablePair>(7, _omitFieldNames ? '' : 'pairs',
        subBuilder: $5.TablePair.create)
    ..a<$fixnum.Int64>(
        8, _omitFieldNames ? '' : 'driftThreshold', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(9, _omitFieldNames ? '' : 'notifyOnDrift')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompareSpec clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompareSpec copyWith(void Function(CompareSpec) updates) =>
      super.copyWith((message) => updates(message as CompareSpec))
          as CompareSpec;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CompareSpec create() => CompareSpec._();
  @$core.override
  CompareSpec createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CompareSpec getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CompareSpec>(create);
  static CompareSpec? _defaultInstance;

  /// Source connection id.
  @$pb.TagNumber(1)
  $core.String get sourceConnectionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sourceConnectionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSourceConnectionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSourceConnectionId() => $_clearField(1);

  /// Target connection id.
  @$pb.TagNumber(2)
  $core.String get targetConnectionId => $_getSZ(1);
  @$pb.TagNumber(2)
  set targetConnectionId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetConnectionId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetConnectionId() => $_clearField(2);

  /// Source database; empty for the default.
  @$pb.TagNumber(3)
  $core.String get sourceDatabase => $_getSZ(2);
  @$pb.TagNumber(3)
  set sourceDatabase($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSourceDatabase() => $_has(2);
  @$pb.TagNumber(3)
  void clearSourceDatabase() => $_clearField(3);

  /// Target database; empty for the default.
  @$pb.TagNumber(4)
  $core.String get targetDatabase => $_getSZ(3);
  @$pb.TagNumber(4)
  set targetDatabase($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTargetDatabase() => $_has(3);
  @$pb.TagNumber(4)
  void clearTargetDatabase() => $_clearField(4);

  /// Compare schemas.
  @$pb.TagNumber(5)
  $core.bool get schema => $_getBF(4);
  @$pb.TagNumber(5)
  set schema($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSchema() => $_has(4);
  @$pb.TagNumber(5)
  void clearSchema() => $_clearField(5);

  /// Compare data of the pairs.
  @$pb.TagNumber(6)
  $core.bool get data => $_getBF(5);
  @$pb.TagNumber(6)
  set data($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasData() => $_has(5);
  @$pb.TagNumber(6)
  void clearData() => $_clearField(6);

  /// Pairs for the data comparison, including ignored columns.
  @$pb.TagNumber(7)
  $pb.PbList<$5.TablePair> get pairs => $_getList(6);

  /// Run counts above which the run notifies; 0 means any difference.
  @$pb.TagNumber(8)
  $fixnum.Int64 get driftThreshold => $_getI64(7);
  @$pb.TagNumber(8)
  set driftThreshold($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasDriftThreshold() => $_has(7);
  @$pb.TagNumber(8)
  void clearDriftThreshold() => $_clearField(8);

  /// Notify when the comparison finds a difference.
  @$pb.TagNumber(9)
  $core.bool get notifyOnDrift => $_getBF(8);
  @$pb.TagNumber(9)
  set notifyOnDrift($core.bool value) => $_setBool(8, value);
  @$pb.TagNumber(9)
  $core.bool hasNotifyOnDrift() => $_has(8);
  @$pb.TagNumber(9)
  void clearNotifyOnDrift() => $_clearField(9);
}

/// SyncSpec is a continuous real-time sync (ADR 0036).
class SyncSpec extends $pb.GeneratedMessage {
  factory SyncSpec({
    $core.String? sourceConnectionId,
    $core.String? targetConnectionId,
    $core.Iterable<$5.TablePair>? tables,
    InitialCopyMode? initialCopy,
    $fixnum.Int64? retainedBytesLimit,
    $core.bool? replayDeletes,
    $core.String? sourceHandle,
    $core.bool? allowUnboundedWal,
    $core.int? lagLimitSeconds,
  }) {
    final result = create();
    if (sourceConnectionId != null)
      result.sourceConnectionId = sourceConnectionId;
    if (targetConnectionId != null)
      result.targetConnectionId = targetConnectionId;
    if (tables != null) result.tables.addAll(tables);
    if (initialCopy != null) result.initialCopy = initialCopy;
    if (retainedBytesLimit != null)
      result.retainedBytesLimit = retainedBytesLimit;
    if (replayDeletes != null) result.replayDeletes = replayDeletes;
    if (sourceHandle != null) result.sourceHandle = sourceHandle;
    if (allowUnboundedWal != null) result.allowUnboundedWal = allowUnboundedWal;
    if (lagLimitSeconds != null) result.lagLimitSeconds = lagLimitSeconds;
    return result;
  }

  SyncSpec._();

  factory SyncSpec.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SyncSpec.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncSpec',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sourceConnectionId')
    ..aOS(2, _omitFieldNames ? '' : 'targetConnectionId')
    ..pPM<$5.TablePair>(3, _omitFieldNames ? '' : 'tables',
        subBuilder: $5.TablePair.create)
    ..aE<InitialCopyMode>(4, _omitFieldNames ? '' : 'initialCopy',
        enumValues: InitialCopyMode.values)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'retainedBytesLimit', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(6, _omitFieldNames ? '' : 'replayDeletes')
    ..aOS(7, _omitFieldNames ? '' : 'sourceHandle')
    ..aOB(8, _omitFieldNames ? '' : 'allowUnboundedWal')
    ..aI(9, _omitFieldNames ? '' : 'lagLimitSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncSpec clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncSpec copyWith(void Function(SyncSpec) updates) =>
      super.copyWith((message) => updates(message as SyncSpec)) as SyncSpec;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SyncSpec create() => SyncSpec._();
  @$core.override
  SyncSpec createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SyncSpec getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SyncSpec>(create);
  static SyncSpec? _defaultInstance;

  /// Source connection id.
  @$pb.TagNumber(1)
  $core.String get sourceConnectionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sourceConnectionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSourceConnectionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSourceConnectionId() => $_clearField(1);

  /// Target connection id.
  @$pb.TagNumber(2)
  $core.String get targetConnectionId => $_getSZ(1);
  @$pb.TagNumber(2)
  set targetConnectionId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetConnectionId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetConnectionId() => $_clearField(2);

  /// Tables to sync, with mapping and ignored columns.
  @$pb.TagNumber(3)
  $pb.PbList<$5.TablePair> get tables => $_getList(2);

  /// Initial copy mode.
  @$pb.TagNumber(4)
  InitialCopyMode get initialCopy => $_getN(3);
  @$pb.TagNumber(4)
  set initialCopy(InitialCopyMode value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasInitialCopy() => $_has(3);
  @$pb.TagNumber(4)
  void clearInitialCopy() => $_clearField(4);

  /// Pause the job and notify when the source retains more than this; 0 uses the default.
  @$pb.TagNumber(5)
  $fixnum.Int64 get retainedBytesLimit => $_getI64(4);
  @$pb.TagNumber(5)
  set retainedBytesLimit($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRetainedBytesLimit() => $_has(4);
  @$pb.TagNumber(5)
  void clearRetainedBytesLimit() => $_clearField(5);

  /// Replay deletes and truncates on the target; off by default.
  @$pb.TagNumber(6)
  $core.bool get replayDeletes => $_getBF(5);
  @$pb.TagNumber(6)
  set replayDeletes($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasReplayDeletes() => $_has(5);
  @$pb.TagNumber(6)
  void clearReplayDeletes() => $_clearField(6);

  /// Opaque source-specific name of the slot or resume point, set by core.
  @$pb.TagNumber(7)
  $core.String get sourceHandle => $_getSZ(6);
  @$pb.TagNumber(7)
  set sourceHandle($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasSourceHandle() => $_has(6);
  @$pb.TagNumber(7)
  void clearSourceHandle() => $_clearField(7);

  /// The user accepted a source with no max_slot_wal_keep_size limit.
  @$pb.TagNumber(8)
  $core.bool get allowUnboundedWal => $_getBF(7);
  @$pb.TagNumber(8)
  set allowUnboundedWal($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasAllowUnboundedWal() => $_has(7);
  @$pb.TagNumber(8)
  void clearAllowUnboundedWal() => $_clearField(8);

  /// Stop the job and notify when target lag exceeds this many seconds; 0 uses the default of 30 minutes.
  @$pb.TagNumber(9)
  $core.int get lagLimitSeconds => $_getIZ(8);
  @$pb.TagNumber(9)
  set lagLimitSeconds($core.int value) => $_setUnsignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasLagLimitSeconds() => $_has(8);
  @$pb.TagNumber(9)
  void clearLagLimitSeconds() => $_clearField(9);
}

/// RunSummary holds counts of a finished or running run. Never row data.
class RunSummary extends $pb.GeneratedMessage {
  factory RunSummary({
    $fixnum.Int64? rows,
    $fixnum.Int64? bytes,
    $core.int? statements,
    $core.String? outputPath,
    $fixnum.Int64? rowsSkipped,
  }) {
    final result = create();
    if (rows != null) result.rows = rows;
    if (bytes != null) result.bytes = bytes;
    if (statements != null) result.statements = statements;
    if (outputPath != null) result.outputPath = outputPath;
    if (rowsSkipped != null) result.rowsSkipped = rowsSkipped;
    return result;
  }

  RunSummary._();

  factory RunSummary.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RunSummary.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RunSummary',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'rows', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'bytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(3, _omitFieldNames ? '' : 'statements', fieldType: $pb.PbFieldType.OU3)
    ..aOS(4, _omitFieldNames ? '' : 'outputPath')
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'rowsSkipped', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunSummary clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunSummary copyWith(void Function(RunSummary) updates) =>
      super.copyWith((message) => updates(message as RunSummary)) as RunSummary;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RunSummary create() => RunSummary._();
  @$core.override
  RunSummary createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RunSummary getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RunSummary>(create);
  static RunSummary? _defaultInstance;

  /// Rows or documents read, written or committed.
  @$pb.TagNumber(1)
  $fixnum.Int64 get rows => $_getI64(0);
  @$pb.TagNumber(1)
  set rows($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRows() => $_has(0);
  @$pb.TagNumber(1)
  void clearRows() => $_clearField(1);

  /// Bytes written or read.
  @$pb.TagNumber(2)
  $fixnum.Int64 get bytes => $_getI64(1);
  @$pb.TagNumber(2)
  set bytes($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBytes() => $_has(1);
  @$pb.TagNumber(2)
  void clearBytes() => $_clearField(2);

  /// Statements executed (scripts).
  @$pb.TagNumber(3)
  $core.int get statements => $_getIZ(2);
  @$pb.TagNumber(3)
  set statements($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasStatements() => $_has(2);
  @$pb.TagNumber(3)
  void clearStatements() => $_clearField(3);

  /// Output file path relative to its root.
  @$pb.TagNumber(4)
  $core.String get outputPath => $_getSZ(3);
  @$pb.TagNumber(4)
  set outputPath($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasOutputPath() => $_has(3);
  @$pb.TagNumber(4)
  void clearOutputPath() => $_clearField(4);

  /// Rows skipped under the SKIP policy (imports).
  @$pb.TagNumber(5)
  $fixnum.Int64 get rowsSkipped => $_getI64(4);
  @$pb.TagNumber(5)
  set rowsSkipped($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRowsSkipped() => $_has(4);
  @$pb.TagNumber(5)
  void clearRowsSkipped() => $_clearField(5);
}

/// NotificationDelivery is one notification of a run.
class NotificationDelivery extends $pb.GeneratedMessage {
  factory NotificationDelivery({
    $core.String? channelId,
    $core.String? channelName,
    DeliveryStatus? status,
    $core.int? attempts,
    $core.int? lastHttpStatus,
    $1.Timestamp? lastAttemptAt,
  }) {
    final result = create();
    if (channelId != null) result.channelId = channelId;
    if (channelName != null) result.channelName = channelName;
    if (status != null) result.status = status;
    if (attempts != null) result.attempts = attempts;
    if (lastHttpStatus != null) result.lastHttpStatus = lastHttpStatus;
    if (lastAttemptAt != null) result.lastAttemptAt = lastAttemptAt;
    return result;
  }

  NotificationDelivery._();

  factory NotificationDelivery.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory NotificationDelivery.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'NotificationDelivery',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'channelId')
    ..aOS(2, _omitFieldNames ? '' : 'channelName')
    ..aE<DeliveryStatus>(3, _omitFieldNames ? '' : 'status',
        enumValues: DeliveryStatus.values)
    ..aI(4, _omitFieldNames ? '' : 'attempts', fieldType: $pb.PbFieldType.OU3)
    ..aI(5, _omitFieldNames ? '' : 'lastHttpStatus',
        fieldType: $pb.PbFieldType.OU3)
    ..aOM<$1.Timestamp>(6, _omitFieldNames ? '' : 'lastAttemptAt',
        subBuilder: $1.Timestamp.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NotificationDelivery clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NotificationDelivery copyWith(void Function(NotificationDelivery) updates) =>
      super.copyWith((message) => updates(message as NotificationDelivery))
          as NotificationDelivery;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static NotificationDelivery create() => NotificationDelivery._();
  @$core.override
  NotificationDelivery createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static NotificationDelivery getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<NotificationDelivery>(create);
  static NotificationDelivery? _defaultInstance;

  /// Channel id.
  @$pb.TagNumber(1)
  $core.String get channelId => $_getSZ(0);
  @$pb.TagNumber(1)
  set channelId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasChannelId() => $_has(0);
  @$pb.TagNumber(1)
  void clearChannelId() => $_clearField(1);

  /// Channel name at send time.
  @$pb.TagNumber(2)
  $core.String get channelName => $_getSZ(1);
  @$pb.TagNumber(2)
  set channelName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasChannelName() => $_has(1);
  @$pb.TagNumber(2)
  void clearChannelName() => $_clearField(2);

  /// State.
  @$pb.TagNumber(3)
  DeliveryStatus get status => $_getN(2);
  @$pb.TagNumber(3)
  set status(DeliveryStatus value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasStatus() => $_has(2);
  @$pb.TagNumber(3)
  void clearStatus() => $_clearField(3);

  /// Attempts so far.
  @$pb.TagNumber(4)
  $core.int get attempts => $_getIZ(3);
  @$pb.TagNumber(4)
  set attempts($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAttempts() => $_has(3);
  @$pb.TagNumber(4)
  void clearAttempts() => $_clearField(4);

  /// Last HTTP status, 0 when none.
  @$pb.TagNumber(5)
  $core.int get lastHttpStatus => $_getIZ(4);
  @$pb.TagNumber(5)
  set lastHttpStatus($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLastHttpStatus() => $_has(4);
  @$pb.TagNumber(5)
  void clearLastHttpStatus() => $_clearField(5);

  /// Last attempt.
  @$pb.TagNumber(6)
  $1.Timestamp get lastAttemptAt => $_getN(5);
  @$pb.TagNumber(6)
  set lastAttemptAt($1.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasLastAttemptAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearLastAttemptAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $1.Timestamp ensureLastAttemptAt() => $_ensure(5);
}

/// Run is one execution of a job.
class Run extends $pb.GeneratedMessage {
  factory Run({
    $core.String? id,
    $core.String? jobId,
    $core.String? jobName,
    JobKind? kind,
    RunStatus? status,
    $core.int? attempt,
    RunTriggerKind? triggerKind,
    $1.Timestamp? scheduledAt,
    $1.Timestamp? startedAt,
    $1.Timestamp? finishedAt,
    RunSummary? summary,
    TaskError? error,
    $core.Iterable<NotificationDelivery>? deliveries,
    $core.String? reason,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (jobId != null) result.jobId = jobId;
    if (jobName != null) result.jobName = jobName;
    if (kind != null) result.kind = kind;
    if (status != null) result.status = status;
    if (attempt != null) result.attempt = attempt;
    if (triggerKind != null) result.triggerKind = triggerKind;
    if (scheduledAt != null) result.scheduledAt = scheduledAt;
    if (startedAt != null) result.startedAt = startedAt;
    if (finishedAt != null) result.finishedAt = finishedAt;
    if (summary != null) result.summary = summary;
    if (error != null) result.error = error;
    if (deliveries != null) result.deliveries.addAll(deliveries);
    if (reason != null) result.reason = reason;
    return result;
  }

  Run._();

  factory Run.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Run.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Run',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'jobId')
    ..aOS(3, _omitFieldNames ? '' : 'jobName')
    ..aE<JobKind>(4, _omitFieldNames ? '' : 'kind', enumValues: JobKind.values)
    ..aE<RunStatus>(5, _omitFieldNames ? '' : 'status',
        enumValues: RunStatus.values)
    ..aI(6, _omitFieldNames ? '' : 'attempt', fieldType: $pb.PbFieldType.OU3)
    ..aE<RunTriggerKind>(7, _omitFieldNames ? '' : 'triggerKind',
        enumValues: RunTriggerKind.values)
    ..aOM<$1.Timestamp>(8, _omitFieldNames ? '' : 'scheduledAt',
        subBuilder: $1.Timestamp.create)
    ..aOM<$1.Timestamp>(9, _omitFieldNames ? '' : 'startedAt',
        subBuilder: $1.Timestamp.create)
    ..aOM<$1.Timestamp>(10, _omitFieldNames ? '' : 'finishedAt',
        subBuilder: $1.Timestamp.create)
    ..aOM<RunSummary>(11, _omitFieldNames ? '' : 'summary',
        subBuilder: RunSummary.create)
    ..aOM<TaskError>(12, _omitFieldNames ? '' : 'error',
        subBuilder: TaskError.create)
    ..pPM<NotificationDelivery>(13, _omitFieldNames ? '' : 'deliveries',
        subBuilder: NotificationDelivery.create)
    ..aOS(14, _omitFieldNames ? '' : 'reason')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Run clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Run copyWith(void Function(Run) updates) =>
      super.copyWith((message) => updates(message as Run)) as Run;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Run create() => Run._();
  @$core.override
  Run createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Run getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Run>(create);
  static Run? _defaultInstance;

  /// Run id.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Job id.
  @$pb.TagNumber(2)
  $core.String get jobId => $_getSZ(1);
  @$pb.TagNumber(2)
  set jobId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasJobId() => $_has(1);
  @$pb.TagNumber(2)
  void clearJobId() => $_clearField(2);

  /// Job name at fire time.
  @$pb.TagNumber(3)
  $core.String get jobName => $_getSZ(2);
  @$pb.TagNumber(3)
  set jobName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasJobName() => $_has(2);
  @$pb.TagNumber(3)
  void clearJobName() => $_clearField(3);

  /// Job kind at fire time.
  @$pb.TagNumber(4)
  JobKind get kind => $_getN(3);
  @$pb.TagNumber(4)
  set kind(JobKind value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasKind() => $_has(3);
  @$pb.TagNumber(4)
  void clearKind() => $_clearField(4);

  /// State.
  @$pb.TagNumber(5)
  RunStatus get status => $_getN(4);
  @$pb.TagNumber(5)
  set status(RunStatus value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasStatus() => $_has(4);
  @$pb.TagNumber(5)
  void clearStatus() => $_clearField(5);

  /// Attempt number, 1-based.
  @$pb.TagNumber(6)
  $core.int get attempt => $_getIZ(5);
  @$pb.TagNumber(6)
  set attempt($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasAttempt() => $_has(5);
  @$pb.TagNumber(6)
  void clearAttempt() => $_clearField(6);

  /// Why the run exists.
  @$pb.TagNumber(7)
  RunTriggerKind get triggerKind => $_getN(6);
  @$pb.TagNumber(7)
  set triggerKind(RunTriggerKind value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasTriggerKind() => $_has(6);
  @$pb.TagNumber(7)
  void clearTriggerKind() => $_clearField(7);

  /// Instant the fire was due.
  @$pb.TagNumber(8)
  $1.Timestamp get scheduledAt => $_getN(7);
  @$pb.TagNumber(8)
  set scheduledAt($1.Timestamp value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasScheduledAt() => $_has(7);
  @$pb.TagNumber(8)
  void clearScheduledAt() => $_clearField(8);
  @$pb.TagNumber(8)
  $1.Timestamp ensureScheduledAt() => $_ensure(7);

  /// Start of the current or last attempt.
  @$pb.TagNumber(9)
  $1.Timestamp get startedAt => $_getN(8);
  @$pb.TagNumber(9)
  set startedAt($1.Timestamp value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasStartedAt() => $_has(8);
  @$pb.TagNumber(9)
  void clearStartedAt() => $_clearField(9);
  @$pb.TagNumber(9)
  $1.Timestamp ensureStartedAt() => $_ensure(8);

  /// End of the run.
  @$pb.TagNumber(10)
  $1.Timestamp get finishedAt => $_getN(9);
  @$pb.TagNumber(10)
  set finishedAt($1.Timestamp value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasFinishedAt() => $_has(9);
  @$pb.TagNumber(10)
  void clearFinishedAt() => $_clearField(10);
  @$pb.TagNumber(10)
  $1.Timestamp ensureFinishedAt() => $_ensure(9);

  /// Counts.
  @$pb.TagNumber(11)
  RunSummary get summary => $_getN(10);
  @$pb.TagNumber(11)
  set summary(RunSummary value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasSummary() => $_has(10);
  @$pb.TagNumber(11)
  void clearSummary() => $_clearField(11);
  @$pb.TagNumber(11)
  RunSummary ensureSummary() => $_ensure(10);

  /// Failure, when the run did not succeed.
  @$pb.TagNumber(12)
  TaskError get error => $_getN(11);
  @$pb.TagNumber(12)
  set error(TaskError value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasError() => $_has(11);
  @$pb.TagNumber(12)
  void clearError() => $_clearField(12);
  @$pb.TagNumber(12)
  TaskError ensureError() => $_ensure(11);

  /// Notification deliveries.
  @$pb.TagNumber(13)
  $pb.PbList<NotificationDelivery> get deliveries => $_getList(12);

  /// Why a SKIPPED or MISSED run did not execute.
  @$pb.TagNumber(14)
  $core.String get reason => $_getSZ(13);
  @$pb.TagNumber(14)
  set reason($core.String value) => $_setString(13, value);
  @$pb.TagNumber(14)
  $core.bool hasReason() => $_has(13);
  @$pb.TagNumber(14)
  void clearReason() => $_clearField(14);
}

/// LogEntry is one run log line. Never row values, statement text or secrets.
class LogEntry extends $pb.GeneratedMessage {
  factory LogEntry({
    $fixnum.Int64? seq,
    $1.Timestamp? time,
    LogLevel? level,
    $core.String? message,
  }) {
    final result = create();
    if (seq != null) result.seq = seq;
    if (time != null) result.time = time;
    if (level != null) result.level = level;
    if (message != null) result.message = message;
    return result;
  }

  LogEntry._();

  factory LogEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory LogEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LogEntry',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<$1.Timestamp>(2, _omitFieldNames ? '' : 'time',
        subBuilder: $1.Timestamp.create)
    ..aE<LogLevel>(3, _omitFieldNames ? '' : 'level',
        enumValues: LogLevel.values)
    ..aOS(4, _omitFieldNames ? '' : 'message')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LogEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LogEntry copyWith(void Function(LogEntry) updates) =>
      super.copyWith((message) => updates(message as LogEntry)) as LogEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static LogEntry create() => LogEntry._();
  @$core.override
  LogEntry createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static LogEntry getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LogEntry>(create);
  static LogEntry? _defaultInstance;

  /// Position within the run, starting at 1.
  @$pb.TagNumber(1)
  $fixnum.Int64 get seq => $_getI64(0);
  @$pb.TagNumber(1)
  set seq($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSeq() => $_has(0);
  @$pb.TagNumber(1)
  void clearSeq() => $_clearField(1);

  /// Time of the line.
  @$pb.TagNumber(2)
  $1.Timestamp get time => $_getN(1);
  @$pb.TagNumber(2)
  set time($1.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTime() => $_has(1);
  @$pb.TagNumber(2)
  void clearTime() => $_clearField(2);
  @$pb.TagNumber(2)
  $1.Timestamp ensureTime() => $_ensure(1);

  /// Severity.
  @$pb.TagNumber(3)
  LogLevel get level => $_getN(2);
  @$pb.TagNumber(3)
  set level(LogLevel value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasLevel() => $_has(2);
  @$pb.TagNumber(3)
  void clearLevel() => $_clearField(3);

  /// Text, at most 2 KiB.
  @$pb.TagNumber(4)
  $core.String get message => $_getSZ(3);
  @$pb.TagNumber(4)
  set message($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMessage() => $_has(3);
  @$pb.TagNumber(4)
  void clearMessage() => $_clearField(4);
}

/// Channel is a notification destination. Secrets never come back.
class Channel extends $pb.GeneratedMessage {
  factory Channel({
    $core.String? id,
    $core.String? name,
    ChannelKind? kind,
    $core.bool? includeErrorMessage,
    $core.bool? hasUrl,
    $core.bool? hasHeaders,
    $core.bool? hasSigningSecret,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (kind != null) result.kind = kind;
    if (includeErrorMessage != null)
      result.includeErrorMessage = includeErrorMessage;
    if (hasUrl != null) result.hasUrl = hasUrl;
    if (hasHeaders != null) result.hasHeaders = hasHeaders;
    if (hasSigningSecret != null) result.hasSigningSecret = hasSigningSecret;
    return result;
  }

  Channel._();

  factory Channel.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Channel.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Channel',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aE<ChannelKind>(3, _omitFieldNames ? '' : 'kind',
        enumValues: ChannelKind.values)
    ..aOB(4, _omitFieldNames ? '' : 'includeErrorMessage')
    ..aOB(5, _omitFieldNames ? '' : 'hasUrl')
    ..aOB(6, _omitFieldNames ? '' : 'hasHeaders')
    ..aOB(7, _omitFieldNames ? '' : 'hasSigningSecret')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Channel clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Channel copyWith(void Function(Channel) updates) =>
      super.copyWith((message) => updates(message as Channel)) as Channel;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Channel create() => Channel._();
  @$core.override
  Channel createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Channel getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Channel>(create);
  static Channel? _defaultInstance;

  /// Channel id; assigned by core on create.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Display name.
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// Transport.
  @$pb.TagNumber(3)
  ChannelKind get kind => $_getN(2);
  @$pb.TagNumber(3)
  set kind(ChannelKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearKind() => $_clearField(3);

  /// WEBHOOK: add the redacted engine error message, cut at 300 characters.
  @$pb.TagNumber(4)
  $core.bool get includeErrorMessage => $_getBF(3);
  @$pb.TagNumber(4)
  set includeErrorMessage($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasIncludeErrorMessage() => $_has(3);
  @$pb.TagNumber(4)
  void clearIncludeErrorMessage() => $_clearField(4);

  /// A URL is stored in the keychain.
  @$pb.TagNumber(5)
  $core.bool get hasUrl => $_getBF(4);
  @$pb.TagNumber(5)
  set hasUrl($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasHasUrl() => $_has(4);
  @$pb.TagNumber(5)
  void clearHasUrl() => $_clearField(5);

  /// Headers are stored in the keychain.
  @$pb.TagNumber(6)
  $core.bool get hasHeaders => $_getBF(5);
  @$pb.TagNumber(6)
  set hasHeaders($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasHasHeaders() => $_has(5);
  @$pb.TagNumber(6)
  void clearHasHeaders() => $_clearField(6);

  /// A signing secret is stored in the keychain.
  @$pb.TagNumber(7)
  $core.bool get hasSigningSecret => $_getBF(6);
  @$pb.TagNumber(7)
  set hasSigningSecret($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasHasSigningSecret() => $_has(6);
  @$pb.TagNumber(7)
  void clearHasSigningSecret() => $_clearField(7);
}

/// ChannelSecrets is write-only input for SaveChannel.
class ChannelSecrets extends $pb.GeneratedMessage {
  factory ChannelSecrets({
    $core.String? url,
    $core.Iterable<$core.MapEntry<$core.String, $core.String>>? headers,
    $core.String? signingSecret,
    $core.bool? clear_4,
  }) {
    final result = create();
    if (url != null) result.url = url;
    if (headers != null) result.headers.addEntries(headers);
    if (signingSecret != null) result.signingSecret = signingSecret;
    if (clear_4 != null) result.clear_4 = clear_4;
    return result;
  }

  ChannelSecrets._();

  factory ChannelSecrets.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ChannelSecrets.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChannelSecrets',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'url')
    ..m<$core.String, $core.String>(2, _omitFieldNames ? '' : 'headers',
        entryClassName: 'ChannelSecrets.HeadersEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('queravue.v1'))
    ..aOS(3, _omitFieldNames ? '' : 'signingSecret')
    ..aOB(4, _omitFieldNames ? '' : 'clear')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChannelSecrets clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChannelSecrets copyWith(void Function(ChannelSecrets) updates) =>
      super.copyWith((message) => updates(message as ChannelSecrets))
          as ChannelSecrets;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ChannelSecrets create() => ChannelSecrets._();
  @$core.override
  ChannelSecrets createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ChannelSecrets getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ChannelSecrets>(create);
  static ChannelSecrets? _defaultInstance;

  /// Webhook or Slack URL. Empty keeps the stored value.
  @$pb.TagNumber(1)
  $core.String get url => $_getSZ(0);
  @$pb.TagNumber(1)
  set url($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearUrl() => $_clearField(1);

  /// Extra webhook headers. Empty keeps the stored value.
  @$pb.TagNumber(2)
  $pb.PbMap<$core.String, $core.String> get headers => $_getMap(1);

  /// HMAC signing secret. Empty keeps the stored value.
  @$pb.TagNumber(3)
  $core.String get signingSecret => $_getSZ(2);
  @$pb.TagNumber(3)
  set signingSecret($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSigningSecret() => $_has(2);
  @$pb.TagNumber(3)
  void clearSigningSecret() => $_clearField(3);

  /// Remove the stored URL, headers and secret.
  @$pb.TagNumber(4)
  $core.bool get clear_4 => $_getBF(3);
  @$pb.TagNumber(4)
  set clear_4($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasClear_4() => $_has(3);
  @$pb.TagNumber(4)
  void clearClear_4() => $_clearField(4);
}

/// OutputRoot is a directory jobs may read and write.
class OutputRoot extends $pb.GeneratedMessage {
  factory OutputRoot({
    $core.String? id,
    $core.String? name,
    $core.String? path,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (path != null) result.path = path;
    return result;
  }

  OutputRoot._();

  factory OutputRoot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory OutputRoot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OutputRoot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOS(3, _omitFieldNames ? '' : 'path')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OutputRoot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OutputRoot copyWith(void Function(OutputRoot) updates) =>
      super.copyWith((message) => updates(message as OutputRoot)) as OutputRoot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static OutputRoot create() => OutputRoot._();
  @$core.override
  OutputRoot createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static OutputRoot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<OutputRoot>(create);
  static OutputRoot? _defaultInstance;

  /// Root id.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Display name.
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// Absolute directory path.
  @$pb.TagNumber(3)
  $core.String get path => $_getSZ(2);
  @$pb.TagNumber(3)
  set path($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPath() => $_has(2);
  @$pb.TagNumber(3)
  void clearPath() => $_clearField(3);
}

/// TaskLimits are the limits of this core build.
class TaskLimits extends $pb.GeneratedMessage {
  factory TaskLimits({
    $core.int? maxTriggers,
    $core.int? minIntervalSeconds,
    $core.int? maxConcurrentRuns,
    $core.int? retainedRunsPerJob,
    $core.int? retainedDays,
    $core.int? maxLogBytes,
  }) {
    final result = create();
    if (maxTriggers != null) result.maxTriggers = maxTriggers;
    if (minIntervalSeconds != null)
      result.minIntervalSeconds = minIntervalSeconds;
    if (maxConcurrentRuns != null) result.maxConcurrentRuns = maxConcurrentRuns;
    if (retainedRunsPerJob != null)
      result.retainedRunsPerJob = retainedRunsPerJob;
    if (retainedDays != null) result.retainedDays = retainedDays;
    if (maxLogBytes != null) result.maxLogBytes = maxLogBytes;
    return result;
  }

  TaskLimits._();

  factory TaskLimits.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TaskLimits.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TaskLimits',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'maxTriggers',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'minIntervalSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(3, _omitFieldNames ? '' : 'maxConcurrentRuns',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(4, _omitFieldNames ? '' : 'retainedRunsPerJob',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(5, _omitFieldNames ? '' : 'retainedDays',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(6, _omitFieldNames ? '' : 'maxLogBytes',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TaskLimits clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TaskLimits copyWith(void Function(TaskLimits) updates) =>
      super.copyWith((message) => updates(message as TaskLimits)) as TaskLimits;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TaskLimits create() => TaskLimits._();
  @$core.override
  TaskLimits createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TaskLimits getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TaskLimits>(create);
  static TaskLimits? _defaultInstance;

  /// Triggers per job.
  @$pb.TagNumber(1)
  $core.int get maxTriggers => $_getIZ(0);
  @$pb.TagNumber(1)
  set maxTriggers($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMaxTriggers() => $_has(0);
  @$pb.TagNumber(1)
  void clearMaxTriggers() => $_clearField(1);

  /// Smallest interval in seconds.
  @$pb.TagNumber(2)
  $core.int get minIntervalSeconds => $_getIZ(1);
  @$pb.TagNumber(2)
  set minIntervalSeconds($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMinIntervalSeconds() => $_has(1);
  @$pb.TagNumber(2)
  void clearMinIntervalSeconds() => $_clearField(2);

  /// Concurrent runs.
  @$pb.TagNumber(3)
  $core.int get maxConcurrentRuns => $_getIZ(2);
  @$pb.TagNumber(3)
  set maxConcurrentRuns($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMaxConcurrentRuns() => $_has(2);
  @$pb.TagNumber(3)
  void clearMaxConcurrentRuns() => $_clearField(3);

  /// Stored runs per job.
  @$pb.TagNumber(4)
  $core.int get retainedRunsPerJob => $_getIZ(3);
  @$pb.TagNumber(4)
  set retainedRunsPerJob($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRetainedRunsPerJob() => $_has(3);
  @$pb.TagNumber(4)
  void clearRetainedRunsPerJob() => $_clearField(4);

  /// Days runs are kept.
  @$pb.TagNumber(5)
  $core.int get retainedDays => $_getIZ(4);
  @$pb.TagNumber(5)
  set retainedDays($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRetainedDays() => $_has(4);
  @$pb.TagNumber(5)
  void clearRetainedDays() => $_clearField(5);

  /// Largest log of a run in bytes.
  @$pb.TagNumber(6)
  $core.int get maxLogBytes => $_getIZ(5);
  @$pb.TagNumber(6)
  set maxLogBytes($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasMaxLogBytes() => $_has(5);
  @$pb.TagNumber(6)
  void clearMaxLogBytes() => $_clearField(6);
}

/// GetTaskCapabilitiesRequest has no fields.
class GetTaskCapabilitiesRequest extends $pb.GeneratedMessage {
  factory GetTaskCapabilitiesRequest() => create();

  GetTaskCapabilitiesRequest._();

  factory GetTaskCapabilitiesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetTaskCapabilitiesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetTaskCapabilitiesRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTaskCapabilitiesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTaskCapabilitiesRequest copyWith(
          void Function(GetTaskCapabilitiesRequest) updates) =>
      super.copyWith(
              (message) => updates(message as GetTaskCapabilitiesRequest))
          as GetTaskCapabilitiesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetTaskCapabilitiesRequest create() => GetTaskCapabilitiesRequest._();
  @$core.override
  GetTaskCapabilitiesRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetTaskCapabilitiesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetTaskCapabilitiesRequest>(create);
  static GetTaskCapabilitiesRequest? _defaultInstance;
}

/// GetTaskCapabilitiesResponse lists what the core can schedule.
class GetTaskCapabilitiesResponse extends $pb.GeneratedMessage {
  factory GetTaskCapabilitiesResponse({
    $core.Iterable<JobKind>? jobKinds,
    $core.Iterable<ChannelKind>? channelKinds,
    $core.String? suggestedTimeZone,
    TaskLimits? limits,
    $core.bool? agentMode,
  }) {
    final result = create();
    if (jobKinds != null) result.jobKinds.addAll(jobKinds);
    if (channelKinds != null) result.channelKinds.addAll(channelKinds);
    if (suggestedTimeZone != null) result.suggestedTimeZone = suggestedTimeZone;
    if (limits != null) result.limits = limits;
    if (agentMode != null) result.agentMode = agentMode;
    return result;
  }

  GetTaskCapabilitiesResponse._();

  factory GetTaskCapabilitiesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetTaskCapabilitiesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetTaskCapabilitiesResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pc<JobKind>(1, _omitFieldNames ? '' : 'jobKinds', $pb.PbFieldType.KE,
        valueOf: JobKind.valueOf,
        enumValues: JobKind.values,
        defaultEnumValue: JobKind.JOB_KIND_UNSPECIFIED)
    ..pc<ChannelKind>(
        2, _omitFieldNames ? '' : 'channelKinds', $pb.PbFieldType.KE,
        valueOf: ChannelKind.valueOf,
        enumValues: ChannelKind.values,
        defaultEnumValue: ChannelKind.CHANNEL_KIND_UNSPECIFIED)
    ..aOS(3, _omitFieldNames ? '' : 'suggestedTimeZone')
    ..aOM<TaskLimits>(4, _omitFieldNames ? '' : 'limits',
        subBuilder: TaskLimits.create)
    ..aOB(5, _omitFieldNames ? '' : 'agentMode')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTaskCapabilitiesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTaskCapabilitiesResponse copyWith(
          void Function(GetTaskCapabilitiesResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetTaskCapabilitiesResponse))
          as GetTaskCapabilitiesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetTaskCapabilitiesResponse create() =>
      GetTaskCapabilitiesResponse._();
  @$core.override
  GetTaskCapabilitiesResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetTaskCapabilitiesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetTaskCapabilitiesResponse>(create);
  static GetTaskCapabilitiesResponse? _defaultInstance;

  /// Registered job kinds.
  @$pb.TagNumber(1)
  $pb.PbList<JobKind> get jobKinds => $_getList(0);

  /// Supported channel kinds.
  @$pb.TagNumber(2)
  $pb.PbList<ChannelKind> get channelKinds => $_getList(1);

  /// Zone the core suggests for new cron triggers.
  @$pb.TagNumber(3)
  $core.String get suggestedTimeZone => $_getSZ(2);
  @$pb.TagNumber(3)
  set suggestedTimeZone($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSuggestedTimeZone() => $_has(2);
  @$pb.TagNumber(3)
  void clearSuggestedTimeZone() => $_clearField(3);

  /// Limits.
  @$pb.TagNumber(4)
  TaskLimits get limits => $_getN(3);
  @$pb.TagNumber(4)
  set limits(TaskLimits value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasLimits() => $_has(3);
  @$pb.TagNumber(4)
  void clearLimits() => $_clearField(4);
  @$pb.TagNumber(4)
  TaskLimits ensureLimits() => $_ensure(3);

  /// True when the scheduler runs in a background agent.
  @$pb.TagNumber(5)
  $core.bool get agentMode => $_getBF(4);
  @$pb.TagNumber(5)
  set agentMode($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAgentMode() => $_has(4);
  @$pb.TagNumber(5)
  void clearAgentMode() => $_clearField(5);
}

/// ListJobsRequest has no fields.
class ListJobsRequest extends $pb.GeneratedMessage {
  factory ListJobsRequest() => create();

  ListJobsRequest._();

  factory ListJobsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListJobsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListJobsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListJobsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListJobsRequest copyWith(void Function(ListJobsRequest) updates) =>
      super.copyWith((message) => updates(message as ListJobsRequest))
          as ListJobsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListJobsRequest create() => ListJobsRequest._();
  @$core.override
  ListJobsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListJobsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListJobsRequest>(create);
  static ListJobsRequest? _defaultInstance;
}

/// ListJobsResponse lists jobs.
class ListJobsResponse extends $pb.GeneratedMessage {
  factory ListJobsResponse({
    $core.Iterable<Job>? jobs,
  }) {
    final result = create();
    if (jobs != null) result.jobs.addAll(jobs);
    return result;
  }

  ListJobsResponse._();

  factory ListJobsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListJobsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListJobsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<Job>(1, _omitFieldNames ? '' : 'jobs', subBuilder: Job.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListJobsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListJobsResponse copyWith(void Function(ListJobsResponse) updates) =>
      super.copyWith((message) => updates(message as ListJobsResponse))
          as ListJobsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListJobsResponse create() => ListJobsResponse._();
  @$core.override
  ListJobsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListJobsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListJobsResponse>(create);
  static ListJobsResponse? _defaultInstance;

  /// Jobs.
  @$pb.TagNumber(1)
  $pb.PbList<Job> get jobs => $_getList(0);
}

/// GetJobRequest selects a job.
class GetJobRequest extends $pb.GeneratedMessage {
  factory GetJobRequest({
    $core.String? jobId,
  }) {
    final result = create();
    if (jobId != null) result.jobId = jobId;
    return result;
  }

  GetJobRequest._();

  factory GetJobRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetJobRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetJobRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'jobId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetJobRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetJobRequest copyWith(void Function(GetJobRequest) updates) =>
      super.copyWith((message) => updates(message as GetJobRequest))
          as GetJobRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetJobRequest create() => GetJobRequest._();
  @$core.override
  GetJobRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetJobRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetJobRequest>(create);
  static GetJobRequest? _defaultInstance;

  /// Job id.
  @$pb.TagNumber(1)
  $core.String get jobId => $_getSZ(0);
  @$pb.TagNumber(1)
  set jobId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasJobId() => $_has(0);
  @$pb.TagNumber(1)
  void clearJobId() => $_clearField(1);
}

/// GetJobResponse returns a job.
class GetJobResponse extends $pb.GeneratedMessage {
  factory GetJobResponse({
    Job? job,
  }) {
    final result = create();
    if (job != null) result.job = job;
    return result;
  }

  GetJobResponse._();

  factory GetJobResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetJobResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetJobResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Job>(1, _omitFieldNames ? '' : 'job', subBuilder: Job.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetJobResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetJobResponse copyWith(void Function(GetJobResponse) updates) =>
      super.copyWith((message) => updates(message as GetJobResponse))
          as GetJobResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetJobResponse create() => GetJobResponse._();
  @$core.override
  GetJobResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetJobResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetJobResponse>(create);
  static GetJobResponse? _defaultInstance;

  /// Job.
  @$pb.TagNumber(1)
  Job get job => $_getN(0);
  @$pb.TagNumber(1)
  set job(Job value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasJob() => $_has(0);
  @$pb.TagNumber(1)
  void clearJob() => $_clearField(1);
  @$pb.TagNumber(1)
  Job ensureJob() => $_ensure(0);
}

/// CreateJobRequest stores a new job.
class CreateJobRequest extends $pb.GeneratedMessage {
  factory CreateJobRequest({
    Job? job,
    $core.bool? confirmed,
  }) {
    final result = create();
    if (job != null) result.job = job;
    if (confirmed != null) result.confirmed = confirmed;
    return result;
  }

  CreateJobRequest._();

  factory CreateJobRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CreateJobRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateJobRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Job>(1, _omitFieldNames ? '' : 'job', subBuilder: Job.create)
    ..aOB(2, _omitFieldNames ? '' : 'confirmed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateJobRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateJobRequest copyWith(void Function(CreateJobRequest) updates) =>
      super.copyWith((message) => updates(message as CreateJobRequest))
          as CreateJobRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CreateJobRequest create() => CreateJobRequest._();
  @$core.override
  CreateJobRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CreateJobRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateJobRequest>(create);
  static CreateJobRequest? _defaultInstance;

  /// Job without id and version.
  @$pb.TagNumber(1)
  Job get job => $_getN(0);
  @$pb.TagNumber(1)
  set job(Job value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasJob() => $_has(0);
  @$pb.TagNumber(1)
  void clearJob() => $_clearField(1);
  @$pb.TagNumber(1)
  Job ensureJob() => $_ensure(0);

  /// Required for jobs that can write to a production connection.
  @$pb.TagNumber(2)
  $core.bool get confirmed => $_getBF(1);
  @$pb.TagNumber(2)
  set confirmed($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConfirmed() => $_has(1);
  @$pb.TagNumber(2)
  void clearConfirmed() => $_clearField(2);
}

/// CreateJobResponse returns the stored job or an in-band error.
class CreateJobResponse extends $pb.GeneratedMessage {
  factory CreateJobResponse({
    Job? job,
    TaskError? error,
  }) {
    final result = create();
    if (job != null) result.job = job;
    if (error != null) result.error = error;
    return result;
  }

  CreateJobResponse._();

  factory CreateJobResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CreateJobResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateJobResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Job>(1, _omitFieldNames ? '' : 'job', subBuilder: Job.create)
    ..aOM<TaskError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: TaskError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateJobResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateJobResponse copyWith(void Function(CreateJobResponse) updates) =>
      super.copyWith((message) => updates(message as CreateJobResponse))
          as CreateJobResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CreateJobResponse create() => CreateJobResponse._();
  @$core.override
  CreateJobResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CreateJobResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateJobResponse>(create);
  static CreateJobResponse? _defaultInstance;

  /// Stored job, unset on error.
  @$pb.TagNumber(1)
  Job get job => $_getN(0);
  @$pb.TagNumber(1)
  set job(Job value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasJob() => $_has(0);
  @$pb.TagNumber(1)
  void clearJob() => $_clearField(1);
  @$pb.TagNumber(1)
  Job ensureJob() => $_ensure(0);

  /// Failure.
  @$pb.TagNumber(2)
  TaskError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(TaskError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  TaskError ensureError() => $_ensure(1);
}

/// UpdateJobRequest replaces a job.
class UpdateJobRequest extends $pb.GeneratedMessage {
  factory UpdateJobRequest({
    Job? job,
    $fixnum.Int64? expectedVersion,
    $core.bool? confirmed,
  }) {
    final result = create();
    if (job != null) result.job = job;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    if (confirmed != null) result.confirmed = confirmed;
    return result;
  }

  UpdateJobRequest._();

  factory UpdateJobRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory UpdateJobRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateJobRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Job>(1, _omitFieldNames ? '' : 'job', subBuilder: Job.create)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'expectedVersion', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(3, _omitFieldNames ? '' : 'confirmed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateJobRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateJobRequest copyWith(void Function(UpdateJobRequest) updates) =>
      super.copyWith((message) => updates(message as UpdateJobRequest))
          as UpdateJobRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static UpdateJobRequest create() => UpdateJobRequest._();
  @$core.override
  UpdateJobRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static UpdateJobRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateJobRequest>(create);
  static UpdateJobRequest? _defaultInstance;

  /// New definition with the id of the job to replace.
  @$pb.TagNumber(1)
  Job get job => $_getN(0);
  @$pb.TagNumber(1)
  set job(Job value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasJob() => $_has(0);
  @$pb.TagNumber(1)
  void clearJob() => $_clearField(1);
  @$pb.TagNumber(1)
  Job ensureJob() => $_ensure(0);

  /// Version the caller read.
  @$pb.TagNumber(2)
  $fixnum.Int64 get expectedVersion => $_getI64(1);
  @$pb.TagNumber(2)
  set expectedVersion($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasExpectedVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearExpectedVersion() => $_clearField(2);

  /// Required for jobs that can write to a production connection.
  @$pb.TagNumber(3)
  $core.bool get confirmed => $_getBF(2);
  @$pb.TagNumber(3)
  set confirmed($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasConfirmed() => $_has(2);
  @$pb.TagNumber(3)
  void clearConfirmed() => $_clearField(3);
}

/// UpdateJobResponse returns the stored job or an in-band error.
class UpdateJobResponse extends $pb.GeneratedMessage {
  factory UpdateJobResponse({
    Job? job,
    TaskError? error,
  }) {
    final result = create();
    if (job != null) result.job = job;
    if (error != null) result.error = error;
    return result;
  }

  UpdateJobResponse._();

  factory UpdateJobResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory UpdateJobResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateJobResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Job>(1, _omitFieldNames ? '' : 'job', subBuilder: Job.create)
    ..aOM<TaskError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: TaskError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateJobResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateJobResponse copyWith(void Function(UpdateJobResponse) updates) =>
      super.copyWith((message) => updates(message as UpdateJobResponse))
          as UpdateJobResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static UpdateJobResponse create() => UpdateJobResponse._();
  @$core.override
  UpdateJobResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static UpdateJobResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateJobResponse>(create);
  static UpdateJobResponse? _defaultInstance;

  /// Stored job, unset on error.
  @$pb.TagNumber(1)
  Job get job => $_getN(0);
  @$pb.TagNumber(1)
  set job(Job value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasJob() => $_has(0);
  @$pb.TagNumber(1)
  void clearJob() => $_clearField(1);
  @$pb.TagNumber(1)
  Job ensureJob() => $_ensure(0);

  /// Failure.
  @$pb.TagNumber(2)
  TaskError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(TaskError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  TaskError ensureError() => $_ensure(1);
}

/// DeleteJobRequest selects a job.
class DeleteJobRequest extends $pb.GeneratedMessage {
  factory DeleteJobRequest({
    $core.String? jobId,
  }) {
    final result = create();
    if (jobId != null) result.jobId = jobId;
    return result;
  }

  DeleteJobRequest._();

  factory DeleteJobRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DeleteJobRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteJobRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'jobId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteJobRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteJobRequest copyWith(void Function(DeleteJobRequest) updates) =>
      super.copyWith((message) => updates(message as DeleteJobRequest))
          as DeleteJobRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DeleteJobRequest create() => DeleteJobRequest._();
  @$core.override
  DeleteJobRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DeleteJobRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteJobRequest>(create);
  static DeleteJobRequest? _defaultInstance;

  /// Job id.
  @$pb.TagNumber(1)
  $core.String get jobId => $_getSZ(0);
  @$pb.TagNumber(1)
  set jobId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasJobId() => $_has(0);
  @$pb.TagNumber(1)
  void clearJobId() => $_clearField(1);
}

/// DeleteJobResponse has no fields.
class DeleteJobResponse extends $pb.GeneratedMessage {
  factory DeleteJobResponse() => create();

  DeleteJobResponse._();

  factory DeleteJobResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DeleteJobResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteJobResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteJobResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteJobResponse copyWith(void Function(DeleteJobResponse) updates) =>
      super.copyWith((message) => updates(message as DeleteJobResponse))
          as DeleteJobResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DeleteJobResponse create() => DeleteJobResponse._();
  @$core.override
  DeleteJobResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DeleteJobResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteJobResponse>(create);
  static DeleteJobResponse? _defaultInstance;
}

/// SetJobEnabledRequest turns a job on or off.
class SetJobEnabledRequest extends $pb.GeneratedMessage {
  factory SetJobEnabledRequest({
    $core.String? jobId,
    $core.bool? enabled,
    $core.bool? confirmed,
  }) {
    final result = create();
    if (jobId != null) result.jobId = jobId;
    if (enabled != null) result.enabled = enabled;
    if (confirmed != null) result.confirmed = confirmed;
    return result;
  }

  SetJobEnabledRequest._();

  factory SetJobEnabledRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SetJobEnabledRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetJobEnabledRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'jobId')
    ..aOB(2, _omitFieldNames ? '' : 'enabled')
    ..aOB(3, _omitFieldNames ? '' : 'confirmed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetJobEnabledRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetJobEnabledRequest copyWith(void Function(SetJobEnabledRequest) updates) =>
      super.copyWith((message) => updates(message as SetJobEnabledRequest))
          as SetJobEnabledRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SetJobEnabledRequest create() => SetJobEnabledRequest._();
  @$core.override
  SetJobEnabledRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SetJobEnabledRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetJobEnabledRequest>(create);
  static SetJobEnabledRequest? _defaultInstance;

  /// Job id.
  @$pb.TagNumber(1)
  $core.String get jobId => $_getSZ(0);
  @$pb.TagNumber(1)
  set jobId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasJobId() => $_has(0);
  @$pb.TagNumber(1)
  void clearJobId() => $_clearField(1);

  /// New state.
  @$pb.TagNumber(2)
  $core.bool get enabled => $_getBF(1);
  @$pb.TagNumber(2)
  set enabled($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEnabled() => $_has(1);
  @$pb.TagNumber(2)
  void clearEnabled() => $_clearField(2);

  /// Required when enabling a job that can write to production.
  @$pb.TagNumber(3)
  $core.bool get confirmed => $_getBF(2);
  @$pb.TagNumber(3)
  set confirmed($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasConfirmed() => $_has(2);
  @$pb.TagNumber(3)
  void clearConfirmed() => $_clearField(3);
}

/// SetJobEnabledResponse returns the job or an in-band error.
class SetJobEnabledResponse extends $pb.GeneratedMessage {
  factory SetJobEnabledResponse({
    Job? job,
    TaskError? error,
  }) {
    final result = create();
    if (job != null) result.job = job;
    if (error != null) result.error = error;
    return result;
  }

  SetJobEnabledResponse._();

  factory SetJobEnabledResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SetJobEnabledResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetJobEnabledResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Job>(1, _omitFieldNames ? '' : 'job', subBuilder: Job.create)
    ..aOM<TaskError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: TaskError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetJobEnabledResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetJobEnabledResponse copyWith(
          void Function(SetJobEnabledResponse) updates) =>
      super.copyWith((message) => updates(message as SetJobEnabledResponse))
          as SetJobEnabledResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SetJobEnabledResponse create() => SetJobEnabledResponse._();
  @$core.override
  SetJobEnabledResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SetJobEnabledResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetJobEnabledResponse>(create);
  static SetJobEnabledResponse? _defaultInstance;

  /// Updated job, unset on error.
  @$pb.TagNumber(1)
  Job get job => $_getN(0);
  @$pb.TagNumber(1)
  set job(Job value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasJob() => $_has(0);
  @$pb.TagNumber(1)
  void clearJob() => $_clearField(1);
  @$pb.TagNumber(1)
  Job ensureJob() => $_ensure(0);

  /// Failure.
  @$pb.TagNumber(2)
  TaskError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(TaskError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  TaskError ensureError() => $_ensure(1);
}

/// ValidateJobRequest checks a job.
class ValidateJobRequest extends $pb.GeneratedMessage {
  factory ValidateJobRequest({
    Job? job,
  }) {
    final result = create();
    if (job != null) result.job = job;
    return result;
  }

  ValidateJobRequest._();

  factory ValidateJobRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ValidateJobRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ValidateJobRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Job>(1, _omitFieldNames ? '' : 'job', subBuilder: Job.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ValidateJobRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ValidateJobRequest copyWith(void Function(ValidateJobRequest) updates) =>
      super.copyWith((message) => updates(message as ValidateJobRequest))
          as ValidateJobRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ValidateJobRequest create() => ValidateJobRequest._();
  @$core.override
  ValidateJobRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ValidateJobRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ValidateJobRequest>(create);
  static ValidateJobRequest? _defaultInstance;

  /// Job to check.
  @$pb.TagNumber(1)
  Job get job => $_getN(0);
  @$pb.TagNumber(1)
  set job(Job value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasJob() => $_has(0);
  @$pb.TagNumber(1)
  void clearJob() => $_clearField(1);
  @$pb.TagNumber(1)
  Job ensureJob() => $_ensure(0);
}

/// ValidateJobResponse lists problems and what the job would do.
class ValidateJobResponse extends $pb.GeneratedMessage {
  factory ValidateJobResponse({
    $core.Iterable<TaskError>? errors,
    $core.Iterable<$core.String>? effects,
    $core.bool? needsConfirmation,
    $core.String? newTableDdl,
  }) {
    final result = create();
    if (errors != null) result.errors.addAll(errors);
    if (effects != null) result.effects.addAll(effects);
    if (needsConfirmation != null) result.needsConfirmation = needsConfirmation;
    if (newTableDdl != null) result.newTableDdl = newTableDdl;
    return result;
  }

  ValidateJobResponse._();

  factory ValidateJobResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ValidateJobResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ValidateJobResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<TaskError>(1, _omitFieldNames ? '' : 'errors',
        subBuilder: TaskError.create)
    ..pPS(2, _omitFieldNames ? '' : 'effects')
    ..aOB(3, _omitFieldNames ? '' : 'needsConfirmation')
    ..aOS(4, _omitFieldNames ? '' : 'newTableDdl')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ValidateJobResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ValidateJobResponse copyWith(void Function(ValidateJobResponse) updates) =>
      super.copyWith((message) => updates(message as ValidateJobResponse))
          as ValidateJobResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ValidateJobResponse create() => ValidateJobResponse._();
  @$core.override
  ValidateJobResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ValidateJobResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ValidateJobResponse>(create);
  static ValidateJobResponse? _defaultInstance;

  /// Blocking problems; empty means valid.
  @$pb.TagNumber(1)
  $pb.PbList<TaskError> get errors => $_getList(0);

  /// Statement classes and counts, or the import target, for confirmation
  /// dialogs.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get effects => $_getList(1);

  /// True when saving needs confirmed=true.
  @$pb.TagNumber(3)
  $core.bool get needsConfirmation => $_getBF(2);
  @$pb.TagNumber(3)
  set needsConfirmation($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNeedsConfirmation() => $_has(2);
  @$pb.TagNumber(3)
  void clearNeedsConfirmation() => $_clearField(3);

  /// DDL of a new table, for the editor.
  @$pb.TagNumber(4)
  $core.String get newTableDdl => $_getSZ(3);
  @$pb.TagNumber(4)
  set newTableDdl($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNewTableDdl() => $_has(3);
  @$pb.TagNumber(4)
  void clearNewTableDdl() => $_clearField(4);
}

/// PreviewScheduleRequest asks for upcoming fires.
class PreviewScheduleRequest extends $pb.GeneratedMessage {
  factory PreviewScheduleRequest({
    $core.Iterable<Trigger>? triggers,
    $core.int? count,
    $1.Timestamp? from,
  }) {
    final result = create();
    if (triggers != null) result.triggers.addAll(triggers);
    if (count != null) result.count = count;
    if (from != null) result.from = from;
    return result;
  }

  PreviewScheduleRequest._();

  factory PreviewScheduleRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PreviewScheduleRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PreviewScheduleRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<Trigger>(1, _omitFieldNames ? '' : 'triggers',
        subBuilder: Trigger.create)
    ..aI(2, _omitFieldNames ? '' : 'count', fieldType: $pb.PbFieldType.OU3)
    ..aOM<$1.Timestamp>(3, _omitFieldNames ? '' : 'from',
        subBuilder: $1.Timestamp.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewScheduleRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewScheduleRequest copyWith(
          void Function(PreviewScheduleRequest) updates) =>
      super.copyWith((message) => updates(message as PreviewScheduleRequest))
          as PreviewScheduleRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreviewScheduleRequest create() => PreviewScheduleRequest._();
  @$core.override
  PreviewScheduleRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PreviewScheduleRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PreviewScheduleRequest>(create);
  static PreviewScheduleRequest? _defaultInstance;

  /// Triggers to evaluate.
  @$pb.TagNumber(1)
  $pb.PbList<Trigger> get triggers => $_getList(0);

  /// Instants per trigger; 0 means 5, at most 20.
  @$pb.TagNumber(2)
  $core.int get count => $_getIZ(1);
  @$pb.TagNumber(2)
  set count($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCount() => $_has(1);
  @$pb.TagNumber(2)
  void clearCount() => $_clearField(2);

  /// Evaluate from here; unset means now.
  @$pb.TagNumber(3)
  $1.Timestamp get from => $_getN(2);
  @$pb.TagNumber(3)
  set from($1.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasFrom() => $_has(2);
  @$pb.TagNumber(3)
  void clearFrom() => $_clearField(3);
  @$pb.TagNumber(3)
  $1.Timestamp ensureFrom() => $_ensure(2);
}

/// ScheduleFire is one upcoming fire.
class ScheduleFire extends $pb.GeneratedMessage {
  factory ScheduleFire({
    $core.String? triggerId,
    $1.Timestamp? at,
    $core.int? utcOffsetSeconds,
    $core.String? localText,
  }) {
    final result = create();
    if (triggerId != null) result.triggerId = triggerId;
    if (at != null) result.at = at;
    if (utcOffsetSeconds != null) result.utcOffsetSeconds = utcOffsetSeconds;
    if (localText != null) result.localText = localText;
    return result;
  }

  ScheduleFire._();

  factory ScheduleFire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ScheduleFire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ScheduleFire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'triggerId')
    ..aOM<$1.Timestamp>(2, _omitFieldNames ? '' : 'at',
        subBuilder: $1.Timestamp.create)
    ..aI(3, _omitFieldNames ? '' : 'utcOffsetSeconds')
    ..aOS(4, _omitFieldNames ? '' : 'localText')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ScheduleFire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ScheduleFire copyWith(void Function(ScheduleFire) updates) =>
      super.copyWith((message) => updates(message as ScheduleFire))
          as ScheduleFire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ScheduleFire create() => ScheduleFire._();
  @$core.override
  ScheduleFire createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ScheduleFire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ScheduleFire>(create);
  static ScheduleFire? _defaultInstance;

  /// Trigger id.
  @$pb.TagNumber(1)
  $core.String get triggerId => $_getSZ(0);
  @$pb.TagNumber(1)
  set triggerId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTriggerId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTriggerId() => $_clearField(1);

  /// The instant.
  @$pb.TagNumber(2)
  $1.Timestamp get at => $_getN(1);
  @$pb.TagNumber(2)
  set at($1.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasAt() => $_has(1);
  @$pb.TagNumber(2)
  void clearAt() => $_clearField(2);
  @$pb.TagNumber(2)
  $1.Timestamp ensureAt() => $_ensure(1);

  /// Offset from UTC at that instant, in seconds.
  @$pb.TagNumber(3)
  $core.int get utcOffsetSeconds => $_getIZ(2);
  @$pb.TagNumber(3)
  set utcOffsetSeconds($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUtcOffsetSeconds() => $_has(2);
  @$pb.TagNumber(3)
  void clearUtcOffsetSeconds() => $_clearField(3);

  /// Wall-clock text in the trigger's zone, e.g. "2027-03-28 03:00 EEST".
  @$pb.TagNumber(4)
  $core.String get localText => $_getSZ(3);
  @$pb.TagNumber(4)
  set localText($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLocalText() => $_has(3);
  @$pb.TagNumber(4)
  void clearLocalText() => $_clearField(4);
}

/// PreviewScheduleResponse lists upcoming fires or the first error.
class PreviewScheduleResponse extends $pb.GeneratedMessage {
  factory PreviewScheduleResponse({
    $core.Iterable<ScheduleFire>? fires,
    TaskError? error,
    $core.int? errorPosition,
  }) {
    final result = create();
    if (fires != null) result.fires.addAll(fires);
    if (error != null) result.error = error;
    if (errorPosition != null) result.errorPosition = errorPosition;
    return result;
  }

  PreviewScheduleResponse._();

  factory PreviewScheduleResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PreviewScheduleResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PreviewScheduleResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<ScheduleFire>(1, _omitFieldNames ? '' : 'fires',
        subBuilder: ScheduleFire.create)
    ..aOM<TaskError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: TaskError.create)
    ..aI(3, _omitFieldNames ? '' : 'errorPosition',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewScheduleResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewScheduleResponse copyWith(
          void Function(PreviewScheduleResponse) updates) =>
      super.copyWith((message) => updates(message as PreviewScheduleResponse))
          as PreviewScheduleResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreviewScheduleResponse create() => PreviewScheduleResponse._();
  @$core.override
  PreviewScheduleResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PreviewScheduleResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PreviewScheduleResponse>(create);
  static PreviewScheduleResponse? _defaultInstance;

  /// Fires, sorted by time.
  @$pb.TagNumber(1)
  $pb.PbList<ScheduleFire> get fires => $_getList(0);

  /// An invalid trigger, e.g. an unknown field or zone.
  @$pb.TagNumber(2)
  TaskError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(TaskError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  TaskError ensureError() => $_ensure(1);

  /// Position of the error in the expression, when known.
  @$pb.TagNumber(3)
  $core.int get errorPosition => $_getIZ(2);
  @$pb.TagNumber(3)
  set errorPosition($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasErrorPosition() => $_has(2);
  @$pb.TagNumber(3)
  void clearErrorPosition() => $_clearField(3);
}

/// RunJobNowRequest queues a manual run.
class RunJobNowRequest extends $pb.GeneratedMessage {
  factory RunJobNowRequest({
    $core.String? jobId,
    $core.bool? confirmed,
  }) {
    final result = create();
    if (jobId != null) result.jobId = jobId;
    if (confirmed != null) result.confirmed = confirmed;
    return result;
  }

  RunJobNowRequest._();

  factory RunJobNowRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RunJobNowRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RunJobNowRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'jobId')
    ..aOB(2, _omitFieldNames ? '' : 'confirmed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunJobNowRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunJobNowRequest copyWith(void Function(RunJobNowRequest) updates) =>
      super.copyWith((message) => updates(message as RunJobNowRequest))
          as RunJobNowRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RunJobNowRequest create() => RunJobNowRequest._();
  @$core.override
  RunJobNowRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RunJobNowRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RunJobNowRequest>(create);
  static RunJobNowRequest? _defaultInstance;

  /// Job id.
  @$pb.TagNumber(1)
  $core.String get jobId => $_getSZ(0);
  @$pb.TagNumber(1)
  set jobId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasJobId() => $_has(0);
  @$pb.TagNumber(1)
  void clearJobId() => $_clearField(1);

  /// Required when the job can write to a production connection.
  @$pb.TagNumber(2)
  $core.bool get confirmed => $_getBF(1);
  @$pb.TagNumber(2)
  set confirmed($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConfirmed() => $_has(1);
  @$pb.TagNumber(2)
  void clearConfirmed() => $_clearField(2);
}

/// RunJobNowResponse returns the run id or an in-band error.
class RunJobNowResponse extends $pb.GeneratedMessage {
  factory RunJobNowResponse({
    $core.String? runId,
    TaskError? error,
  }) {
    final result = create();
    if (runId != null) result.runId = runId;
    if (error != null) result.error = error;
    return result;
  }

  RunJobNowResponse._();

  factory RunJobNowResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RunJobNowResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RunJobNowResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'runId')
    ..aOM<TaskError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: TaskError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunJobNowResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunJobNowResponse copyWith(void Function(RunJobNowResponse) updates) =>
      super.copyWith((message) => updates(message as RunJobNowResponse))
          as RunJobNowResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RunJobNowResponse create() => RunJobNowResponse._();
  @$core.override
  RunJobNowResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RunJobNowResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RunJobNowResponse>(create);
  static RunJobNowResponse? _defaultInstance;

  /// New run id.
  @$pb.TagNumber(1)
  $core.String get runId => $_getSZ(0);
  @$pb.TagNumber(1)
  set runId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRunId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRunId() => $_clearField(1);

  /// Failure.
  @$pb.TagNumber(2)
  TaskError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(TaskError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  TaskError ensureError() => $_ensure(1);
}

/// CancelRunRequest selects a run.
class CancelRunRequest extends $pb.GeneratedMessage {
  factory CancelRunRequest({
    $core.String? runId,
  }) {
    final result = create();
    if (runId != null) result.runId = runId;
    return result;
  }

  CancelRunRequest._();

  factory CancelRunRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CancelRunRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CancelRunRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'runId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CancelRunRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CancelRunRequest copyWith(void Function(CancelRunRequest) updates) =>
      super.copyWith((message) => updates(message as CancelRunRequest))
          as CancelRunRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CancelRunRequest create() => CancelRunRequest._();
  @$core.override
  CancelRunRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CancelRunRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CancelRunRequest>(create);
  static CancelRunRequest? _defaultInstance;

  /// Run id.
  @$pb.TagNumber(1)
  $core.String get runId => $_getSZ(0);
  @$pb.TagNumber(1)
  set runId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRunId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRunId() => $_clearField(1);
}

/// CancelRunResponse has no fields.
class CancelRunResponse extends $pb.GeneratedMessage {
  factory CancelRunResponse() => create();

  CancelRunResponse._();

  factory CancelRunResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CancelRunResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CancelRunResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CancelRunResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CancelRunResponse copyWith(void Function(CancelRunResponse) updates) =>
      super.copyWith((message) => updates(message as CancelRunResponse))
          as CancelRunResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CancelRunResponse create() => CancelRunResponse._();
  @$core.override
  CancelRunResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CancelRunResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CancelRunResponse>(create);
  static CancelRunResponse? _defaultInstance;
}

/// ListRunsRequest filters and pages runs.
class ListRunsRequest extends $pb.GeneratedMessage {
  factory ListRunsRequest({
    $core.String? jobId,
    $core.Iterable<RunStatus>? statuses,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = create();
    if (jobId != null) result.jobId = jobId;
    if (statuses != null) result.statuses.addAll(statuses);
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListRunsRequest._();

  factory ListRunsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListRunsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListRunsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'jobId')
    ..pc<RunStatus>(2, _omitFieldNames ? '' : 'statuses', $pb.PbFieldType.KE,
        valueOf: RunStatus.valueOf,
        enumValues: RunStatus.values,
        defaultEnumValue: RunStatus.RUN_STATUS_UNSPECIFIED)
    ..aI(3, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..aOS(4, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRunsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRunsRequest copyWith(void Function(ListRunsRequest) updates) =>
      super.copyWith((message) => updates(message as ListRunsRequest))
          as ListRunsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListRunsRequest create() => ListRunsRequest._();
  @$core.override
  ListRunsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListRunsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListRunsRequest>(create);
  static ListRunsRequest? _defaultInstance;

  /// Only this job; empty means all jobs.
  @$pb.TagNumber(1)
  $core.String get jobId => $_getSZ(0);
  @$pb.TagNumber(1)
  set jobId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasJobId() => $_has(0);
  @$pb.TagNumber(1)
  void clearJobId() => $_clearField(1);

  /// Only these states; empty means all.
  @$pb.TagNumber(2)
  $pb.PbList<RunStatus> get statuses => $_getList(1);

  /// Page size; 0 means 100, at most 500.
  @$pb.TagNumber(3)
  $core.int get pageSize => $_getIZ(2);
  @$pb.TagNumber(3)
  set pageSize($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageSize() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageSize() => $_clearField(3);

  /// Token from the previous response.
  @$pb.TagNumber(4)
  $core.String get pageToken => $_getSZ(3);
  @$pb.TagNumber(4)
  set pageToken($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageToken() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageToken() => $_clearField(4);
}

/// ListRunsResponse is one page of runs.
class ListRunsResponse extends $pb.GeneratedMessage {
  factory ListRunsResponse({
    $core.Iterable<Run>? runs,
    $core.String? nextPageToken,
  }) {
    final result = create();
    if (runs != null) result.runs.addAll(runs);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListRunsResponse._();

  factory ListRunsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListRunsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListRunsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<Run>(1, _omitFieldNames ? '' : 'runs', subBuilder: Run.create)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRunsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRunsResponse copyWith(void Function(ListRunsResponse) updates) =>
      super.copyWith((message) => updates(message as ListRunsResponse))
          as ListRunsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListRunsResponse create() => ListRunsResponse._();
  @$core.override
  ListRunsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListRunsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListRunsResponse>(create);
  static ListRunsResponse? _defaultInstance;

  /// Runs, newest first.
  @$pb.TagNumber(1)
  $pb.PbList<Run> get runs => $_getList(0);

  /// Token for the next page; empty at the end.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

/// GetRunRequest selects a run.
class GetRunRequest extends $pb.GeneratedMessage {
  factory GetRunRequest({
    $core.String? runId,
  }) {
    final result = create();
    if (runId != null) result.runId = runId;
    return result;
  }

  GetRunRequest._();

  factory GetRunRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetRunRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetRunRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'runId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRunRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRunRequest copyWith(void Function(GetRunRequest) updates) =>
      super.copyWith((message) => updates(message as GetRunRequest))
          as GetRunRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetRunRequest create() => GetRunRequest._();
  @$core.override
  GetRunRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetRunRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetRunRequest>(create);
  static GetRunRequest? _defaultInstance;

  /// Run id.
  @$pb.TagNumber(1)
  $core.String get runId => $_getSZ(0);
  @$pb.TagNumber(1)
  set runId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRunId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRunId() => $_clearField(1);
}

/// GetRunResponse returns a run.
class GetRunResponse extends $pb.GeneratedMessage {
  factory GetRunResponse({
    Run? run,
  }) {
    final result = create();
    if (run != null) result.run = run;
    return result;
  }

  GetRunResponse._();

  factory GetRunResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetRunResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetRunResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Run>(1, _omitFieldNames ? '' : 'run', subBuilder: Run.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRunResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRunResponse copyWith(void Function(GetRunResponse) updates) =>
      super.copyWith((message) => updates(message as GetRunResponse))
          as GetRunResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetRunResponse create() => GetRunResponse._();
  @$core.override
  GetRunResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetRunResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetRunResponse>(create);
  static GetRunResponse? _defaultInstance;

  /// Run.
  @$pb.TagNumber(1)
  Run get run => $_getN(0);
  @$pb.TagNumber(1)
  set run(Run value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRun() => $_has(0);
  @$pb.TagNumber(1)
  void clearRun() => $_clearField(1);
  @$pb.TagNumber(1)
  Run ensureRun() => $_ensure(0);
}

/// StreamRunLogsRequest selects a run's log.
class StreamRunLogsRequest extends $pb.GeneratedMessage {
  factory StreamRunLogsRequest({
    $core.String? runId,
    $fixnum.Int64? fromSeq,
  }) {
    final result = create();
    if (runId != null) result.runId = runId;
    if (fromSeq != null) result.fromSeq = fromSeq;
    return result;
  }

  StreamRunLogsRequest._();

  factory StreamRunLogsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StreamRunLogsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StreamRunLogsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'runId')
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'fromSeq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamRunLogsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamRunLogsRequest copyWith(void Function(StreamRunLogsRequest) updates) =>
      super.copyWith((message) => updates(message as StreamRunLogsRequest))
          as StreamRunLogsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StreamRunLogsRequest create() => StreamRunLogsRequest._();
  @$core.override
  StreamRunLogsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StreamRunLogsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StreamRunLogsRequest>(create);
  static StreamRunLogsRequest? _defaultInstance;

  /// Run id.
  @$pb.TagNumber(1)
  $core.String get runId => $_getSZ(0);
  @$pb.TagNumber(1)
  set runId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRunId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRunId() => $_clearField(1);

  /// First line to send; 0 means from the start.
  @$pb.TagNumber(2)
  $fixnum.Int64 get fromSeq => $_getI64(1);
  @$pb.TagNumber(2)
  set fromSeq($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasFromSeq() => $_has(1);
  @$pb.TagNumber(2)
  void clearFromSeq() => $_clearField(2);
}

/// LogGap marks lines that were dropped.
class LogGap extends $pb.GeneratedMessage {
  factory LogGap({
    $fixnum.Int64? omitted,
  }) {
    final result = create();
    if (omitted != null) result.omitted = omitted;
    return result;
  }

  LogGap._();

  factory LogGap.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory LogGap.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LogGap',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'omitted', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LogGap clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LogGap copyWith(void Function(LogGap) updates) =>
      super.copyWith((message) => updates(message as LogGap)) as LogGap;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static LogGap create() => LogGap._();
  @$core.override
  LogGap createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static LogGap getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LogGap>(create);
  static LogGap? _defaultInstance;

  /// Lines omitted at this position.
  @$pb.TagNumber(1)
  $fixnum.Int64 get omitted => $_getI64(0);
  @$pb.TagNumber(1)
  set omitted($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasOmitted() => $_has(0);
  @$pb.TagNumber(1)
  void clearOmitted() => $_clearField(1);
}

enum StreamRunLogsResponse_Event { entry, gap, notSet }

/// StreamRunLogsResponse is one event of a log stream.
class StreamRunLogsResponse extends $pb.GeneratedMessage {
  factory StreamRunLogsResponse({
    LogEntry? entry,
    LogGap? gap,
  }) {
    final result = create();
    if (entry != null) result.entry = entry;
    if (gap != null) result.gap = gap;
    return result;
  }

  StreamRunLogsResponse._();

  factory StreamRunLogsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StreamRunLogsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, StreamRunLogsResponse_Event>
      _StreamRunLogsResponse_EventByTag = {
    1: StreamRunLogsResponse_Event.entry,
    2: StreamRunLogsResponse_Event.gap,
    0: StreamRunLogsResponse_Event.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StreamRunLogsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2])
    ..aOM<LogEntry>(1, _omitFieldNames ? '' : 'entry',
        subBuilder: LogEntry.create)
    ..aOM<LogGap>(2, _omitFieldNames ? '' : 'gap', subBuilder: LogGap.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamRunLogsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamRunLogsResponse copyWith(
          void Function(StreamRunLogsResponse) updates) =>
      super.copyWith((message) => updates(message as StreamRunLogsResponse))
          as StreamRunLogsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StreamRunLogsResponse create() => StreamRunLogsResponse._();
  @$core.override
  StreamRunLogsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StreamRunLogsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StreamRunLogsResponse>(create);
  static StreamRunLogsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  StreamRunLogsResponse_Event whichEvent() =>
      _StreamRunLogsResponse_EventByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearEvent() => $_clearField($_whichOneof(0));

  /// A log line.
  @$pb.TagNumber(1)
  LogEntry get entry => $_getN(0);
  @$pb.TagNumber(1)
  set entry(LogEntry value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEntry() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntry() => $_clearField(1);
  @$pb.TagNumber(1)
  LogEntry ensureEntry() => $_ensure(0);

  /// Lines dropped by the run cap or a slow subscriber.
  @$pb.TagNumber(2)
  LogGap get gap => $_getN(1);
  @$pb.TagNumber(2)
  set gap(LogGap value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasGap() => $_has(1);
  @$pb.TagNumber(2)
  void clearGap() => $_clearField(2);
  @$pb.TagNumber(2)
  LogGap ensureGap() => $_ensure(1);
}

/// WatchTasksRequest has no fields.
class WatchTasksRequest extends $pb.GeneratedMessage {
  factory WatchTasksRequest() => create();

  WatchTasksRequest._();

  factory WatchTasksRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory WatchTasksRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'WatchTasksRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchTasksRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchTasksRequest copyWith(void Function(WatchTasksRequest) updates) =>
      super.copyWith((message) => updates(message as WatchTasksRequest))
          as WatchTasksRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static WatchTasksRequest create() => WatchTasksRequest._();
  @$core.override
  WatchTasksRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static WatchTasksRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<WatchTasksRequest>(create);
  static WatchTasksRequest? _defaultInstance;
}

/// TaskSnapshot is the first event of WatchTasks.
class TaskSnapshot extends $pb.GeneratedMessage {
  factory TaskSnapshot({
    $core.Iterable<Job>? jobs,
    $core.Iterable<Run>? activeRuns,
  }) {
    final result = create();
    if (jobs != null) result.jobs.addAll(jobs);
    if (activeRuns != null) result.activeRuns.addAll(activeRuns);
    return result;
  }

  TaskSnapshot._();

  factory TaskSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TaskSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TaskSnapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<Job>(1, _omitFieldNames ? '' : 'jobs', subBuilder: Job.create)
    ..pPM<Run>(2, _omitFieldNames ? '' : 'activeRuns', subBuilder: Run.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TaskSnapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TaskSnapshot copyWith(void Function(TaskSnapshot) updates) =>
      super.copyWith((message) => updates(message as TaskSnapshot))
          as TaskSnapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TaskSnapshot create() => TaskSnapshot._();
  @$core.override
  TaskSnapshot createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TaskSnapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TaskSnapshot>(create);
  static TaskSnapshot? _defaultInstance;

  /// All jobs.
  @$pb.TagNumber(1)
  $pb.PbList<Job> get jobs => $_getList(0);

  /// Queued and running runs.
  @$pb.TagNumber(2)
  $pb.PbList<Run> get activeRuns => $_getList(1);
}

enum TaskEvent_Change { jobChanged, jobRemoved, runChanged, notSet }

/// TaskEvent is a change after the snapshot.
class TaskEvent extends $pb.GeneratedMessage {
  factory TaskEvent({
    Job? jobChanged,
    $core.String? jobRemoved,
    Run? runChanged,
  }) {
    final result = create();
    if (jobChanged != null) result.jobChanged = jobChanged;
    if (jobRemoved != null) result.jobRemoved = jobRemoved;
    if (runChanged != null) result.runChanged = runChanged;
    return result;
  }

  TaskEvent._();

  factory TaskEvent.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TaskEvent.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, TaskEvent_Change> _TaskEvent_ChangeByTag = {
    1: TaskEvent_Change.jobChanged,
    2: TaskEvent_Change.jobRemoved,
    3: TaskEvent_Change.runChanged,
    0: TaskEvent_Change.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TaskEvent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3])
    ..aOM<Job>(1, _omitFieldNames ? '' : 'jobChanged', subBuilder: Job.create)
    ..aOS(2, _omitFieldNames ? '' : 'jobRemoved')
    ..aOM<Run>(3, _omitFieldNames ? '' : 'runChanged', subBuilder: Run.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TaskEvent clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TaskEvent copyWith(void Function(TaskEvent) updates) =>
      super.copyWith((message) => updates(message as TaskEvent)) as TaskEvent;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TaskEvent create() => TaskEvent._();
  @$core.override
  TaskEvent createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TaskEvent getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TaskEvent>(create);
  static TaskEvent? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  TaskEvent_Change whichChange() => _TaskEvent_ChangeByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearChange() => $_clearField($_whichOneof(0));

  /// A job was created or changed.
  @$pb.TagNumber(1)
  Job get jobChanged => $_getN(0);
  @$pb.TagNumber(1)
  set jobChanged(Job value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasJobChanged() => $_has(0);
  @$pb.TagNumber(1)
  void clearJobChanged() => $_clearField(1);
  @$pb.TagNumber(1)
  Job ensureJobChanged() => $_ensure(0);

  /// A job was deleted; its id.
  @$pb.TagNumber(2)
  $core.String get jobRemoved => $_getSZ(1);
  @$pb.TagNumber(2)
  set jobRemoved($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasJobRemoved() => $_has(1);
  @$pb.TagNumber(2)
  void clearJobRemoved() => $_clearField(2);

  /// A run was created or changed state.
  @$pb.TagNumber(3)
  Run get runChanged => $_getN(2);
  @$pb.TagNumber(3)
  set runChanged(Run value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasRunChanged() => $_has(2);
  @$pb.TagNumber(3)
  void clearRunChanged() => $_clearField(3);
  @$pb.TagNumber(3)
  Run ensureRunChanged() => $_ensure(2);
}

enum WatchTasksResponse_Event { snapshot, change, notSet }

/// WatchTasksResponse is one event of WatchTasks.
class WatchTasksResponse extends $pb.GeneratedMessage {
  factory WatchTasksResponse({
    TaskSnapshot? snapshot,
    TaskEvent? change,
  }) {
    final result = create();
    if (snapshot != null) result.snapshot = snapshot;
    if (change != null) result.change = change;
    return result;
  }

  WatchTasksResponse._();

  factory WatchTasksResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory WatchTasksResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, WatchTasksResponse_Event>
      _WatchTasksResponse_EventByTag = {
    1: WatchTasksResponse_Event.snapshot,
    2: WatchTasksResponse_Event.change,
    0: WatchTasksResponse_Event.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'WatchTasksResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2])
    ..aOM<TaskSnapshot>(1, _omitFieldNames ? '' : 'snapshot',
        subBuilder: TaskSnapshot.create)
    ..aOM<TaskEvent>(2, _omitFieldNames ? '' : 'change',
        subBuilder: TaskEvent.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchTasksResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchTasksResponse copyWith(void Function(WatchTasksResponse) updates) =>
      super.copyWith((message) => updates(message as WatchTasksResponse))
          as WatchTasksResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static WatchTasksResponse create() => WatchTasksResponse._();
  @$core.override
  WatchTasksResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static WatchTasksResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<WatchTasksResponse>(create);
  static WatchTasksResponse? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  WatchTasksResponse_Event whichEvent() =>
      _WatchTasksResponse_EventByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearEvent() => $_clearField($_whichOneof(0));

  /// First event.
  @$pb.TagNumber(1)
  TaskSnapshot get snapshot => $_getN(0);
  @$pb.TagNumber(1)
  set snapshot(TaskSnapshot value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSnapshot() => $_has(0);
  @$pb.TagNumber(1)
  void clearSnapshot() => $_clearField(1);
  @$pb.TagNumber(1)
  TaskSnapshot ensureSnapshot() => $_ensure(0);

  /// Every later event.
  @$pb.TagNumber(2)
  TaskEvent get change => $_getN(1);
  @$pb.TagNumber(2)
  set change(TaskEvent value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasChange() => $_has(1);
  @$pb.TagNumber(2)
  void clearChange() => $_clearField(2);
  @$pb.TagNumber(2)
  TaskEvent ensureChange() => $_ensure(1);
}

/// PruneRunsRequest deletes finished runs.
class PruneRunsRequest extends $pb.GeneratedMessage {
  factory PruneRunsRequest({
    $core.String? jobId,
  }) {
    final result = create();
    if (jobId != null) result.jobId = jobId;
    return result;
  }

  PruneRunsRequest._();

  factory PruneRunsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PruneRunsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PruneRunsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'jobId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PruneRunsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PruneRunsRequest copyWith(void Function(PruneRunsRequest) updates) =>
      super.copyWith((message) => updates(message as PruneRunsRequest))
          as PruneRunsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PruneRunsRequest create() => PruneRunsRequest._();
  @$core.override
  PruneRunsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PruneRunsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PruneRunsRequest>(create);
  static PruneRunsRequest? _defaultInstance;

  /// Only this job; empty means all jobs.
  @$pb.TagNumber(1)
  $core.String get jobId => $_getSZ(0);
  @$pb.TagNumber(1)
  set jobId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasJobId() => $_has(0);
  @$pb.TagNumber(1)
  void clearJobId() => $_clearField(1);
}

/// PruneRunsResponse reports the deletion.
class PruneRunsResponse extends $pb.GeneratedMessage {
  factory PruneRunsResponse({
    $core.int? deleted,
  }) {
    final result = create();
    if (deleted != null) result.deleted = deleted;
    return result;
  }

  PruneRunsResponse._();

  factory PruneRunsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PruneRunsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PruneRunsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'deleted', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PruneRunsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PruneRunsResponse copyWith(void Function(PruneRunsResponse) updates) =>
      super.copyWith((message) => updates(message as PruneRunsResponse))
          as PruneRunsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PruneRunsResponse create() => PruneRunsResponse._();
  @$core.override
  PruneRunsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PruneRunsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PruneRunsResponse>(create);
  static PruneRunsResponse? _defaultInstance;

  /// Runs deleted.
  @$pb.TagNumber(1)
  $core.int get deleted => $_getIZ(0);
  @$pb.TagNumber(1)
  set deleted($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDeleted() => $_has(0);
  @$pb.TagNumber(1)
  void clearDeleted() => $_clearField(1);
}

/// ListChannelsRequest has no fields.
class ListChannelsRequest extends $pb.GeneratedMessage {
  factory ListChannelsRequest() => create();

  ListChannelsRequest._();

  factory ListChannelsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListChannelsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListChannelsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListChannelsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListChannelsRequest copyWith(void Function(ListChannelsRequest) updates) =>
      super.copyWith((message) => updates(message as ListChannelsRequest))
          as ListChannelsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListChannelsRequest create() => ListChannelsRequest._();
  @$core.override
  ListChannelsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListChannelsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListChannelsRequest>(create);
  static ListChannelsRequest? _defaultInstance;
}

/// ListChannelsResponse lists channels.
class ListChannelsResponse extends $pb.GeneratedMessage {
  factory ListChannelsResponse({
    $core.Iterable<Channel>? channels,
  }) {
    final result = create();
    if (channels != null) result.channels.addAll(channels);
    return result;
  }

  ListChannelsResponse._();

  factory ListChannelsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListChannelsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListChannelsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<Channel>(1, _omitFieldNames ? '' : 'channels',
        subBuilder: Channel.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListChannelsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListChannelsResponse copyWith(void Function(ListChannelsResponse) updates) =>
      super.copyWith((message) => updates(message as ListChannelsResponse))
          as ListChannelsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListChannelsResponse create() => ListChannelsResponse._();
  @$core.override
  ListChannelsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListChannelsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListChannelsResponse>(create);
  static ListChannelsResponse? _defaultInstance;

  /// Channels.
  @$pb.TagNumber(1)
  $pb.PbList<Channel> get channels => $_getList(0);
}

/// SaveChannelRequest creates or updates a channel.
class SaveChannelRequest extends $pb.GeneratedMessage {
  factory SaveChannelRequest({
    Channel? channel,
    ChannelSecrets? secrets,
  }) {
    final result = create();
    if (channel != null) result.channel = channel;
    if (secrets != null) result.secrets = secrets;
    return result;
  }

  SaveChannelRequest._();

  factory SaveChannelRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SaveChannelRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SaveChannelRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Channel>(1, _omitFieldNames ? '' : 'channel',
        subBuilder: Channel.create)
    ..aOM<ChannelSecrets>(2, _omitFieldNames ? '' : 'secrets',
        subBuilder: ChannelSecrets.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveChannelRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveChannelRequest copyWith(void Function(SaveChannelRequest) updates) =>
      super.copyWith((message) => updates(message as SaveChannelRequest))
          as SaveChannelRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SaveChannelRequest create() => SaveChannelRequest._();
  @$core.override
  SaveChannelRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SaveChannelRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SaveChannelRequest>(create);
  static SaveChannelRequest? _defaultInstance;

  /// Channel; an empty id creates.
  @$pb.TagNumber(1)
  Channel get channel => $_getN(0);
  @$pb.TagNumber(1)
  set channel(Channel value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasChannel() => $_has(0);
  @$pb.TagNumber(1)
  void clearChannel() => $_clearField(1);
  @$pb.TagNumber(1)
  Channel ensureChannel() => $_ensure(0);

  /// Secrets to store.
  @$pb.TagNumber(2)
  ChannelSecrets get secrets => $_getN(1);
  @$pb.TagNumber(2)
  set secrets(ChannelSecrets value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSecrets() => $_has(1);
  @$pb.TagNumber(2)
  void clearSecrets() => $_clearField(2);
  @$pb.TagNumber(2)
  ChannelSecrets ensureSecrets() => $_ensure(1);
}

/// SaveChannelResponse returns the channel or an in-band error.
class SaveChannelResponse extends $pb.GeneratedMessage {
  factory SaveChannelResponse({
    Channel? channel,
    TaskError? error,
  }) {
    final result = create();
    if (channel != null) result.channel = channel;
    if (error != null) result.error = error;
    return result;
  }

  SaveChannelResponse._();

  factory SaveChannelResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SaveChannelResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SaveChannelResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Channel>(1, _omitFieldNames ? '' : 'channel',
        subBuilder: Channel.create)
    ..aOM<TaskError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: TaskError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveChannelResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveChannelResponse copyWith(void Function(SaveChannelResponse) updates) =>
      super.copyWith((message) => updates(message as SaveChannelResponse))
          as SaveChannelResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SaveChannelResponse create() => SaveChannelResponse._();
  @$core.override
  SaveChannelResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SaveChannelResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SaveChannelResponse>(create);
  static SaveChannelResponse? _defaultInstance;

  /// Stored channel, unset on error.
  @$pb.TagNumber(1)
  Channel get channel => $_getN(0);
  @$pb.TagNumber(1)
  set channel(Channel value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasChannel() => $_has(0);
  @$pb.TagNumber(1)
  void clearChannel() => $_clearField(1);
  @$pb.TagNumber(1)
  Channel ensureChannel() => $_ensure(0);

  /// Failure, e.g. a URL that is not https.
  @$pb.TagNumber(2)
  TaskError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(TaskError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  TaskError ensureError() => $_ensure(1);
}

/// DeleteChannelRequest selects a channel.
class DeleteChannelRequest extends $pb.GeneratedMessage {
  factory DeleteChannelRequest({
    $core.String? channelId,
  }) {
    final result = create();
    if (channelId != null) result.channelId = channelId;
    return result;
  }

  DeleteChannelRequest._();

  factory DeleteChannelRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DeleteChannelRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteChannelRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'channelId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteChannelRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteChannelRequest copyWith(void Function(DeleteChannelRequest) updates) =>
      super.copyWith((message) => updates(message as DeleteChannelRequest))
          as DeleteChannelRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DeleteChannelRequest create() => DeleteChannelRequest._();
  @$core.override
  DeleteChannelRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DeleteChannelRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteChannelRequest>(create);
  static DeleteChannelRequest? _defaultInstance;

  /// Channel id.
  @$pb.TagNumber(1)
  $core.String get channelId => $_getSZ(0);
  @$pb.TagNumber(1)
  set channelId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasChannelId() => $_has(0);
  @$pb.TagNumber(1)
  void clearChannelId() => $_clearField(1);
}

/// DeleteChannelResponse has no fields.
class DeleteChannelResponse extends $pb.GeneratedMessage {
  factory DeleteChannelResponse() => create();

  DeleteChannelResponse._();

  factory DeleteChannelResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DeleteChannelResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteChannelResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteChannelResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteChannelResponse copyWith(
          void Function(DeleteChannelResponse) updates) =>
      super.copyWith((message) => updates(message as DeleteChannelResponse))
          as DeleteChannelResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DeleteChannelResponse create() => DeleteChannelResponse._();
  @$core.override
  DeleteChannelResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DeleteChannelResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteChannelResponse>(create);
  static DeleteChannelResponse? _defaultInstance;
}

/// TestChannelRequest selects a channel.
class TestChannelRequest extends $pb.GeneratedMessage {
  factory TestChannelRequest({
    $core.String? channelId,
  }) {
    final result = create();
    if (channelId != null) result.channelId = channelId;
    return result;
  }

  TestChannelRequest._();

  factory TestChannelRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TestChannelRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TestChannelRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'channelId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TestChannelRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TestChannelRequest copyWith(void Function(TestChannelRequest) updates) =>
      super.copyWith((message) => updates(message as TestChannelRequest))
          as TestChannelRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TestChannelRequest create() => TestChannelRequest._();
  @$core.override
  TestChannelRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TestChannelRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TestChannelRequest>(create);
  static TestChannelRequest? _defaultInstance;

  /// Channel id.
  @$pb.TagNumber(1)
  $core.String get channelId => $_getSZ(0);
  @$pb.TagNumber(1)
  set channelId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasChannelId() => $_has(0);
  @$pb.TagNumber(1)
  void clearChannelId() => $_clearField(1);
}

/// TestChannelResponse reports the sample delivery.
class TestChannelResponse extends $pb.GeneratedMessage {
  factory TestChannelResponse({
    $core.bool? delivered,
    $core.int? httpStatus,
    TaskError? error,
  }) {
    final result = create();
    if (delivered != null) result.delivered = delivered;
    if (httpStatus != null) result.httpStatus = httpStatus;
    if (error != null) result.error = error;
    return result;
  }

  TestChannelResponse._();

  factory TestChannelResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TestChannelResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TestChannelResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'delivered')
    ..aI(2, _omitFieldNames ? '' : 'httpStatus', fieldType: $pb.PbFieldType.OU3)
    ..aOM<TaskError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: TaskError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TestChannelResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TestChannelResponse copyWith(void Function(TestChannelResponse) updates) =>
      super.copyWith((message) => updates(message as TestChannelResponse))
          as TestChannelResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TestChannelResponse create() => TestChannelResponse._();
  @$core.override
  TestChannelResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TestChannelResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TestChannelResponse>(create);
  static TestChannelResponse? _defaultInstance;

  /// The sample was delivered.
  @$pb.TagNumber(1)
  $core.bool get delivered => $_getBF(0);
  @$pb.TagNumber(1)
  set delivered($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDelivered() => $_has(0);
  @$pb.TagNumber(1)
  void clearDelivered() => $_clearField(1);

  /// HTTP status for webhooks, 0 otherwise.
  @$pb.TagNumber(2)
  $core.int get httpStatus => $_getIZ(1);
  @$pb.TagNumber(2)
  set httpStatus($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHttpStatus() => $_has(1);
  @$pb.TagNumber(2)
  void clearHttpStatus() => $_clearField(2);

  /// Failure.
  @$pb.TagNumber(3)
  TaskError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(TaskError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  TaskError ensureError() => $_ensure(2);
}

/// GetOutputRootsRequest has no fields.
class GetOutputRootsRequest extends $pb.GeneratedMessage {
  factory GetOutputRootsRequest() => create();

  GetOutputRootsRequest._();

  factory GetOutputRootsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetOutputRootsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetOutputRootsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOutputRootsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOutputRootsRequest copyWith(
          void Function(GetOutputRootsRequest) updates) =>
      super.copyWith((message) => updates(message as GetOutputRootsRequest))
          as GetOutputRootsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetOutputRootsRequest create() => GetOutputRootsRequest._();
  @$core.override
  GetOutputRootsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetOutputRootsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetOutputRootsRequest>(create);
  static GetOutputRootsRequest? _defaultInstance;
}

/// GetOutputRootsResponse lists approved directories.
class GetOutputRootsResponse extends $pb.GeneratedMessage {
  factory GetOutputRootsResponse({
    $core.Iterable<OutputRoot>? roots,
  }) {
    final result = create();
    if (roots != null) result.roots.addAll(roots);
    return result;
  }

  GetOutputRootsResponse._();

  factory GetOutputRootsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetOutputRootsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetOutputRootsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<OutputRoot>(1, _omitFieldNames ? '' : 'roots',
        subBuilder: OutputRoot.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOutputRootsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOutputRootsResponse copyWith(
          void Function(GetOutputRootsResponse) updates) =>
      super.copyWith((message) => updates(message as GetOutputRootsResponse))
          as GetOutputRootsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetOutputRootsResponse create() => GetOutputRootsResponse._();
  @$core.override
  GetOutputRootsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetOutputRootsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetOutputRootsResponse>(create);
  static GetOutputRootsResponse? _defaultInstance;

  /// Roots.
  @$pb.TagNumber(1)
  $pb.PbList<OutputRoot> get roots => $_getList(0);
}

/// SetOutputRootsRequest replaces the approved directories.
class SetOutputRootsRequest extends $pb.GeneratedMessage {
  factory SetOutputRootsRequest({
    $core.Iterable<OutputRoot>? roots,
  }) {
    final result = create();
    if (roots != null) result.roots.addAll(roots);
    return result;
  }

  SetOutputRootsRequest._();

  factory SetOutputRootsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SetOutputRootsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetOutputRootsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<OutputRoot>(1, _omitFieldNames ? '' : 'roots',
        subBuilder: OutputRoot.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetOutputRootsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetOutputRootsRequest copyWith(
          void Function(SetOutputRootsRequest) updates) =>
      super.copyWith((message) => updates(message as SetOutputRootsRequest))
          as SetOutputRootsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SetOutputRootsRequest create() => SetOutputRootsRequest._();
  @$core.override
  SetOutputRootsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SetOutputRootsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetOutputRootsRequest>(create);
  static SetOutputRootsRequest? _defaultInstance;

  /// Roots; an empty id creates.
  @$pb.TagNumber(1)
  $pb.PbList<OutputRoot> get roots => $_getList(0);
}

/// SetOutputRootsResponse returns the stored roots or an in-band error.
class SetOutputRootsResponse extends $pb.GeneratedMessage {
  factory SetOutputRootsResponse({
    $core.Iterable<OutputRoot>? roots,
    TaskError? error,
  }) {
    final result = create();
    if (roots != null) result.roots.addAll(roots);
    if (error != null) result.error = error;
    return result;
  }

  SetOutputRootsResponse._();

  factory SetOutputRootsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SetOutputRootsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetOutputRootsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<OutputRoot>(1, _omitFieldNames ? '' : 'roots',
        subBuilder: OutputRoot.create)
    ..aOM<TaskError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: TaskError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetOutputRootsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetOutputRootsResponse copyWith(
          void Function(SetOutputRootsResponse) updates) =>
      super.copyWith((message) => updates(message as SetOutputRootsResponse))
          as SetOutputRootsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SetOutputRootsResponse create() => SetOutputRootsResponse._();
  @$core.override
  SetOutputRootsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SetOutputRootsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetOutputRootsResponse>(create);
  static SetOutputRootsResponse? _defaultInstance;

  /// Stored roots.
  @$pb.TagNumber(1)
  $pb.PbList<OutputRoot> get roots => $_getList(0);

  /// Failure.
  @$pb.TagNumber(2)
  TaskError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(TaskError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  TaskError ensureError() => $_ensure(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
