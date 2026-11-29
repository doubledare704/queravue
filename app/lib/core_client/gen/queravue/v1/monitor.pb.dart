// This is a generated file - do not edit.
//
// Generated from queravue/v1/monitor.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'monitor.pbenum.dart';
import 'stats.pb.dart' as $1;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'monitor.pbenum.dart';

/// MonitorError describes a failure. The message never contains secrets or row
/// data.
class MonitorError extends $pb.GeneratedMessage {
  factory MonitorError({
    MonitorErrorKind? kind,
    $core.String? message,
    $core.String? hint,
    $core.String? operation,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (message != null) result.message = message;
    if (hint != null) result.hint = hint;
    if (operation != null) result.operation = operation;
    return result;
  }

  MonitorError._();

  factory MonitorError.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MonitorError.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MonitorError',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<MonitorErrorKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: MonitorErrorKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..aOS(3, _omitFieldNames ? '' : 'hint')
    ..aOS(4, _omitFieldNames ? '' : 'operation')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MonitorError clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MonitorError copyWith(void Function(MonitorError) updates) =>
      super.copyWith((message) => updates(message as MonitorError))
          as MonitorError;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MonitorError create() => MonitorError._();
  @$core.override
  MonitorError createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MonitorError getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MonitorError>(create);
  static MonitorError? _defaultInstance;

  /// Failure class.
  @$pb.TagNumber(1)
  MonitorErrorKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(MonitorErrorKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Human-readable detail, safe to show.
  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);

  /// For UNAVAILABLE and PERMISSION: the setting, command or grant that fixes
  /// it.
  @$pb.TagNumber(3)
  $core.String get hint => $_getSZ(2);
  @$pb.TagNumber(3)
  set hint($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHint() => $_has(2);
  @$pb.TagNumber(3)
  void clearHint() => $_clearField(3);

  /// For CONFIRMATION_REQUIRED: what needs confirming, for example "terminate
  /// backend 4242".
  @$pb.TagNumber(4)
  $core.String get operation => $_getSZ(3);
  @$pb.TagNumber(4)
  set operation($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasOperation() => $_has(3);
  @$pb.TagNumber(4)
  void clearOperation() => $_clearField(4);
}

/// MetricDescriptor describes one metric.
class MetricDescriptor extends $pb.GeneratedMessage {
  factory MetricDescriptor({
    $core.String? key,
    $core.String? label,
    MetricUnit? unit,
    MetricKind? kind,
    MetricGroup? group,
    $core.String? description,
  }) {
    final result = create();
    if (key != null) result.key = key;
    if (label != null) result.label = label;
    if (unit != null) result.unit = unit;
    if (kind != null) result.kind = kind;
    if (group != null) result.group = group;
    if (description != null) result.description = description;
    return result;
  }

  MetricDescriptor._();

  factory MetricDescriptor.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MetricDescriptor.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MetricDescriptor',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'key')
    ..aOS(2, _omitFieldNames ? '' : 'label')
    ..aE<MetricUnit>(3, _omitFieldNames ? '' : 'unit',
        enumValues: MetricUnit.values)
    ..aE<MetricKind>(4, _omitFieldNames ? '' : 'kind',
        enumValues: MetricKind.values)
    ..aE<MetricGroup>(5, _omitFieldNames ? '' : 'group',
        enumValues: MetricGroup.values)
    ..aOS(6, _omitFieldNames ? '' : 'description')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MetricDescriptor clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MetricDescriptor copyWith(void Function(MetricDescriptor) updates) =>
      super.copyWith((message) => updates(message as MetricDescriptor))
          as MetricDescriptor;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MetricDescriptor create() => MetricDescriptor._();
  @$core.override
  MetricDescriptor createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MetricDescriptor getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MetricDescriptor>(create);
  static MetricDescriptor? _defaultInstance;

  /// Stable key. Shared keys such as "connections.active" or
  /// "cache.hit_ratio" mean the same on every engine; others are
  /// engine-prefixed.
  @$pb.TagNumber(1)
  $core.String get key => $_getSZ(0);
  @$pb.TagNumber(1)
  set key($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearKey() => $_clearField(1);

  /// Label to show.
  @$pb.TagNumber(2)
  $core.String get label => $_getSZ(1);
  @$pb.TagNumber(2)
  set label($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLabel() => $_has(1);
  @$pb.TagNumber(2)
  void clearLabel() => $_clearField(2);

  /// Unit of the sampled value.
  @$pb.TagNumber(3)
  MetricUnit get unit => $_getN(2);
  @$pb.TagNumber(3)
  set unit(MetricUnit value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasUnit() => $_has(2);
  @$pb.TagNumber(3)
  void clearUnit() => $_clearField(3);

  /// How the server reports it.
  @$pb.TagNumber(4)
  MetricKind get kind => $_getN(3);
  @$pb.TagNumber(4)
  set kind(MetricKind value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasKind() => $_has(3);
  @$pb.TagNumber(4)
  void clearKind() => $_clearField(4);

  /// Dashboard group.
  @$pb.TagNumber(5)
  MetricGroup get group => $_getN(4);
  @$pb.TagNumber(5)
  set group(MetricGroup value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasGroup() => $_has(4);
  @$pb.TagNumber(5)
  void clearGroup() => $_clearField(5);

  /// Longer explanation for a tooltip; may be empty.
  @$pb.TagNumber(6)
  $core.String get description => $_getSZ(5);
  @$pb.TagNumber(6)
  set description($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDescription() => $_has(5);
  @$pb.TagNumber(6)
  void clearDescription() => $_clearField(6);
}

/// MetricValue is one metric in a sample.
class MetricValue extends $pb.GeneratedMessage {
  factory MetricValue({
    $core.String? key,
    $core.double? value,
  }) {
    final result = create();
    if (key != null) result.key = key;
    if (value != null) result.value = value;
    return result;
  }

  MetricValue._();

  factory MetricValue.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MetricValue.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MetricValue',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'key')
    ..aD(2, _omitFieldNames ? '' : 'value')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MetricValue clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MetricValue copyWith(void Function(MetricValue) updates) =>
      super.copyWith((message) => updates(message as MetricValue))
          as MetricValue;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MetricValue create() => MetricValue._();
  @$core.override
  MetricValue createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MetricValue getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MetricValue>(create);
  static MetricValue? _defaultInstance;

  /// MetricDescriptor key.
  @$pb.TagNumber(1)
  $core.String get key => $_getSZ(0);
  @$pb.TagNumber(1)
  set key($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearKey() => $_clearField(1);

  /// Value in the descriptor's unit; unset when unknown or after a counter
  /// reset.
  @$pb.TagNumber(2)
  $core.double get value => $_getN(1);
  @$pb.TagNumber(2)
  set value($core.double value) => $_setDouble(1, value);
  @$pb.TagNumber(2)
  $core.bool hasValue() => $_has(1);
  @$pb.TagNumber(2)
  void clearValue() => $_clearField(2);
}

/// MetricSample is every metric at one instant.
class MetricSample extends $pb.GeneratedMessage {
  factory MetricSample({
    $fixnum.Int64? unixMs,
    $core.Iterable<MetricValue>? values,
  }) {
    final result = create();
    if (unixMs != null) result.unixMs = unixMs;
    if (values != null) result.values.addAll(values);
    return result;
  }

  MetricSample._();

  factory MetricSample.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MetricSample.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MetricSample',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aInt64(1, _omitFieldNames ? '' : 'unixMs')
    ..pPM<MetricValue>(2, _omitFieldNames ? '' : 'values',
        subBuilder: MetricValue.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MetricSample clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MetricSample copyWith(void Function(MetricSample) updates) =>
      super.copyWith((message) => updates(message as MetricSample))
          as MetricSample;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MetricSample create() => MetricSample._();
  @$core.override
  MetricSample createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MetricSample getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MetricSample>(create);
  static MetricSample? _defaultInstance;

  /// Sample time, Unix milliseconds.
  @$pb.TagNumber(1)
  $fixnum.Int64 get unixMs => $_getI64(0);
  @$pb.TagNumber(1)
  set unixMs($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUnixMs() => $_has(0);
  @$pb.TagNumber(1)
  void clearUnixMs() => $_clearField(1);

  /// Values; a metric missing from the list is unknown.
  @$pb.TagNumber(2)
  $pb.PbList<MetricValue> get values => $_getList(1);
}

/// ListMetricsRequest names the session.
class ListMetricsRequest extends $pb.GeneratedMessage {
  factory ListMetricsRequest({
    $core.String? sessionId,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    return result;
  }

  ListMetricsRequest._();

  factory ListMetricsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListMetricsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMetricsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMetricsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMetricsRequest copyWith(void Function(ListMetricsRequest) updates) =>
      super.copyWith((message) => updates(message as ListMetricsRequest))
          as ListMetricsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListMetricsRequest create() => ListMetricsRequest._();
  @$core.override
  ListMetricsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListMetricsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMetricsRequest>(create);
  static ListMetricsRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);
}

/// ListMetricsResponse lists the metrics.
class ListMetricsResponse extends $pb.GeneratedMessage {
  factory ListMetricsResponse({
    $core.Iterable<MetricDescriptor>? metrics,
    MonitorError? error,
  }) {
    final result = create();
    if (metrics != null) result.metrics.addAll(metrics);
    if (error != null) result.error = error;
    return result;
  }

  ListMetricsResponse._();

  factory ListMetricsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListMetricsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMetricsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<MetricDescriptor>(1, _omitFieldNames ? '' : 'metrics',
        subBuilder: MetricDescriptor.create)
    ..aOM<MonitorError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: MonitorError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMetricsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMetricsResponse copyWith(void Function(ListMetricsResponse) updates) =>
      super.copyWith((message) => updates(message as ListMetricsResponse))
          as ListMetricsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListMetricsResponse create() => ListMetricsResponse._();
  @$core.override
  ListMetricsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListMetricsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMetricsResponse>(create);
  static ListMetricsResponse? _defaultInstance;

  /// Metrics in display order.
  @$pb.TagNumber(1)
  $pb.PbList<MetricDescriptor> get metrics => $_getList(0);

  /// Set when the monitoring connection could not be opened.
  @$pb.TagNumber(2)
  MonitorError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(MonitorError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  MonitorError ensureError() => $_ensure(1);
}

/// WatchMetricsRequest starts a watch.
class WatchMetricsRequest extends $pb.GeneratedMessage {
  factory WatchMetricsRequest({
    $core.String? sessionId,
    $core.int? intervalMs,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (intervalMs != null) result.intervalMs = intervalMs;
    return result;
  }

  WatchMetricsRequest._();

  factory WatchMetricsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory WatchMetricsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'WatchMetricsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aI(2, _omitFieldNames ? '' : 'intervalMs', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchMetricsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchMetricsRequest copyWith(void Function(WatchMetricsRequest) updates) =>
      super.copyWith((message) => updates(message as WatchMetricsRequest))
          as WatchMetricsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static WatchMetricsRequest create() => WatchMetricsRequest._();
  @$core.override
  WatchMetricsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static WatchMetricsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<WatchMetricsRequest>(create);
  static WatchMetricsRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// Sampling interval in milliseconds; 0 means 2000, values under 1000 are
  /// raised to 1000.
  @$pb.TagNumber(2)
  $core.int get intervalMs => $_getIZ(1);
  @$pb.TagNumber(2)
  set intervalMs($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIntervalMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearIntervalMs() => $_clearField(2);
}

/// MetricBackfill is the first message of a watch.
class MetricBackfill extends $pb.GeneratedMessage {
  factory MetricBackfill({
    $core.Iterable<MetricDescriptor>? metrics,
    $core.Iterable<MetricSample>? samples,
    $core.int? intervalMs,
  }) {
    final result = create();
    if (metrics != null) result.metrics.addAll(metrics);
    if (samples != null) result.samples.addAll(samples);
    if (intervalMs != null) result.intervalMs = intervalMs;
    return result;
  }

  MetricBackfill._();

  factory MetricBackfill.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MetricBackfill.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MetricBackfill',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<MetricDescriptor>(1, _omitFieldNames ? '' : 'metrics',
        subBuilder: MetricDescriptor.create)
    ..pPM<MetricSample>(2, _omitFieldNames ? '' : 'samples',
        subBuilder: MetricSample.create)
    ..aI(3, _omitFieldNames ? '' : 'intervalMs', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MetricBackfill clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MetricBackfill copyWith(void Function(MetricBackfill) updates) =>
      super.copyWith((message) => updates(message as MetricBackfill))
          as MetricBackfill;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MetricBackfill create() => MetricBackfill._();
  @$core.override
  MetricBackfill createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MetricBackfill getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MetricBackfill>(create);
  static MetricBackfill? _defaultInstance;

  /// Metrics in display order.
  @$pb.TagNumber(1)
  $pb.PbList<MetricDescriptor> get metrics => $_getList(0);

  /// Recent samples, oldest first, at most 15 minutes.
  @$pb.TagNumber(2)
  $pb.PbList<MetricSample> get samples => $_getList(1);

  /// Effective sampling interval in milliseconds.
  @$pb.TagNumber(3)
  $core.int get intervalMs => $_getIZ(2);
  @$pb.TagNumber(3)
  set intervalMs($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIntervalMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearIntervalMs() => $_clearField(3);
}

enum WatchMetricsResponse_Event { backfill, sample, error, notSet }

/// WatchMetricsResponse is one watch event.
class WatchMetricsResponse extends $pb.GeneratedMessage {
  factory WatchMetricsResponse({
    MetricBackfill? backfill,
    MetricSample? sample,
    MonitorError? error,
  }) {
    final result = create();
    if (backfill != null) result.backfill = backfill;
    if (sample != null) result.sample = sample;
    if (error != null) result.error = error;
    return result;
  }

  WatchMetricsResponse._();

  factory WatchMetricsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory WatchMetricsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, WatchMetricsResponse_Event>
      _WatchMetricsResponse_EventByTag = {
    1: WatchMetricsResponse_Event.backfill,
    2: WatchMetricsResponse_Event.sample,
    3: WatchMetricsResponse_Event.error,
    0: WatchMetricsResponse_Event.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'WatchMetricsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3])
    ..aOM<MetricBackfill>(1, _omitFieldNames ? '' : 'backfill',
        subBuilder: MetricBackfill.create)
    ..aOM<MetricSample>(2, _omitFieldNames ? '' : 'sample',
        subBuilder: MetricSample.create)
    ..aOM<MonitorError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: MonitorError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchMetricsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchMetricsResponse copyWith(void Function(WatchMetricsResponse) updates) =>
      super.copyWith((message) => updates(message as WatchMetricsResponse))
          as WatchMetricsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static WatchMetricsResponse create() => WatchMetricsResponse._();
  @$core.override
  WatchMetricsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static WatchMetricsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<WatchMetricsResponse>(create);
  static WatchMetricsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  WatchMetricsResponse_Event whichEvent() =>
      _WatchMetricsResponse_EventByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearEvent() => $_clearField($_whichOneof(0));

  /// Descriptors and recent history; always first.
  @$pb.TagNumber(1)
  MetricBackfill get backfill => $_getN(0);
  @$pb.TagNumber(1)
  set backfill(MetricBackfill value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasBackfill() => $_has(0);
  @$pb.TagNumber(1)
  void clearBackfill() => $_clearField(1);
  @$pb.TagNumber(1)
  MetricBackfill ensureBackfill() => $_ensure(0);

  /// A new sample.
  @$pb.TagNumber(2)
  MetricSample get sample => $_getN(1);
  @$pb.TagNumber(2)
  set sample(MetricSample value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSample() => $_has(1);
  @$pb.TagNumber(2)
  void clearSample() => $_clearField(2);
  @$pb.TagNumber(2)
  MetricSample ensureSample() => $_ensure(1);

  /// A sampling failure. Sampling continues with backoff unless the kind is
  /// NETWORK, which ends the stream.
  @$pb.TagNumber(3)
  MonitorError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(MonitorError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  MonitorError ensureError() => $_ensure(2);
}

/// Activity is one server session or running statement.
class Activity extends $pb.GeneratedMessage {
  factory Activity({
    $core.String? id,
    $core.String? user,
    $core.String? database,
    $core.String? client,
    $core.String? state,
    $core.String? query,
    $fixnum.Int64? startedUnixMs,
    $core.double? durationMs,
    $core.String? wait,
    $core.Iterable<$1.StatEntry>? details,
    $core.bool? cancellable,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (user != null) result.user = user;
    if (database != null) result.database = database;
    if (client != null) result.client = client;
    if (state != null) result.state = state;
    if (query != null) result.query = query;
    if (startedUnixMs != null) result.startedUnixMs = startedUnixMs;
    if (durationMs != null) result.durationMs = durationMs;
    if (wait != null) result.wait = wait;
    if (details != null) result.details.addAll(details);
    if (cancellable != null) result.cancellable = cancellable;
    return result;
  }

  Activity._();

  factory Activity.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Activity.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Activity',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'user')
    ..aOS(3, _omitFieldNames ? '' : 'database')
    ..aOS(4, _omitFieldNames ? '' : 'client')
    ..aOS(5, _omitFieldNames ? '' : 'state')
    ..aOS(6, _omitFieldNames ? '' : 'query')
    ..aInt64(7, _omitFieldNames ? '' : 'startedUnixMs')
    ..aD(8, _omitFieldNames ? '' : 'durationMs')
    ..aOS(9, _omitFieldNames ? '' : 'wait')
    ..pPM<$1.StatEntry>(10, _omitFieldNames ? '' : 'details',
        subBuilder: $1.StatEntry.create)
    ..aOB(11, _omitFieldNames ? '' : 'cancellable')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Activity clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Activity copyWith(void Function(Activity) updates) =>
      super.copyWith((message) => updates(message as Activity)) as Activity;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Activity create() => Activity._();
  @$core.override
  Activity createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Activity getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Activity>(create);
  static Activity? _defaultInstance;

  /// Engine id to pass to CancelActivity: a backend pid, process id, spid or
  /// Mongo opid.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// User name.
  @$pb.TagNumber(2)
  $core.String get user => $_getSZ(1);
  @$pb.TagNumber(2)
  set user($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUser() => $_has(1);
  @$pb.TagNumber(2)
  void clearUser() => $_clearField(2);

  /// Database.
  @$pb.TagNumber(3)
  $core.String get database => $_getSZ(2);
  @$pb.TagNumber(3)
  set database($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDatabase() => $_has(2);
  @$pb.TagNumber(3)
  void clearDatabase() => $_clearField(3);

  /// Client address or application name.
  @$pb.TagNumber(4)
  $core.String get client => $_getSZ(3);
  @$pb.TagNumber(4)
  set client($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasClient() => $_has(3);
  @$pb.TagNumber(4)
  void clearClient() => $_clearField(4);

  /// State as the server names it, for example "active" or "idle in
  /// transaction".
  @$pb.TagNumber(5)
  $core.String get state => $_getSZ(4);
  @$pb.TagNumber(5)
  set state($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasState() => $_has(4);
  @$pb.TagNumber(5)
  void clearState() => $_clearField(5);

  /// Statement text. Shown to the user, never logged.
  @$pb.TagNumber(6)
  $core.String get query => $_getSZ(5);
  @$pb.TagNumber(6)
  set query($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasQuery() => $_has(5);
  @$pb.TagNumber(6)
  void clearQuery() => $_clearField(6);

  /// When the current statement or transaction started, Unix milliseconds.
  @$pb.TagNumber(7)
  $fixnum.Int64 get startedUnixMs => $_getI64(6);
  @$pb.TagNumber(7)
  set startedUnixMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasStartedUnixMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearStartedUnixMs() => $_clearField(7);

  /// How long it has run, in milliseconds.
  @$pb.TagNumber(8)
  $core.double get durationMs => $_getN(7);
  @$pb.TagNumber(8)
  set durationMs($core.double value) => $_setDouble(7, value);
  @$pb.TagNumber(8)
  $core.bool hasDurationMs() => $_has(7);
  @$pb.TagNumber(8)
  void clearDurationMs() => $_clearField(8);

  /// What it waits on, if anything.
  @$pb.TagNumber(9)
  $core.String get wait => $_getSZ(8);
  @$pb.TagNumber(9)
  set wait($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasWait() => $_has(8);
  @$pb.TagNumber(9)
  void clearWait() => $_clearField(9);

  /// Engine-specific figures.
  @$pb.TagNumber(10)
  $pb.PbList<$1.StatEntry> get details => $_getList(9);

  /// CancelActivity can stop it.
  @$pb.TagNumber(11)
  $core.bool get cancellable => $_getBF(10);
  @$pb.TagNumber(11)
  set cancellable($core.bool value) => $_setBool(10, value);
  @$pb.TagNumber(11)
  $core.bool hasCancellable() => $_has(10);
  @$pb.TagNumber(11)
  void clearCancellable() => $_clearField(11);
}

/// ListActivityRequest names the session.
class ListActivityRequest extends $pb.GeneratedMessage {
  factory ListActivityRequest({
    $core.String? sessionId,
    $core.bool? includeIdle,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (includeIdle != null) result.includeIdle = includeIdle;
    return result;
  }

  ListActivityRequest._();

  factory ListActivityRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListActivityRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListActivityRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOB(2, _omitFieldNames ? '' : 'includeIdle')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListActivityRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListActivityRequest copyWith(void Function(ListActivityRequest) updates) =>
      super.copyWith((message) => updates(message as ListActivityRequest))
          as ListActivityRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListActivityRequest create() => ListActivityRequest._();
  @$core.override
  ListActivityRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListActivityRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListActivityRequest>(create);
  static ListActivityRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// Include idle sessions as well as running statements.
  @$pb.TagNumber(2)
  $core.bool get includeIdle => $_getBF(1);
  @$pb.TagNumber(2)
  set includeIdle($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIncludeIdle() => $_has(1);
  @$pb.TagNumber(2)
  void clearIncludeIdle() => $_clearField(2);
}

/// ListActivityResponse lists the activity.
class ListActivityResponse extends $pb.GeneratedMessage {
  factory ListActivityResponse({
    $core.Iterable<Activity>? activities,
    MonitorError? error,
  }) {
    final result = create();
    if (activities != null) result.activities.addAll(activities);
    if (error != null) result.error = error;
    return result;
  }

  ListActivityResponse._();

  factory ListActivityResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListActivityResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListActivityResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<Activity>(1, _omitFieldNames ? '' : 'activities',
        subBuilder: Activity.create)
    ..aOM<MonitorError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: MonitorError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListActivityResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListActivityResponse copyWith(void Function(ListActivityResponse) updates) =>
      super.copyWith((message) => updates(message as ListActivityResponse))
          as ListActivityResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListActivityResponse create() => ListActivityResponse._();
  @$core.override
  ListActivityResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListActivityResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListActivityResponse>(create);
  static ListActivityResponse? _defaultInstance;

  /// Activities, longest running first.
  @$pb.TagNumber(1)
  $pb.PbList<Activity> get activities => $_getList(0);

  /// Set when the list could not be read.
  @$pb.TagNumber(2)
  MonitorError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(MonitorError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  MonitorError ensureError() => $_ensure(1);
}

/// CancelActivityRequest stops one activity.
class CancelActivityRequest extends $pb.GeneratedMessage {
  factory CancelActivityRequest({
    $core.String? sessionId,
    $core.String? activityId,
    $core.bool? terminate,
    $core.bool? confirmed,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (activityId != null) result.activityId = activityId;
    if (terminate != null) result.terminate = terminate;
    if (confirmed != null) result.confirmed = confirmed;
    return result;
  }

  CancelActivityRequest._();

  factory CancelActivityRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CancelActivityRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CancelActivityRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOS(2, _omitFieldNames ? '' : 'activityId')
    ..aOB(3, _omitFieldNames ? '' : 'terminate')
    ..aOB(4, _omitFieldNames ? '' : 'confirmed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CancelActivityRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CancelActivityRequest copyWith(
          void Function(CancelActivityRequest) updates) =>
      super.copyWith((message) => updates(message as CancelActivityRequest))
          as CancelActivityRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CancelActivityRequest create() => CancelActivityRequest._();
  @$core.override
  CancelActivityRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CancelActivityRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CancelActivityRequest>(create);
  static CancelActivityRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// Activity id from ListActivity.
  @$pb.TagNumber(2)
  $core.String get activityId => $_getSZ(1);
  @$pb.TagNumber(2)
  set activityId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasActivityId() => $_has(1);
  @$pb.TagNumber(2)
  void clearActivityId() => $_clearField(2);

  /// End the whole server session, not only its current statement.
  @$pb.TagNumber(3)
  $core.bool get terminate => $_getBF(2);
  @$pb.TagNumber(3)
  set terminate($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTerminate() => $_has(2);
  @$pb.TagNumber(3)
  void clearTerminate() => $_clearField(3);

  /// The user agreed. Without it the call returns CONFIRMATION_REQUIRED.
  @$pb.TagNumber(4)
  $core.bool get confirmed => $_getBF(3);
  @$pb.TagNumber(4)
  set confirmed($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasConfirmed() => $_has(3);
  @$pb.TagNumber(4)
  void clearConfirmed() => $_clearField(4);
}

/// CancelActivityResponse reports the result.
class CancelActivityResponse extends $pb.GeneratedMessage {
  factory CancelActivityResponse({
    MonitorError? error,
  }) {
    final result = create();
    if (error != null) result.error = error;
    return result;
  }

  CancelActivityResponse._();

  factory CancelActivityResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CancelActivityResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CancelActivityResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<MonitorError>(1, _omitFieldNames ? '' : 'error',
        subBuilder: MonitorError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CancelActivityResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CancelActivityResponse copyWith(
          void Function(CancelActivityResponse) updates) =>
      super.copyWith((message) => updates(message as CancelActivityResponse))
          as CancelActivityResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CancelActivityResponse create() => CancelActivityResponse._();
  @$core.override
  CancelActivityResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CancelActivityResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CancelActivityResponse>(create);
  static CancelActivityResponse? _defaultInstance;

  /// Set when nothing was cancelled.
  @$pb.TagNumber(1)
  MonitorError get error => $_getN(0);
  @$pb.TagNumber(1)
  set error(MonitorError value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasError() => $_has(0);
  @$pb.TagNumber(1)
  void clearError() => $_clearField(1);
  @$pb.TagNumber(1)
  MonitorError ensureError() => $_ensure(0);
}

/// SlowQuerySource is one source and its state.
class SlowQuerySource extends $pb.GeneratedMessage {
  factory SlowQuerySource({
    SlowQuerySourceKind? kind,
    $core.String? name,
    $core.bool? available,
    MonitorError? reason,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (name != null) result.name = name;
    if (available != null) result.available = available;
    if (reason != null) result.reason = reason;
    return result;
  }

  SlowQuerySource._();

  factory SlowQuerySource.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SlowQuerySource.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SlowQuerySource',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<SlowQuerySourceKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: SlowQuerySourceKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOB(3, _omitFieldNames ? '' : 'available')
    ..aOM<MonitorError>(4, _omitFieldNames ? '' : 'reason',
        subBuilder: MonitorError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SlowQuerySource clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SlowQuerySource copyWith(void Function(SlowQuerySource) updates) =>
      super.copyWith((message) => updates(message as SlowQuerySource))
          as SlowQuerySource;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SlowQuerySource create() => SlowQuerySource._();
  @$core.override
  SlowQuerySource createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SlowQuerySource getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SlowQuerySource>(create);
  static SlowQuerySource? _defaultInstance;

  /// Source kind.
  @$pb.TagNumber(1)
  SlowQuerySourceKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(SlowQuerySourceKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Name to show, for example "pg_stat_statements".
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// The source can be read now.
  @$pb.TagNumber(3)
  $core.bool get available => $_getBF(2);
  @$pb.TagNumber(3)
  set available($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAvailable() => $_has(2);
  @$pb.TagNumber(3)
  void clearAvailable() => $_clearField(3);

  /// Why it cannot be read, with a hint, when available is false.
  @$pb.TagNumber(4)
  MonitorError get reason => $_getN(3);
  @$pb.TagNumber(4)
  set reason(MonitorError value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasReason() => $_has(3);
  @$pb.TagNumber(4)
  void clearReason() => $_clearField(4);
  @$pb.TagNumber(4)
  MonitorError ensureReason() => $_ensure(3);
}

/// GetSlowQuerySourcesRequest names the session.
class GetSlowQuerySourcesRequest extends $pb.GeneratedMessage {
  factory GetSlowQuerySourcesRequest({
    $core.String? sessionId,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    return result;
  }

  GetSlowQuerySourcesRequest._();

  factory GetSlowQuerySourcesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetSlowQuerySourcesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetSlowQuerySourcesRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSlowQuerySourcesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSlowQuerySourcesRequest copyWith(
          void Function(GetSlowQuerySourcesRequest) updates) =>
      super.copyWith(
              (message) => updates(message as GetSlowQuerySourcesRequest))
          as GetSlowQuerySourcesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetSlowQuerySourcesRequest create() => GetSlowQuerySourcesRequest._();
  @$core.override
  GetSlowQuerySourcesRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetSlowQuerySourcesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetSlowQuerySourcesRequest>(create);
  static GetSlowQuerySourcesRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);
}

/// GetSlowQuerySourcesResponse lists the sources.
class GetSlowQuerySourcesResponse extends $pb.GeneratedMessage {
  factory GetSlowQuerySourcesResponse({
    $core.Iterable<SlowQuerySource>? sources,
    MonitorError? error,
  }) {
    final result = create();
    if (sources != null) result.sources.addAll(sources);
    if (error != null) result.error = error;
    return result;
  }

  GetSlowQuerySourcesResponse._();

  factory GetSlowQuerySourcesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetSlowQuerySourcesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetSlowQuerySourcesResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<SlowQuerySource>(1, _omitFieldNames ? '' : 'sources',
        subBuilder: SlowQuerySource.create)
    ..aOM<MonitorError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: MonitorError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSlowQuerySourcesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSlowQuerySourcesResponse copyWith(
          void Function(GetSlowQuerySourcesResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetSlowQuerySourcesResponse))
          as GetSlowQuerySourcesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetSlowQuerySourcesResponse create() =>
      GetSlowQuerySourcesResponse._();
  @$core.override
  GetSlowQuerySourcesResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetSlowQuerySourcesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetSlowQuerySourcesResponse>(create);
  static GetSlowQuerySourcesResponse? _defaultInstance;

  /// Sources the engine has, available or not.
  @$pb.TagNumber(1)
  $pb.PbList<SlowQuerySource> get sources => $_getList(0);

  /// Set when the sources could not be checked.
  @$pb.TagNumber(2)
  MonitorError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(MonitorError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  MonitorError ensureError() => $_ensure(1);
}

/// SlowQuery is one statement shape and its timings. Figures a source does not
/// keep are unset.
class SlowQuery extends $pb.GeneratedMessage {
  factory SlowQuery({
    $core.String? fingerprint,
    $core.String? text,
    $core.String? sample,
    $fixnum.Int64? calls,
    $core.double? totalMs,
    $core.double? meanMs,
    $core.double? maxMs,
    $fixnum.Int64? rows,
    $core.String? database,
    $core.String? user,
    $fixnum.Int64? firstSeenUnixMs,
    $fixnum.Int64? lastSeenUnixMs,
    SlowQuerySourceKind? source,
    $core.String? collection,
    $core.Iterable<$1.StatEntry>? details,
  }) {
    final result = create();
    if (fingerprint != null) result.fingerprint = fingerprint;
    if (text != null) result.text = text;
    if (sample != null) result.sample = sample;
    if (calls != null) result.calls = calls;
    if (totalMs != null) result.totalMs = totalMs;
    if (meanMs != null) result.meanMs = meanMs;
    if (maxMs != null) result.maxMs = maxMs;
    if (rows != null) result.rows = rows;
    if (database != null) result.database = database;
    if (user != null) result.user = user;
    if (firstSeenUnixMs != null) result.firstSeenUnixMs = firstSeenUnixMs;
    if (lastSeenUnixMs != null) result.lastSeenUnixMs = lastSeenUnixMs;
    if (source != null) result.source = source;
    if (collection != null) result.collection = collection;
    if (details != null) result.details.addAll(details);
    return result;
  }

  SlowQuery._();

  factory SlowQuery.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SlowQuery.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SlowQuery',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'fingerprint')
    ..aOS(2, _omitFieldNames ? '' : 'text')
    ..aOS(3, _omitFieldNames ? '' : 'sample')
    ..a<$fixnum.Int64>(4, _omitFieldNames ? '' : 'calls', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aD(5, _omitFieldNames ? '' : 'totalMs')
    ..aD(6, _omitFieldNames ? '' : 'meanMs')
    ..aD(7, _omitFieldNames ? '' : 'maxMs')
    ..a<$fixnum.Int64>(8, _omitFieldNames ? '' : 'rows', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(9, _omitFieldNames ? '' : 'database')
    ..aOS(10, _omitFieldNames ? '' : 'user')
    ..aInt64(11, _omitFieldNames ? '' : 'firstSeenUnixMs')
    ..aInt64(12, _omitFieldNames ? '' : 'lastSeenUnixMs')
    ..aE<SlowQuerySourceKind>(13, _omitFieldNames ? '' : 'source',
        enumValues: SlowQuerySourceKind.values)
    ..aOS(14, _omitFieldNames ? '' : 'collection')
    ..pPM<$1.StatEntry>(15, _omitFieldNames ? '' : 'details',
        subBuilder: $1.StatEntry.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SlowQuery clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SlowQuery copyWith(void Function(SlowQuery) updates) =>
      super.copyWith((message) => updates(message as SlowQuery)) as SlowQuery;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SlowQuery create() => SlowQuery._();
  @$core.override
  SlowQuery createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SlowQuery getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SlowQuery>(create);
  static SlowQuery? _defaultInstance;

  /// Stable id of the normalised statement, such as a query id or digest.
  @$pb.TagNumber(1)
  $core.String get fingerprint => $_getSZ(0);
  @$pb.TagNumber(1)
  set fingerprint($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasFingerprint() => $_has(0);
  @$pb.TagNumber(1)
  void clearFingerprint() => $_clearField(1);

  /// Normalised text with literals replaced by placeholders. Shown, never
  /// logged.
  @$pb.TagNumber(2)
  $core.String get text => $_getSZ(1);
  @$pb.TagNumber(2)
  set text($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasText() => $_has(1);
  @$pb.TagNumber(2)
  void clearText() => $_clearField(2);

  /// One concrete statement, when the source keeps one. Shown, never logged.
  @$pb.TagNumber(3)
  $core.String get sample => $_getSZ(2);
  @$pb.TagNumber(3)
  set sample($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSample() => $_has(2);
  @$pb.TagNumber(3)
  void clearSample() => $_clearField(3);

  /// Number of calls.
  @$pb.TagNumber(4)
  $fixnum.Int64 get calls => $_getI64(3);
  @$pb.TagNumber(4)
  set calls($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCalls() => $_has(3);
  @$pb.TagNumber(4)
  void clearCalls() => $_clearField(4);

  /// Total time over all calls, milliseconds.
  @$pb.TagNumber(5)
  $core.double get totalMs => $_getN(4);
  @$pb.TagNumber(5)
  set totalMs($core.double value) => $_setDouble(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTotalMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearTotalMs() => $_clearField(5);

  /// Mean time per call, milliseconds.
  @$pb.TagNumber(6)
  $core.double get meanMs => $_getN(5);
  @$pb.TagNumber(6)
  set meanMs($core.double value) => $_setDouble(5, value);
  @$pb.TagNumber(6)
  $core.bool hasMeanMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearMeanMs() => $_clearField(6);

  /// Longest call, milliseconds.
  @$pb.TagNumber(7)
  $core.double get maxMs => $_getN(6);
  @$pb.TagNumber(7)
  set maxMs($core.double value) => $_setDouble(6, value);
  @$pb.TagNumber(7)
  $core.bool hasMaxMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearMaxMs() => $_clearField(7);

  /// Rows or documents returned or affected, over all calls.
  @$pb.TagNumber(8)
  $fixnum.Int64 get rows => $_getI64(7);
  @$pb.TagNumber(8)
  set rows($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasRows() => $_has(7);
  @$pb.TagNumber(8)
  void clearRows() => $_clearField(8);

  /// Database.
  @$pb.TagNumber(9)
  $core.String get database => $_getSZ(8);
  @$pb.TagNumber(9)
  set database($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasDatabase() => $_has(8);
  @$pb.TagNumber(9)
  void clearDatabase() => $_clearField(9);

  /// User.
  @$pb.TagNumber(10)
  $core.String get user => $_getSZ(9);
  @$pb.TagNumber(10)
  set user($core.String value) => $_setString(9, value);
  @$pb.TagNumber(10)
  $core.bool hasUser() => $_has(9);
  @$pb.TagNumber(10)
  void clearUser() => $_clearField(10);

  /// First seen, Unix milliseconds.
  @$pb.TagNumber(11)
  $fixnum.Int64 get firstSeenUnixMs => $_getI64(10);
  @$pb.TagNumber(11)
  set firstSeenUnixMs($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasFirstSeenUnixMs() => $_has(10);
  @$pb.TagNumber(11)
  void clearFirstSeenUnixMs() => $_clearField(11);

  /// Last seen, Unix milliseconds.
  @$pb.TagNumber(12)
  $fixnum.Int64 get lastSeenUnixMs => $_getI64(11);
  @$pb.TagNumber(12)
  set lastSeenUnixMs($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasLastSeenUnixMs() => $_has(11);
  @$pb.TagNumber(12)
  void clearLastSeenUnixMs() => $_clearField(12);

  /// Source it came from.
  @$pb.TagNumber(13)
  SlowQuerySourceKind get source => $_getN(12);
  @$pb.TagNumber(13)
  set source(SlowQuerySourceKind value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasSource() => $_has(12);
  @$pb.TagNumber(13)
  void clearSource() => $_clearField(13);

  /// For a Mongo source: the collection the operation ran on.
  @$pb.TagNumber(14)
  $core.String get collection => $_getSZ(13);
  @$pb.TagNumber(14)
  set collection($core.String value) => $_setString(13, value);
  @$pb.TagNumber(14)
  $core.bool hasCollection() => $_has(13);
  @$pb.TagNumber(14)
  void clearCollection() => $_clearField(14);

  /// Engine-specific figures.
  @$pb.TagNumber(15)
  $pb.PbList<$1.StatEntry> get details => $_getList(14);
}

/// ListSlowQueriesRequest selects slow queries.
class ListSlowQueriesRequest extends $pb.GeneratedMessage {
  factory ListSlowQueriesRequest({
    $core.String? sessionId,
    SlowQuerySort? sort,
    $core.int? limit,
    $core.String? database,
    $core.Iterable<SlowQuerySourceKind>? sources,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (sort != null) result.sort = sort;
    if (limit != null) result.limit = limit;
    if (database != null) result.database = database;
    if (sources != null) result.sources.addAll(sources);
    return result;
  }

  ListSlowQueriesRequest._();

  factory ListSlowQueriesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListSlowQueriesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSlowQueriesRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aE<SlowQuerySort>(2, _omitFieldNames ? '' : 'sort',
        enumValues: SlowQuerySort.values)
    ..aI(3, _omitFieldNames ? '' : 'limit', fieldType: $pb.PbFieldType.OU3)
    ..aOS(4, _omitFieldNames ? '' : 'database')
    ..pc<SlowQuerySourceKind>(
        5, _omitFieldNames ? '' : 'sources', $pb.PbFieldType.KE,
        valueOf: SlowQuerySourceKind.valueOf,
        enumValues: SlowQuerySourceKind.values,
        defaultEnumValue:
            SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_UNSPECIFIED)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSlowQueriesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSlowQueriesRequest copyWith(
          void Function(ListSlowQueriesRequest) updates) =>
      super.copyWith((message) => updates(message as ListSlowQueriesRequest))
          as ListSlowQueriesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListSlowQueriesRequest create() => ListSlowQueriesRequest._();
  @$core.override
  ListSlowQueriesRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListSlowQueriesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSlowQueriesRequest>(create);
  static ListSlowQueriesRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// Order; UNSPECIFIED means TOTAL_TIME.
  @$pb.TagNumber(2)
  SlowQuerySort get sort => $_getN(1);
  @$pb.TagNumber(2)
  set sort(SlowQuerySort value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSort() => $_has(1);
  @$pb.TagNumber(2)
  void clearSort() => $_clearField(2);

  /// Maximum rows; 0 means 50, values over 500 are lowered to 500.
  @$pb.TagNumber(3)
  $core.int get limit => $_getIZ(2);
  @$pb.TagNumber(3)
  set limit($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLimit() => $_has(2);
  @$pb.TagNumber(3)
  void clearLimit() => $_clearField(3);

  /// Only this database; empty means all.
  @$pb.TagNumber(4)
  $core.String get database => $_getSZ(3);
  @$pb.TagNumber(4)
  set database($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDatabase() => $_has(3);
  @$pb.TagNumber(4)
  void clearDatabase() => $_clearField(4);

  /// Only these sources; empty means every available one.
  @$pb.TagNumber(5)
  $pb.PbList<SlowQuerySourceKind> get sources => $_getList(4);
}

/// ListSlowQueriesResponse lists slow queries.
class ListSlowQueriesResponse extends $pb.GeneratedMessage {
  factory ListSlowQueriesResponse({
    $core.Iterable<SlowQuery>? queries,
    MonitorError? error,
  }) {
    final result = create();
    if (queries != null) result.queries.addAll(queries);
    if (error != null) result.error = error;
    return result;
  }

  ListSlowQueriesResponse._();

  factory ListSlowQueriesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListSlowQueriesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSlowQueriesResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<SlowQuery>(1, _omitFieldNames ? '' : 'queries',
        subBuilder: SlowQuery.create)
    ..aOM<MonitorError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: MonitorError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSlowQueriesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSlowQueriesResponse copyWith(
          void Function(ListSlowQueriesResponse) updates) =>
      super.copyWith((message) => updates(message as ListSlowQueriesResponse))
          as ListSlowQueriesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListSlowQueriesResponse create() => ListSlowQueriesResponse._();
  @$core.override
  ListSlowQueriesResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListSlowQueriesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSlowQueriesResponse>(create);
  static ListSlowQueriesResponse? _defaultInstance;

  /// Slow queries in the requested order.
  @$pb.TagNumber(1)
  $pb.PbList<SlowQuery> get queries => $_getList(0);

  /// Set when no source could be read.
  @$pb.TagNumber(2)
  MonitorError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(MonitorError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  MonitorError ensureError() => $_ensure(1);
}

/// TopologyMember is one server in a deployment. Figures the server does not
/// report are unset.
class TopologyMember extends $pb.GeneratedMessage {
  factory TopologyMember({
    $core.String? id,
    $core.String? address,
    TopologyRole? role,
    $core.String? state,
    $core.bool? healthy,
    $core.double? lagSeconds,
    $core.String? syncSource,
    $core.double? priority,
    $core.int? votes,
    $core.String? version,
    $fixnum.Int64? uptimeSeconds,
    $core.bool? isCurrent,
    $core.Iterable<$1.StatEntry>? details,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (address != null) result.address = address;
    if (role != null) result.role = role;
    if (state != null) result.state = state;
    if (healthy != null) result.healthy = healthy;
    if (lagSeconds != null) result.lagSeconds = lagSeconds;
    if (syncSource != null) result.syncSource = syncSource;
    if (priority != null) result.priority = priority;
    if (votes != null) result.votes = votes;
    if (version != null) result.version = version;
    if (uptimeSeconds != null) result.uptimeSeconds = uptimeSeconds;
    if (isCurrent != null) result.isCurrent = isCurrent;
    if (details != null) result.details.addAll(details);
    return result;
  }

  TopologyMember._();

  factory TopologyMember.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TopologyMember.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TopologyMember',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'address')
    ..aE<TopologyRole>(3, _omitFieldNames ? '' : 'role',
        enumValues: TopologyRole.values)
    ..aOS(4, _omitFieldNames ? '' : 'state')
    ..aOB(5, _omitFieldNames ? '' : 'healthy')
    ..aD(6, _omitFieldNames ? '' : 'lagSeconds')
    ..aOS(7, _omitFieldNames ? '' : 'syncSource')
    ..aD(8, _omitFieldNames ? '' : 'priority')
    ..aI(9, _omitFieldNames ? '' : 'votes', fieldType: $pb.PbFieldType.OU3)
    ..aOS(10, _omitFieldNames ? '' : 'version')
    ..a<$fixnum.Int64>(
        11, _omitFieldNames ? '' : 'uptimeSeconds', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(12, _omitFieldNames ? '' : 'isCurrent')
    ..pPM<$1.StatEntry>(13, _omitFieldNames ? '' : 'details',
        subBuilder: $1.StatEntry.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TopologyMember clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TopologyMember copyWith(void Function(TopologyMember) updates) =>
      super.copyWith((message) => updates(message as TopologyMember))
          as TopologyMember;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TopologyMember create() => TopologyMember._();
  @$core.override
  TopologyMember createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TopologyMember getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TopologyMember>(create);
  static TopologyMember? _defaultInstance;

  /// Id unique within the topology.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// host:port as the server advertises it.
  @$pb.TagNumber(2)
  $core.String get address => $_getSZ(1);
  @$pb.TagNumber(2)
  set address($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAddress() => $_has(1);
  @$pb.TagNumber(2)
  void clearAddress() => $_clearField(2);

  /// Role.
  @$pb.TagNumber(3)
  TopologyRole get role => $_getN(2);
  @$pb.TagNumber(3)
  set role(TopologyRole value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasRole() => $_has(2);
  @$pb.TagNumber(3)
  void clearRole() => $_clearField(3);

  /// State as the server names it, for example "SECONDARY", "RECOVERING" or
  /// "streaming".
  @$pb.TagNumber(4)
  $core.String get state => $_getSZ(3);
  @$pb.TagNumber(4)
  set state($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasState() => $_has(3);
  @$pb.TagNumber(4)
  void clearState() => $_clearField(4);

  /// The member is reachable and healthy.
  @$pb.TagNumber(5)
  $core.bool get healthy => $_getBF(4);
  @$pb.TagNumber(5)
  set healthy($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasHealthy() => $_has(4);
  @$pb.TagNumber(5)
  void clearHealthy() => $_clearField(5);

  /// Replication lag behind the primary, seconds.
  @$pb.TagNumber(6)
  $core.double get lagSeconds => $_getN(5);
  @$pb.TagNumber(6)
  set lagSeconds($core.double value) => $_setDouble(5, value);
  @$pb.TagNumber(6)
  $core.bool hasLagSeconds() => $_has(5);
  @$pb.TagNumber(6)
  void clearLagSeconds() => $_clearField(6);

  /// Address of the member it replicates from; empty if none.
  @$pb.TagNumber(7)
  $core.String get syncSource => $_getSZ(6);
  @$pb.TagNumber(7)
  set syncSource($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasSyncSource() => $_has(6);
  @$pb.TagNumber(7)
  void clearSyncSource() => $_clearField(7);

  /// Election priority (Mongo).
  @$pb.TagNumber(8)
  $core.double get priority => $_getN(7);
  @$pb.TagNumber(8)
  set priority($core.double value) => $_setDouble(7, value);
  @$pb.TagNumber(8)
  $core.bool hasPriority() => $_has(7);
  @$pb.TagNumber(8)
  void clearPriority() => $_clearField(8);

  /// Votes (Mongo).
  @$pb.TagNumber(9)
  $core.int get votes => $_getIZ(8);
  @$pb.TagNumber(9)
  set votes($core.int value) => $_setUnsignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasVotes() => $_has(8);
  @$pb.TagNumber(9)
  void clearVotes() => $_clearField(9);

  /// Server version.
  @$pb.TagNumber(10)
  $core.String get version => $_getSZ(9);
  @$pb.TagNumber(10)
  set version($core.String value) => $_setString(9, value);
  @$pb.TagNumber(10)
  $core.bool hasVersion() => $_has(9);
  @$pb.TagNumber(10)
  void clearVersion() => $_clearField(10);

  /// Uptime, seconds.
  @$pb.TagNumber(11)
  $fixnum.Int64 get uptimeSeconds => $_getI64(10);
  @$pb.TagNumber(11)
  set uptimeSeconds($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasUptimeSeconds() => $_has(10);
  @$pb.TagNumber(11)
  void clearUptimeSeconds() => $_clearField(11);

  /// The session talks to this member.
  @$pb.TagNumber(12)
  $core.bool get isCurrent => $_getBF(11);
  @$pb.TagNumber(12)
  set isCurrent($core.bool value) => $_setBool(11, value);
  @$pb.TagNumber(12)
  $core.bool hasIsCurrent() => $_has(11);
  @$pb.TagNumber(12)
  void clearIsCurrent() => $_clearField(12);

  /// Engine-specific figures, such as Redis slot ranges or chunk counts.
  @$pb.TagNumber(13)
  $pb.PbList<$1.StatEntry> get details => $_getList(12);
}

/// TopologyGroup is a set of members, such as one replica set or shard.
class TopologyGroup extends $pb.GeneratedMessage {
  factory TopologyGroup({
    $core.String? name,
    TopologyGroupKind? kind,
    $core.Iterable<TopologyMember>? members,
    $core.Iterable<$1.StatEntry>? details,
  }) {
    final result = create();
    if (name != null) result.name = name;
    if (kind != null) result.kind = kind;
    if (members != null) result.members.addAll(members);
    if (details != null) result.details.addAll(details);
    return result;
  }

  TopologyGroup._();

  factory TopologyGroup.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TopologyGroup.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TopologyGroup',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aE<TopologyGroupKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: TopologyGroupKind.values)
    ..pPM<TopologyMember>(3, _omitFieldNames ? '' : 'members',
        subBuilder: TopologyMember.create)
    ..pPM<$1.StatEntry>(4, _omitFieldNames ? '' : 'details',
        subBuilder: $1.StatEntry.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TopologyGroup clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TopologyGroup copyWith(void Function(TopologyGroup) updates) =>
      super.copyWith((message) => updates(message as TopologyGroup))
          as TopologyGroup;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TopologyGroup create() => TopologyGroup._();
  @$core.override
  TopologyGroup createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TopologyGroup getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TopologyGroup>(create);
  static TopologyGroup? _defaultInstance;

  /// Name, for example the replica set or shard name.
  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  /// What the group is.
  @$pb.TagNumber(2)
  TopologyGroupKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(TopologyGroupKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  /// Members in the server's order.
  @$pb.TagNumber(3)
  $pb.PbList<TopologyMember> get members => $_getList(2);

  /// Engine-specific figures for the group, such as a shard's chunk count.
  @$pb.TagNumber(4)
  $pb.PbList<$1.StatEntry> get details => $_getList(3);
}

/// Topology is a deployment's layout.
class Topology extends $pb.GeneratedMessage {
  factory Topology({
    TopologyKind? kind,
    $core.Iterable<TopologyGroup>? groups,
    $core.String? currentMemberId,
    $core.String? readPreference,
    $core.Iterable<$1.StatEntry>? details,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (groups != null) result.groups.addAll(groups);
    if (currentMemberId != null) result.currentMemberId = currentMemberId;
    if (readPreference != null) result.readPreference = readPreference;
    if (details != null) result.details.addAll(details);
    return result;
  }

  Topology._();

  factory Topology.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Topology.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Topology',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<TopologyKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: TopologyKind.values)
    ..pPM<TopologyGroup>(2, _omitFieldNames ? '' : 'groups',
        subBuilder: TopologyGroup.create)
    ..aOS(3, _omitFieldNames ? '' : 'currentMemberId')
    ..aOS(4, _omitFieldNames ? '' : 'readPreference')
    ..pPM<$1.StatEntry>(5, _omitFieldNames ? '' : 'details',
        subBuilder: $1.StatEntry.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Topology clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Topology copyWith(void Function(Topology) updates) =>
      super.copyWith((message) => updates(message as Topology)) as Topology;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Topology create() => Topology._();
  @$core.override
  Topology createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Topology getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Topology>(create);
  static Topology? _defaultInstance;

  /// Shape of the deployment.
  @$pb.TagNumber(1)
  TopologyKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(TopologyKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Groups of members.
  @$pb.TagNumber(2)
  $pb.PbList<TopologyGroup> get groups => $_getList(1);

  /// Id of the member the session talks to; empty if unknown.
  @$pb.TagNumber(3)
  $core.String get currentMemberId => $_getSZ(2);
  @$pb.TagNumber(3)
  set currentMemberId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCurrentMemberId() => $_has(2);
  @$pb.TagNumber(3)
  void clearCurrentMemberId() => $_clearField(3);

  /// Read preference of the connection, for example "secondaryPreferred";
  /// empty where the engine has none.
  @$pb.TagNumber(4)
  $core.String get readPreference => $_getSZ(3);
  @$pb.TagNumber(4)
  set readPreference($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasReadPreference() => $_has(3);
  @$pb.TagNumber(4)
  void clearReadPreference() => $_clearField(4);

  /// Engine-specific figures, such as the balancer state.
  @$pb.TagNumber(5)
  $pb.PbList<$1.StatEntry> get details => $_getList(4);
}

/// GetTopologyRequest names the session.
class GetTopologyRequest extends $pb.GeneratedMessage {
  factory GetTopologyRequest({
    $core.String? sessionId,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    return result;
  }

  GetTopologyRequest._();

  factory GetTopologyRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetTopologyRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetTopologyRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTopologyRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTopologyRequest copyWith(void Function(GetTopologyRequest) updates) =>
      super.copyWith((message) => updates(message as GetTopologyRequest))
          as GetTopologyRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetTopologyRequest create() => GetTopologyRequest._();
  @$core.override
  GetTopologyRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetTopologyRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetTopologyRequest>(create);
  static GetTopologyRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);
}

/// GetTopologyResponse carries the topology or an error.
class GetTopologyResponse extends $pb.GeneratedMessage {
  factory GetTopologyResponse({
    Topology? topology,
    MonitorError? error,
  }) {
    final result = create();
    if (topology != null) result.topology = topology;
    if (error != null) result.error = error;
    return result;
  }

  GetTopologyResponse._();

  factory GetTopologyResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetTopologyResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetTopologyResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Topology>(1, _omitFieldNames ? '' : 'topology',
        subBuilder: Topology.create)
    ..aOM<MonitorError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: MonitorError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTopologyResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetTopologyResponse copyWith(void Function(GetTopologyResponse) updates) =>
      super.copyWith((message) => updates(message as GetTopologyResponse))
          as GetTopologyResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetTopologyResponse create() => GetTopologyResponse._();
  @$core.override
  GetTopologyResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetTopologyResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetTopologyResponse>(create);
  static GetTopologyResponse? _defaultInstance;

  /// Topology; unset when error is set.
  @$pb.TagNumber(1)
  Topology get topology => $_getN(0);
  @$pb.TagNumber(1)
  set topology(Topology value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTopology() => $_has(0);
  @$pb.TagNumber(1)
  void clearTopology() => $_clearField(1);
  @$pb.TagNumber(1)
  Topology ensureTopology() => $_ensure(0);

  /// Why the topology could not be read.
  @$pb.TagNumber(2)
  MonitorError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(MonitorError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  MonitorError ensureError() => $_ensure(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
