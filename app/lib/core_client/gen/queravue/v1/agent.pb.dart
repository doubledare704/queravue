// This is a generated file - do not edit.
//
// Generated from queravue/v1/agent.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $1;

import 'agent.pbenum.dart';
import 'core.pbenum.dart' as $2;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'agent.pbenum.dart';

/// GetAgentStatusRequest has no fields.
class GetAgentStatusRequest extends $pb.GeneratedMessage {
  factory GetAgentStatusRequest() => create();

  GetAgentStatusRequest._();

  factory GetAgentStatusRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetAgentStatusRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetAgentStatusRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAgentStatusRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAgentStatusRequest copyWith(
          void Function(GetAgentStatusRequest) updates) =>
      super.copyWith((message) => updates(message as GetAgentStatusRequest))
          as GetAgentStatusRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetAgentStatusRequest create() => GetAgentStatusRequest._();
  @$core.override
  GetAgentStatusRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetAgentStatusRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetAgentStatusRequest>(create);
  static GetAgentStatusRequest? _defaultInstance;
}

/// GetAgentStatusResponse describes the core process.
class GetAgentStatusResponse extends $pb.GeneratedMessage {
  factory GetAgentStatusResponse({
    $2.RunMode? runMode,
    $core.int? pid,
    $1.Timestamp? startedAt,
    $core.String? coreVersion,
    $core.int? protocolVersion,
    $core.String? instanceId,
    ServiceManagerState? serviceManagerState,
    $core.bool? schedulerRunning,
    $core.int? activeRuns,
    $1.Timestamp? nextFireAt,
  }) {
    final result = create();
    if (runMode != null) result.runMode = runMode;
    if (pid != null) result.pid = pid;
    if (startedAt != null) result.startedAt = startedAt;
    if (coreVersion != null) result.coreVersion = coreVersion;
    if (protocolVersion != null) result.protocolVersion = protocolVersion;
    if (instanceId != null) result.instanceId = instanceId;
    if (serviceManagerState != null)
      result.serviceManagerState = serviceManagerState;
    if (schedulerRunning != null) result.schedulerRunning = schedulerRunning;
    if (activeRuns != null) result.activeRuns = activeRuns;
    if (nextFireAt != null) result.nextFireAt = nextFireAt;
    return result;
  }

  GetAgentStatusResponse._();

  factory GetAgentStatusResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetAgentStatusResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetAgentStatusResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<$2.RunMode>(1, _omitFieldNames ? '' : 'runMode',
        enumValues: $2.RunMode.values)
    ..aI(2, _omitFieldNames ? '' : 'pid', fieldType: $pb.PbFieldType.OU3)
    ..aOM<$1.Timestamp>(3, _omitFieldNames ? '' : 'startedAt',
        subBuilder: $1.Timestamp.create)
    ..aOS(4, _omitFieldNames ? '' : 'coreVersion')
    ..aI(5, _omitFieldNames ? '' : 'protocolVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..aOS(6, _omitFieldNames ? '' : 'instanceId')
    ..aE<ServiceManagerState>(7, _omitFieldNames ? '' : 'serviceManagerState',
        enumValues: ServiceManagerState.values)
    ..aOB(8, _omitFieldNames ? '' : 'schedulerRunning')
    ..aI(9, _omitFieldNames ? '' : 'activeRuns', fieldType: $pb.PbFieldType.OU3)
    ..aOM<$1.Timestamp>(10, _omitFieldNames ? '' : 'nextFireAt',
        subBuilder: $1.Timestamp.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAgentStatusResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAgentStatusResponse copyWith(
          void Function(GetAgentStatusResponse) updates) =>
      super.copyWith((message) => updates(message as GetAgentStatusResponse))
          as GetAgentStatusResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetAgentStatusResponse create() => GetAgentStatusResponse._();
  @$core.override
  GetAgentStatusResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetAgentStatusResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetAgentStatusResponse>(create);
  static GetAgentStatusResponse? _defaultInstance;

  /// How this core was started.
  @$pb.TagNumber(1)
  $2.RunMode get runMode => $_getN(0);
  @$pb.TagNumber(1)
  set runMode($2.RunMode value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRunMode() => $_has(0);
  @$pb.TagNumber(1)
  void clearRunMode() => $_clearField(1);

  /// Process id.
  @$pb.TagNumber(2)
  $core.int get pid => $_getIZ(1);
  @$pb.TagNumber(2)
  set pid($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPid() => $_has(1);
  @$pb.TagNumber(2)
  void clearPid() => $_clearField(2);

  /// Process start time.
  @$pb.TagNumber(3)
  $1.Timestamp get startedAt => $_getN(2);
  @$pb.TagNumber(3)
  set startedAt($1.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasStartedAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearStartedAt() => $_clearField(3);
  @$pb.TagNumber(3)
  $1.Timestamp ensureStartedAt() => $_ensure(2);

  /// Core build version.
  @$pb.TagNumber(4)
  $core.String get coreVersion => $_getSZ(3);
  @$pb.TagNumber(4)
  set coreVersion($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCoreVersion() => $_has(3);
  @$pb.TagNumber(4)
  void clearCoreVersion() => $_clearField(4);

  /// Contract revision.
  @$pb.TagNumber(5)
  $core.int get protocolVersion => $_getIZ(4);
  @$pb.TagNumber(5)
  set protocolVersion($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasProtocolVersion() => $_has(4);
  @$pb.TagNumber(5)
  void clearProtocolVersion() => $_clearField(5);

  /// Random id of this core process, as in Hello.
  @$pb.TagNumber(6)
  $core.String get instanceId => $_getSZ(5);
  @$pb.TagNumber(6)
  set instanceId($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasInstanceId() => $_has(5);
  @$pb.TagNumber(6)
  void clearInstanceId() => $_clearField(6);

  /// Registration with the OS service manager.
  @$pb.TagNumber(7)
  ServiceManagerState get serviceManagerState => $_getN(6);
  @$pb.TagNumber(7)
  set serviceManagerState(ServiceManagerState value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasServiceManagerState() => $_has(6);
  @$pb.TagNumber(7)
  void clearServiceManagerState() => $_clearField(7);

  /// The scheduler is running.
  @$pb.TagNumber(8)
  $core.bool get schedulerRunning => $_getBF(7);
  @$pb.TagNumber(8)
  set schedulerRunning($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasSchedulerRunning() => $_has(7);
  @$pb.TagNumber(8)
  void clearSchedulerRunning() => $_clearField(8);

  /// Queued and running runs.
  @$pb.TagNumber(9)
  $core.int get activeRuns => $_getIZ(8);
  @$pb.TagNumber(9)
  set activeRuns($core.int value) => $_setUnsignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasActiveRuns() => $_has(8);
  @$pb.TagNumber(9)
  void clearActiveRuns() => $_clearField(9);

  /// Next scheduled fire; unset when none.
  @$pb.TagNumber(10)
  $1.Timestamp get nextFireAt => $_getN(9);
  @$pb.TagNumber(10)
  set nextFireAt($1.Timestamp value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasNextFireAt() => $_has(9);
  @$pb.TagNumber(10)
  void clearNextFireAt() => $_clearField(10);
  @$pb.TagNumber(10)
  $1.Timestamp ensureNextFireAt() => $_ensure(9);
}

/// StopAgentRequest asks the core to stop.
class StopAgentRequest extends $pb.GeneratedMessage {
  factory StopAgentRequest({
    $core.bool? drain,
    $core.int? waitSeconds,
  }) {
    final result = create();
    if (drain != null) result.drain = drain;
    if (waitSeconds != null) result.waitSeconds = waitSeconds;
    return result;
  }

  StopAgentRequest._();

  factory StopAgentRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StopAgentRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StopAgentRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'drain')
    ..aI(2, _omitFieldNames ? '' : 'waitSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StopAgentRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StopAgentRequest copyWith(void Function(StopAgentRequest) updates) =>
      super.copyWith((message) => updates(message as StopAgentRequest))
          as StopAgentRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StopAgentRequest create() => StopAgentRequest._();
  @$core.override
  StopAgentRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StopAgentRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StopAgentRequest>(create);
  static StopAgentRequest? _defaultInstance;

  /// Let running jobs finish first.
  @$pb.TagNumber(1)
  $core.bool get drain => $_getBF(0);
  @$pb.TagNumber(1)
  set drain($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDrain() => $_has(0);
  @$pb.TagNumber(1)
  void clearDrain() => $_clearField(1);

  /// Longest drain in seconds; 0 means 60.
  @$pb.TagNumber(2)
  $core.int get waitSeconds => $_getIZ(1);
  @$pb.TagNumber(2)
  set waitSeconds($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasWaitSeconds() => $_has(1);
  @$pb.TagNumber(2)
  void clearWaitSeconds() => $_clearField(2);
}

/// StopAgentResponse acknowledges the request; the process then exits.
class StopAgentResponse extends $pb.GeneratedMessage {
  factory StopAgentResponse({
    $core.int? activeRuns,
  }) {
    final result = create();
    if (activeRuns != null) result.activeRuns = activeRuns;
    return result;
  }

  StopAgentResponse._();

  factory StopAgentResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StopAgentResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StopAgentResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'activeRuns', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StopAgentResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StopAgentResponse copyWith(void Function(StopAgentResponse) updates) =>
      super.copyWith((message) => updates(message as StopAgentResponse))
          as StopAgentResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StopAgentResponse create() => StopAgentResponse._();
  @$core.override
  StopAgentResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StopAgentResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StopAgentResponse>(create);
  static StopAgentResponse? _defaultInstance;

  /// Runs still active when the answer was sent.
  @$pb.TagNumber(1)
  $core.int get activeRuns => $_getIZ(0);
  @$pb.TagNumber(1)
  set activeRuns($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasActiveRuns() => $_has(0);
  @$pb.TagNumber(1)
  void clearActiveRuns() => $_clearField(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
