// This is a generated file - do not edit.
//
// Generated from queravue/v1/mcp.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/duration.pb.dart'
    as $2;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $1;

import 'mcp.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'mcp.pbenum.dart';

/// SessionRequest is one JSON-RPC 2.0 message from the client, as UTF-8 JSON.
class SessionRequest extends $pb.GeneratedMessage {
  factory SessionRequest({
    $core.List<$core.int>? jsonRpc,
  }) {
    final result = create();
    if (jsonRpc != null) result.jsonRpc = jsonRpc;
    return result;
  }

  SessionRequest._();

  factory SessionRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SessionRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SessionRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'jsonRpc', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SessionRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SessionRequest copyWith(void Function(SessionRequest) updates) =>
      super.copyWith((message) => updates(message as SessionRequest))
          as SessionRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SessionRequest create() => SessionRequest._();
  @$core.override
  SessionRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SessionRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SessionRequest>(create);
  static SessionRequest? _defaultInstance;

  /// Raw JSON-RPC message.
  @$pb.TagNumber(1)
  $core.List<$core.int> get jsonRpc => $_getN(0);
  @$pb.TagNumber(1)
  set jsonRpc($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasJsonRpc() => $_has(0);
  @$pb.TagNumber(1)
  void clearJsonRpc() => $_clearField(1);
}

/// SessionResponse is one JSON-RPC 2.0 message to the client, as UTF-8 JSON.
class SessionResponse extends $pb.GeneratedMessage {
  factory SessionResponse({
    $core.List<$core.int>? jsonRpc,
  }) {
    final result = create();
    if (jsonRpc != null) result.jsonRpc = jsonRpc;
    return result;
  }

  SessionResponse._();

  factory SessionResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SessionResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SessionResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'jsonRpc', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SessionResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SessionResponse copyWith(void Function(SessionResponse) updates) =>
      super.copyWith((message) => updates(message as SessionResponse))
          as SessionResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SessionResponse create() => SessionResponse._();
  @$core.override
  SessionResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SessionResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SessionResponse>(create);
  static SessionResponse? _defaultInstance;

  /// Raw JSON-RPC message.
  @$pb.TagNumber(1)
  $core.List<$core.int> get jsonRpc => $_getN(0);
  @$pb.TagNumber(1)
  set jsonRpc($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasJsonRpc() => $_has(0);
  @$pb.TagNumber(1)
  void clearJsonRpc() => $_clearField(1);
}

/// WatchApprovalsRequest has no fields.
class WatchApprovalsRequest extends $pb.GeneratedMessage {
  factory WatchApprovalsRequest() => create();

  WatchApprovalsRequest._();

  factory WatchApprovalsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory WatchApprovalsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'WatchApprovalsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchApprovalsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchApprovalsRequest copyWith(
          void Function(WatchApprovalsRequest) updates) =>
      super.copyWith((message) => updates(message as WatchApprovalsRequest))
          as WatchApprovalsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static WatchApprovalsRequest create() => WatchApprovalsRequest._();
  @$core.override
  WatchApprovalsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static WatchApprovalsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<WatchApprovalsRequest>(create);
  static WatchApprovalsRequest? _defaultInstance;
}

/// McpApproval is a write waiting for a person's decision.
class McpApproval extends $pb.GeneratedMessage {
  factory McpApproval({
    $core.String? id,
    $core.String? clientName,
    $core.String? connectionId,
    $core.String? connectionName,
    $core.String? statement,
    $core.String? classification,
    $1.Timestamp? createdAt,
    $1.Timestamp? expiresAt,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (clientName != null) result.clientName = clientName;
    if (connectionId != null) result.connectionId = connectionId;
    if (connectionName != null) result.connectionName = connectionName;
    if (statement != null) result.statement = statement;
    if (classification != null) result.classification = classification;
    if (createdAt != null) result.createdAt = createdAt;
    if (expiresAt != null) result.expiresAt = expiresAt;
    return result;
  }

  McpApproval._();

  factory McpApproval.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory McpApproval.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'McpApproval',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'clientName')
    ..aOS(3, _omitFieldNames ? '' : 'connectionId')
    ..aOS(4, _omitFieldNames ? '' : 'connectionName')
    ..aOS(5, _omitFieldNames ? '' : 'statement')
    ..aOS(6, _omitFieldNames ? '' : 'classification')
    ..aOM<$1.Timestamp>(7, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $1.Timestamp.create)
    ..aOM<$1.Timestamp>(8, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $1.Timestamp.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpApproval clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpApproval copyWith(void Function(McpApproval) updates) =>
      super.copyWith((message) => updates(message as McpApproval))
          as McpApproval;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static McpApproval create() => McpApproval._();
  @$core.override
  McpApproval createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static McpApproval getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<McpApproval>(create);
  static McpApproval? _defaultInstance;

  /// Core-assigned approval id.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// MCP client name: request _meta clientInfo, else initialize clientInfo.
  @$pb.TagNumber(2)
  $core.String get clientName => $_getSZ(1);
  @$pb.TagNumber(2)
  set clientName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasClientName() => $_has(1);
  @$pb.TagNumber(2)
  void clearClientName() => $_clearField(2);

  /// Connection the statement targets.
  @$pb.TagNumber(3)
  $core.String get connectionId => $_getSZ(2);
  @$pb.TagNumber(3)
  set connectionId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasConnectionId() => $_has(2);
  @$pb.TagNumber(3)
  void clearConnectionId() => $_clearField(3);

  /// Connection display name.
  @$pb.TagNumber(4)
  $core.String get connectionName => $_getSZ(3);
  @$pb.TagNumber(4)
  set connectionName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasConnectionName() => $_has(3);
  @$pb.TagNumber(4)
  void clearConnectionName() => $_clearField(4);

  /// Full statement text, exactly as it would run.
  @$pb.TagNumber(5)
  $core.String get statement => $_getSZ(4);
  @$pb.TagNumber(5)
  set statement($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasStatement() => $_has(4);
  @$pb.TagNumber(5)
  void clearStatement() => $_clearField(5);

  /// Classification of the statement, e.g. "write", "ddl".
  @$pb.TagNumber(6)
  $core.String get classification => $_getSZ(5);
  @$pb.TagNumber(6)
  set classification($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasClassification() => $_has(5);
  @$pb.TagNumber(6)
  void clearClassification() => $_clearField(6);

  /// When the approval was queued.
  @$pb.TagNumber(7)
  $1.Timestamp get createdAt => $_getN(6);
  @$pb.TagNumber(7)
  set createdAt($1.Timestamp value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasCreatedAt() => $_has(6);
  @$pb.TagNumber(7)
  void clearCreatedAt() => $_clearField(7);
  @$pb.TagNumber(7)
  $1.Timestamp ensureCreatedAt() => $_ensure(6);

  /// When it is refused as timed out.
  @$pb.TagNumber(8)
  $1.Timestamp get expiresAt => $_getN(7);
  @$pb.TagNumber(8)
  set expiresAt($1.Timestamp value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasExpiresAt() => $_has(7);
  @$pb.TagNumber(8)
  void clearExpiresAt() => $_clearField(8);
  @$pb.TagNumber(8)
  $1.Timestamp ensureExpiresAt() => $_ensure(7);
}

/// ApprovalResolved tells watchers that a pending approval ended.
class ApprovalResolved extends $pb.GeneratedMessage {
  factory ApprovalResolved({
    $core.String? id,
    ApprovalOutcome? outcome,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (outcome != null) result.outcome = outcome;
    return result;
  }

  ApprovalResolved._();

  factory ApprovalResolved.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ApprovalResolved.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApprovalResolved',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aE<ApprovalOutcome>(2, _omitFieldNames ? '' : 'outcome',
        enumValues: ApprovalOutcome.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApprovalResolved clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApprovalResolved copyWith(void Function(ApprovalResolved) updates) =>
      super.copyWith((message) => updates(message as ApprovalResolved))
          as ApprovalResolved;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ApprovalResolved create() => ApprovalResolved._();
  @$core.override
  ApprovalResolved createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ApprovalResolved getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApprovalResolved>(create);
  static ApprovalResolved? _defaultInstance;

  /// Approval id.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// How it ended.
  @$pb.TagNumber(2)
  ApprovalOutcome get outcome => $_getN(1);
  @$pb.TagNumber(2)
  set outcome(ApprovalOutcome value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasOutcome() => $_has(1);
  @$pb.TagNumber(2)
  void clearOutcome() => $_clearField(2);
}

enum WatchApprovalsResponse_Event { pending, resolved, notSet }

/// WatchApprovalsResponse is one approval event. On attach, every approval
/// still pending is sent first.
class WatchApprovalsResponse extends $pb.GeneratedMessage {
  factory WatchApprovalsResponse({
    McpApproval? pending,
    ApprovalResolved? resolved,
  }) {
    final result = create();
    if (pending != null) result.pending = pending;
    if (resolved != null) result.resolved = resolved;
    return result;
  }

  WatchApprovalsResponse._();

  factory WatchApprovalsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory WatchApprovalsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, WatchApprovalsResponse_Event>
      _WatchApprovalsResponse_EventByTag = {
    1: WatchApprovalsResponse_Event.pending,
    2: WatchApprovalsResponse_Event.resolved,
    0: WatchApprovalsResponse_Event.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'WatchApprovalsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2])
    ..aOM<McpApproval>(1, _omitFieldNames ? '' : 'pending',
        subBuilder: McpApproval.create)
    ..aOM<ApprovalResolved>(2, _omitFieldNames ? '' : 'resolved',
        subBuilder: ApprovalResolved.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchApprovalsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  WatchApprovalsResponse copyWith(
          void Function(WatchApprovalsResponse) updates) =>
      super.copyWith((message) => updates(message as WatchApprovalsResponse))
          as WatchApprovalsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static WatchApprovalsResponse create() => WatchApprovalsResponse._();
  @$core.override
  WatchApprovalsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static WatchApprovalsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<WatchApprovalsResponse>(create);
  static WatchApprovalsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  WatchApprovalsResponse_Event whichEvent() =>
      _WatchApprovalsResponse_EventByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearEvent() => $_clearField($_whichOneof(0));

  /// A new write waits for a decision.
  @$pb.TagNumber(1)
  McpApproval get pending => $_getN(0);
  @$pb.TagNumber(1)
  set pending(McpApproval value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPending() => $_has(0);
  @$pb.TagNumber(1)
  void clearPending() => $_clearField(1);
  @$pb.TagNumber(1)
  McpApproval ensurePending() => $_ensure(0);

  /// A pending approval ended.
  @$pb.TagNumber(2)
  ApprovalResolved get resolved => $_getN(1);
  @$pb.TagNumber(2)
  set resolved(ApprovalResolved value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasResolved() => $_has(1);
  @$pb.TagNumber(2)
  void clearResolved() => $_clearField(2);
  @$pb.TagNumber(2)
  ApprovalResolved ensureResolved() => $_ensure(1);
}

/// DecideApprovalRequest answers one pending approval.
class DecideApprovalRequest extends $pb.GeneratedMessage {
  factory DecideApprovalRequest({
    $core.String? id,
    ApprovalDecision? decision,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (decision != null) result.decision = decision;
    return result;
  }

  DecideApprovalRequest._();

  factory DecideApprovalRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DecideApprovalRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DecideApprovalRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aE<ApprovalDecision>(2, _omitFieldNames ? '' : 'decision',
        enumValues: ApprovalDecision.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DecideApprovalRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DecideApprovalRequest copyWith(
          void Function(DecideApprovalRequest) updates) =>
      super.copyWith((message) => updates(message as DecideApprovalRequest))
          as DecideApprovalRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DecideApprovalRequest create() => DecideApprovalRequest._();
  @$core.override
  DecideApprovalRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DecideApprovalRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DecideApprovalRequest>(create);
  static DecideApprovalRequest? _defaultInstance;

  /// Approval id.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// The answer.
  @$pb.TagNumber(2)
  ApprovalDecision get decision => $_getN(1);
  @$pb.TagNumber(2)
  set decision(ApprovalDecision value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasDecision() => $_has(1);
  @$pb.TagNumber(2)
  void clearDecision() => $_clearField(2);
}

/// DecideApprovalResponse reports whether the decision applied.
class DecideApprovalResponse extends $pb.GeneratedMessage {
  factory DecideApprovalResponse({
    $core.bool? applied,
  }) {
    final result = create();
    if (applied != null) result.applied = applied;
    return result;
  }

  DecideApprovalResponse._();

  factory DecideApprovalResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DecideApprovalResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DecideApprovalResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'applied')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DecideApprovalResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DecideApprovalResponse copyWith(
          void Function(DecideApprovalResponse) updates) =>
      super.copyWith((message) => updates(message as DecideApprovalResponse))
          as DecideApprovalResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DecideApprovalResponse create() => DecideApprovalResponse._();
  @$core.override
  DecideApprovalResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DecideApprovalResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DecideApprovalResponse>(create);
  static DecideApprovalResponse? _defaultInstance;

  /// False when the approval had already ended or never existed.
  @$pb.TagNumber(1)
  $core.bool get applied => $_getBF(0);
  @$pb.TagNumber(1)
  set applied($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasApplied() => $_has(0);
  @$pb.TagNumber(1)
  void clearApplied() => $_clearField(1);
}

/// ListAuditRequest filters and pages the audit log.
class ListAuditRequest extends $pb.GeneratedMessage {
  factory ListAuditRequest({
    $core.String? connectionId,
    $core.int? limit,
    $core.String? pageToken,
  }) {
    final result = create();
    if (connectionId != null) result.connectionId = connectionId;
    if (limit != null) result.limit = limit;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListAuditRequest._();

  factory ListAuditRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListAuditRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListAuditRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'connectionId')
    ..aI(2, _omitFieldNames ? '' : 'limit', fieldType: $pb.PbFieldType.OU3)
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListAuditRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListAuditRequest copyWith(void Function(ListAuditRequest) updates) =>
      super.copyWith((message) => updates(message as ListAuditRequest))
          as ListAuditRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListAuditRequest create() => ListAuditRequest._();
  @$core.override
  ListAuditRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListAuditRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListAuditRequest>(create);
  static ListAuditRequest? _defaultInstance;

  /// Optional connection id filter; empty matches all.
  @$pb.TagNumber(1)
  $core.String get connectionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set connectionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConnectionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearConnectionId() => $_clearField(1);

  /// Maximum entries to return (default 100, capped at 1,000).
  @$pb.TagNumber(2)
  $core.int get limit => $_getIZ(1);
  @$pb.TagNumber(2)
  set limit($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLimit() => $_has(1);
  @$pb.TagNumber(2)
  void clearLimit() => $_clearField(2);

  /// Token from a previous response; empty starts at the newest entry.
  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);
}

/// McpAuditEntry is one audited tool call. It never holds statement text or
/// values.
class McpAuditEntry extends $pb.GeneratedMessage {
  factory McpAuditEntry({
    $1.Timestamp? time,
    $core.String? clientName,
    $core.String? tool,
    $core.String? connectionId,
    $core.String? classification,
    McpErrorKind? errorKind,
    $fixnum.Int64? rows,
    $2.Duration? duration,
    $core.String? statementFingerprint,
  }) {
    final result = create();
    if (time != null) result.time = time;
    if (clientName != null) result.clientName = clientName;
    if (tool != null) result.tool = tool;
    if (connectionId != null) result.connectionId = connectionId;
    if (classification != null) result.classification = classification;
    if (errorKind != null) result.errorKind = errorKind;
    if (rows != null) result.rows = rows;
    if (duration != null) result.duration = duration;
    if (statementFingerprint != null)
      result.statementFingerprint = statementFingerprint;
    return result;
  }

  McpAuditEntry._();

  factory McpAuditEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory McpAuditEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'McpAuditEntry',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<$1.Timestamp>(1, _omitFieldNames ? '' : 'time',
        subBuilder: $1.Timestamp.create)
    ..aOS(2, _omitFieldNames ? '' : 'clientName')
    ..aOS(3, _omitFieldNames ? '' : 'tool')
    ..aOS(4, _omitFieldNames ? '' : 'connectionId')
    ..aOS(5, _omitFieldNames ? '' : 'classification')
    ..aE<McpErrorKind>(6, _omitFieldNames ? '' : 'errorKind',
        enumValues: McpErrorKind.values)
    ..a<$fixnum.Int64>(7, _omitFieldNames ? '' : 'rows', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<$2.Duration>(8, _omitFieldNames ? '' : 'duration',
        subBuilder: $2.Duration.create)
    ..aOS(9, _omitFieldNames ? '' : 'statementFingerprint')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpAuditEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpAuditEntry copyWith(void Function(McpAuditEntry) updates) =>
      super.copyWith((message) => updates(message as McpAuditEntry))
          as McpAuditEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static McpAuditEntry create() => McpAuditEntry._();
  @$core.override
  McpAuditEntry createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static McpAuditEntry getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<McpAuditEntry>(create);
  static McpAuditEntry? _defaultInstance;

  /// When the call finished.
  @$pb.TagNumber(1)
  $1.Timestamp get time => $_getN(0);
  @$pb.TagNumber(1)
  set time($1.Timestamp value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTime() => $_has(0);
  @$pb.TagNumber(1)
  void clearTime() => $_clearField(1);
  @$pb.TagNumber(1)
  $1.Timestamp ensureTime() => $_ensure(0);

  /// MCP client name: request _meta clientInfo, else initialize clientInfo.
  @$pb.TagNumber(2)
  $core.String get clientName => $_getSZ(1);
  @$pb.TagNumber(2)
  set clientName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasClientName() => $_has(1);
  @$pb.TagNumber(2)
  void clearClientName() => $_clearField(2);

  /// Tool name, e.g. "run_query".
  @$pb.TagNumber(3)
  $core.String get tool => $_getSZ(2);
  @$pb.TagNumber(3)
  set tool($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTool() => $_has(2);
  @$pb.TagNumber(3)
  void clearTool() => $_clearField(3);

  /// Connection the call named. Empty for list_connections.
  @$pb.TagNumber(4)
  $core.String get connectionId => $_getSZ(3);
  @$pb.TagNumber(4)
  set connectionId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasConnectionId() => $_has(3);
  @$pb.TagNumber(4)
  void clearConnectionId() => $_clearField(4);

  /// Statement classification, e.g. "read", "write". Empty when none.
  @$pb.TagNumber(5)
  $core.String get classification => $_getSZ(4);
  @$pb.TagNumber(5)
  set classification($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasClassification() => $_has(4);
  @$pb.TagNumber(5)
  void clearClassification() => $_clearField(5);

  /// Unset for a successful call; the refusal or failure class otherwise.
  @$pb.TagNumber(6)
  McpErrorKind get errorKind => $_getN(5);
  @$pb.TagNumber(6)
  set errorKind(McpErrorKind value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasErrorKind() => $_has(5);
  @$pb.TagNumber(6)
  void clearErrorKind() => $_clearField(6);

  /// Rows returned or affected.
  @$pb.TagNumber(7)
  $fixnum.Int64 get rows => $_getI64(6);
  @$pb.TagNumber(7)
  set rows($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasRows() => $_has(6);
  @$pb.TagNumber(7)
  void clearRows() => $_clearField(7);

  /// Call duration.
  @$pb.TagNumber(8)
  $2.Duration get duration => $_getN(7);
  @$pb.TagNumber(8)
  set duration($2.Duration value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasDuration() => $_has(7);
  @$pb.TagNumber(8)
  void clearDuration() => $_clearField(8);
  @$pb.TagNumber(8)
  $2.Duration ensureDuration() => $_ensure(7);

  /// Fingerprint of the normalized statement. Empty when none.
  @$pb.TagNumber(9)
  $core.String get statementFingerprint => $_getSZ(8);
  @$pb.TagNumber(9)
  set statementFingerprint($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasStatementFingerprint() => $_has(8);
  @$pb.TagNumber(9)
  void clearStatementFingerprint() => $_clearField(9);
}

/// ListAuditResponse returns a page of audit entries.
class ListAuditResponse extends $pb.GeneratedMessage {
  factory ListAuditResponse({
    $core.Iterable<McpAuditEntry>? entries,
    $core.String? nextPageToken,
  }) {
    final result = create();
    if (entries != null) result.entries.addAll(entries);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListAuditResponse._();

  factory ListAuditResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListAuditResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListAuditResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<McpAuditEntry>(1, _omitFieldNames ? '' : 'entries',
        subBuilder: McpAuditEntry.create)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListAuditResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListAuditResponse copyWith(void Function(ListAuditResponse) updates) =>
      super.copyWith((message) => updates(message as ListAuditResponse))
          as ListAuditResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListAuditResponse create() => ListAuditResponse._();
  @$core.override
  ListAuditResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListAuditResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListAuditResponse>(create);
  static ListAuditResponse? _defaultInstance;

  /// Entries, newest first.
  @$pb.TagNumber(1)
  $pb.PbList<McpAuditEntry> get entries => $_getList(0);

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

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
