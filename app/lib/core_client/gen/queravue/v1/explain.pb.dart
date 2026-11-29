// This is a generated file - do not edit.
//
// Generated from queravue/v1/explain.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'explain.pbenum.dart';
import 'stats.pb.dart' as $1;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'explain.pbenum.dart';

/// ExplainError describes why no plan was returned. The message never contains
/// secrets or row data.
class ExplainError extends $pb.GeneratedMessage {
  factory ExplainError({
    ExplainErrorKind? kind,
    $core.String? message,
    $core.String? operation,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (message != null) result.message = message;
    if (operation != null) result.operation = operation;
    return result;
  }

  ExplainError._();

  factory ExplainError.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ExplainError.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExplainError',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<ExplainErrorKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: ExplainErrorKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..aOS(3, _omitFieldNames ? '' : 'operation')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplainError clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplainError copyWith(void Function(ExplainError) updates) =>
      super.copyWith((message) => updates(message as ExplainError))
          as ExplainError;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ExplainError create() => ExplainError._();
  @$core.override
  ExplainError createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ExplainError getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExplainError>(create);
  static ExplainError? _defaultInstance;

  /// Failure class.
  @$pb.TagNumber(1)
  ExplainErrorKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(ExplainErrorKind value) => $_setField(1, value);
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

  /// For CONFIRMATION_REQUIRED: what needs confirming, for example "run an
  /// UPDATE inside a rolled-back transaction".
  @$pb.TagNumber(3)
  $core.String get operation => $_getSZ(2);
  @$pb.TagNumber(3)
  set operation($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasOperation() => $_has(2);
  @$pb.TagNumber(3)
  void clearOperation() => $_clearField(3);
}

/// GetExplainOptionsRequest names the session.
class GetExplainOptionsRequest extends $pb.GeneratedMessage {
  factory GetExplainOptionsRequest({
    $core.String? sessionId,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    return result;
  }

  GetExplainOptionsRequest._();

  factory GetExplainOptionsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetExplainOptionsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetExplainOptionsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetExplainOptionsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetExplainOptionsRequest copyWith(
          void Function(GetExplainOptionsRequest) updates) =>
      super.copyWith((message) => updates(message as GetExplainOptionsRequest))
          as GetExplainOptionsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetExplainOptionsRequest create() => GetExplainOptionsRequest._();
  @$core.override
  GetExplainOptionsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetExplainOptionsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetExplainOptionsRequest>(create);
  static GetExplainOptionsRequest? _defaultInstance;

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

/// GetExplainOptionsResponse lists what the session's engine supports.
class GetExplainOptionsResponse extends $pb.GeneratedMessage {
  factory GetExplainOptionsResponse({
    $core.Iterable<ExplainMode>? modes,
    $core.bool? analyzeWrites,
  }) {
    final result = create();
    if (modes != null) result.modes.addAll(modes);
    if (analyzeWrites != null) result.analyzeWrites = analyzeWrites;
    return result;
  }

  GetExplainOptionsResponse._();

  factory GetExplainOptionsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetExplainOptionsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetExplainOptionsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pc<ExplainMode>(1, _omitFieldNames ? '' : 'modes', $pb.PbFieldType.KE,
        valueOf: ExplainMode.valueOf,
        enumValues: ExplainMode.values,
        defaultEnumValue: ExplainMode.EXPLAIN_MODE_UNSPECIFIED)
    ..aOB(2, _omitFieldNames ? '' : 'analyzeWrites')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetExplainOptionsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetExplainOptionsResponse copyWith(
          void Function(GetExplainOptionsResponse) updates) =>
      super.copyWith((message) => updates(message as GetExplainOptionsResponse))
          as GetExplainOptionsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetExplainOptionsResponse create() => GetExplainOptionsResponse._();
  @$core.override
  GetExplainOptionsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetExplainOptionsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetExplainOptionsResponse>(create);
  static GetExplainOptionsResponse? _defaultInstance;

  /// Supported modes; ESTIMATE is always present.
  @$pb.TagNumber(1)
  $pb.PbList<ExplainMode> get modes => $_getList(0);

  /// ANALYZE of write statements is possible, inside a rolled-back transaction.
  @$pb.TagNumber(2)
  $core.bool get analyzeWrites => $_getBF(1);
  @$pb.TagNumber(2)
  set analyzeWrites($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAnalyzeWrites() => $_has(1);
  @$pb.TagNumber(2)
  void clearAnalyzeWrites() => $_clearField(2);
}

/// SqlExplainTarget is one SQL statement.
class SqlExplainTarget extends $pb.GeneratedMessage {
  factory SqlExplainTarget({
    $core.String? text,
    $core.String? database,
  }) {
    final result = create();
    if (text != null) result.text = text;
    if (database != null) result.database = database;
    return result;
  }

  SqlExplainTarget._();

  factory SqlExplainTarget.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SqlExplainTarget.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SqlExplainTarget',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'text')
    ..aOS(2, _omitFieldNames ? '' : 'database')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SqlExplainTarget clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SqlExplainTarget copyWith(void Function(SqlExplainTarget) updates) =>
      super.copyWith((message) => updates(message as SqlExplainTarget))
          as SqlExplainTarget;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SqlExplainTarget create() => SqlExplainTarget._();
  @$core.override
  SqlExplainTarget createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SqlExplainTarget getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SqlExplainTarget>(create);
  static SqlExplainTarget? _defaultInstance;

  /// Statement text, without an EXPLAIN prefix.
  @$pb.TagNumber(1)
  $core.String get text => $_getSZ(0);
  @$pb.TagNumber(1)
  set text($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasText() => $_has(0);
  @$pb.TagNumber(1)
  void clearText() => $_clearField(1);

  /// Database to run in; empty means the session's current database.
  @$pb.TagNumber(2)
  $core.String get database => $_getSZ(1);
  @$pb.TagNumber(2)
  set database($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDatabase() => $_has(1);
  @$pb.TagNumber(2)
  void clearDatabase() => $_clearField(2);
}

/// MongoExplainTarget is one Mongo command.
class MongoExplainTarget extends $pb.GeneratedMessage {
  factory MongoExplainTarget({
    $core.String? database,
    $core.String? collection,
    $core.String? command,
    $core.String? bodyJson,
  }) {
    final result = create();
    if (database != null) result.database = database;
    if (collection != null) result.collection = collection;
    if (command != null) result.command = command;
    if (bodyJson != null) result.bodyJson = bodyJson;
    return result;
  }

  MongoExplainTarget._();

  factory MongoExplainTarget.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MongoExplainTarget.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MongoExplainTarget',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'database')
    ..aOS(2, _omitFieldNames ? '' : 'collection')
    ..aOS(3, _omitFieldNames ? '' : 'command')
    ..aOS(4, _omitFieldNames ? '' : 'bodyJson')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MongoExplainTarget clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MongoExplainTarget copyWith(void Function(MongoExplainTarget) updates) =>
      super.copyWith((message) => updates(message as MongoExplainTarget))
          as MongoExplainTarget;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MongoExplainTarget create() => MongoExplainTarget._();
  @$core.override
  MongoExplainTarget createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MongoExplainTarget getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MongoExplainTarget>(create);
  static MongoExplainTarget? _defaultInstance;

  /// Database name.
  @$pb.TagNumber(1)
  $core.String get database => $_getSZ(0);
  @$pb.TagNumber(1)
  set database($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDatabase() => $_has(0);
  @$pb.TagNumber(1)
  void clearDatabase() => $_clearField(1);

  /// Collection name.
  @$pb.TagNumber(2)
  $core.String get collection => $_getSZ(1);
  @$pb.TagNumber(2)
  set collection($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCollection() => $_has(1);
  @$pb.TagNumber(2)
  void clearCollection() => $_clearField(2);

  /// Command name: find, aggregate, count, distinct, update or delete.
  @$pb.TagNumber(3)
  $core.String get command => $_getSZ(2);
  @$pb.TagNumber(3)
  set command($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCommand() => $_has(2);
  @$pb.TagNumber(3)
  void clearCommand() => $_clearField(3);

  /// The command body as relaxed or canonical Extended JSON, for example
  /// {"filter": {...}, "sort": {...}} for find or {"pipeline": [...]} for
  /// aggregate.
  @$pb.TagNumber(4)
  $core.String get bodyJson => $_getSZ(3);
  @$pb.TagNumber(4)
  set bodyJson($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasBodyJson() => $_has(3);
  @$pb.TagNumber(4)
  void clearBodyJson() => $_clearField(4);
}

enum ExplainTarget_Target { sql, mongo, notSet }

/// ExplainTarget is the statement to explain.
class ExplainTarget extends $pb.GeneratedMessage {
  factory ExplainTarget({
    SqlExplainTarget? sql,
    MongoExplainTarget? mongo,
  }) {
    final result = create();
    if (sql != null) result.sql = sql;
    if (mongo != null) result.mongo = mongo;
    return result;
  }

  ExplainTarget._();

  factory ExplainTarget.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ExplainTarget.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ExplainTarget_Target>
      _ExplainTarget_TargetByTag = {
    1: ExplainTarget_Target.sql,
    2: ExplainTarget_Target.mongo,
    0: ExplainTarget_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExplainTarget',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2])
    ..aOM<SqlExplainTarget>(1, _omitFieldNames ? '' : 'sql',
        subBuilder: SqlExplainTarget.create)
    ..aOM<MongoExplainTarget>(2, _omitFieldNames ? '' : 'mongo',
        subBuilder: MongoExplainTarget.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplainTarget clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplainTarget copyWith(void Function(ExplainTarget) updates) =>
      super.copyWith((message) => updates(message as ExplainTarget))
          as ExplainTarget;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ExplainTarget create() => ExplainTarget._();
  @$core.override
  ExplainTarget createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ExplainTarget getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExplainTarget>(create);
  static ExplainTarget? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  ExplainTarget_Target whichTarget() =>
      _ExplainTarget_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField($_whichOneof(0));

  /// A SQL statement.
  @$pb.TagNumber(1)
  SqlExplainTarget get sql => $_getN(0);
  @$pb.TagNumber(1)
  set sql(SqlExplainTarget value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSql() => $_has(0);
  @$pb.TagNumber(1)
  void clearSql() => $_clearField(1);
  @$pb.TagNumber(1)
  SqlExplainTarget ensureSql() => $_ensure(0);

  /// A Mongo command.
  @$pb.TagNumber(2)
  MongoExplainTarget get mongo => $_getN(1);
  @$pb.TagNumber(2)
  set mongo(MongoExplainTarget value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMongo() => $_has(1);
  @$pb.TagNumber(2)
  void clearMongo() => $_clearField(2);
  @$pb.TagNumber(2)
  MongoExplainTarget ensureMongo() => $_ensure(1);
}

/// ExplainRequest asks for one plan.
class ExplainRequest extends $pb.GeneratedMessage {
  factory ExplainRequest({
    $core.String? sessionId,
    ExplainTarget? target,
    ExplainMode? mode,
    $core.bool? confirmed,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (target != null) result.target = target;
    if (mode != null) result.mode = mode;
    if (confirmed != null) result.confirmed = confirmed;
    return result;
  }

  ExplainRequest._();

  factory ExplainRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ExplainRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExplainRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOM<ExplainTarget>(2, _omitFieldNames ? '' : 'target',
        subBuilder: ExplainTarget.create)
    ..aE<ExplainMode>(3, _omitFieldNames ? '' : 'mode',
        enumValues: ExplainMode.values)
    ..aOB(4, _omitFieldNames ? '' : 'confirmed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplainRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplainRequest copyWith(void Function(ExplainRequest) updates) =>
      super.copyWith((message) => updates(message as ExplainRequest))
          as ExplainRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ExplainRequest create() => ExplainRequest._();
  @$core.override
  ExplainRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ExplainRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExplainRequest>(create);
  static ExplainRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// Statement to explain.
  @$pb.TagNumber(2)
  ExplainTarget get target => $_getN(1);
  @$pb.TagNumber(2)
  set target(ExplainTarget value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTarget() => $_has(1);
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField(2);
  @$pb.TagNumber(2)
  ExplainTarget ensureTarget() => $_ensure(1);

  /// Mode; UNSPECIFIED means ESTIMATE.
  @$pb.TagNumber(3)
  ExplainMode get mode => $_getN(2);
  @$pb.TagNumber(3)
  set mode(ExplainMode value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasMode() => $_has(2);
  @$pb.TagNumber(3)
  void clearMode() => $_clearField(3);

  /// The user agreed to run the statement (ANALYZE of a write, or ANALYZE on a
  /// connection flagged production).
  @$pb.TagNumber(4)
  $core.bool get confirmed => $_getBF(3);
  @$pb.TagNumber(4)
  set confirmed($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasConfirmed() => $_has(3);
  @$pb.TagNumber(4)
  void clearConfirmed() => $_clearField(4);
}

enum ExplainResponse_Result { plan, error, notSet }

/// ExplainResponse carries the plan or an error.
class ExplainResponse extends $pb.GeneratedMessage {
  factory ExplainResponse({
    Plan? plan,
    ExplainError? error,
  }) {
    final result = create();
    if (plan != null) result.plan = plan;
    if (error != null) result.error = error;
    return result;
  }

  ExplainResponse._();

  factory ExplainResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ExplainResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ExplainResponse_Result>
      _ExplainResponse_ResultByTag = {
    1: ExplainResponse_Result.plan,
    2: ExplainResponse_Result.error,
    0: ExplainResponse_Result.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ExplainResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2])
    ..aOM<Plan>(1, _omitFieldNames ? '' : 'plan', subBuilder: Plan.create)
    ..aOM<ExplainError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: ExplainError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplainResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ExplainResponse copyWith(void Function(ExplainResponse) updates) =>
      super.copyWith((message) => updates(message as ExplainResponse))
          as ExplainResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ExplainResponse create() => ExplainResponse._();
  @$core.override
  ExplainResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ExplainResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ExplainResponse>(create);
  static ExplainResponse? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  ExplainResponse_Result whichResult() =>
      _ExplainResponse_ResultByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearResult() => $_clearField($_whichOneof(0));

  /// The plan.
  @$pb.TagNumber(1)
  Plan get plan => $_getN(0);
  @$pb.TagNumber(1)
  set plan(Plan value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPlan() => $_has(0);
  @$pb.TagNumber(1)
  void clearPlan() => $_clearField(1);
  @$pb.TagNumber(1)
  Plan ensurePlan() => $_ensure(0);

  /// Why no plan was returned.
  @$pb.TagNumber(2)
  ExplainError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(ExplainError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  ExplainError ensureError() => $_ensure(1);
}

/// PlanNode is one operator. Figures the engine does not report are unset,
/// never zero.
class PlanNode extends $pb.GeneratedMessage {
  factory PlanNode({
    $core.String? id,
    PlanOperation? operation,
    $core.String? label,
    $core.String? object,
    $core.String? index,
    $core.double? estimatedRows,
    $core.double? estimatedStartupCost,
    $core.double? estimatedTotalCost,
    $core.double? actualRows,
    $core.double? actualLoops,
    $core.double? actualTotalMs,
    $core.double? selfMs,
    $core.double? timeShare,
    $core.double? misestimateFactor,
    $core.String? io,
    $core.Iterable<$1.StatEntry>? details,
    $core.Iterable<PlanNode>? children,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (operation != null) result.operation = operation;
    if (label != null) result.label = label;
    if (object != null) result.object = object;
    if (index != null) result.index = index;
    if (estimatedRows != null) result.estimatedRows = estimatedRows;
    if (estimatedStartupCost != null)
      result.estimatedStartupCost = estimatedStartupCost;
    if (estimatedTotalCost != null)
      result.estimatedTotalCost = estimatedTotalCost;
    if (actualRows != null) result.actualRows = actualRows;
    if (actualLoops != null) result.actualLoops = actualLoops;
    if (actualTotalMs != null) result.actualTotalMs = actualTotalMs;
    if (selfMs != null) result.selfMs = selfMs;
    if (timeShare != null) result.timeShare = timeShare;
    if (misestimateFactor != null) result.misestimateFactor = misestimateFactor;
    if (io != null) result.io = io;
    if (details != null) result.details.addAll(details);
    if (children != null) result.children.addAll(children);
    return result;
  }

  PlanNode._();

  factory PlanNode.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PlanNode.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PlanNode',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aE<PlanOperation>(2, _omitFieldNames ? '' : 'operation',
        enumValues: PlanOperation.values)
    ..aOS(3, _omitFieldNames ? '' : 'label')
    ..aOS(4, _omitFieldNames ? '' : 'object')
    ..aOS(5, _omitFieldNames ? '' : 'index')
    ..aD(6, _omitFieldNames ? '' : 'estimatedRows')
    ..aD(7, _omitFieldNames ? '' : 'estimatedStartupCost')
    ..aD(8, _omitFieldNames ? '' : 'estimatedTotalCost')
    ..aD(9, _omitFieldNames ? '' : 'actualRows')
    ..aD(10, _omitFieldNames ? '' : 'actualLoops')
    ..aD(11, _omitFieldNames ? '' : 'actualTotalMs')
    ..aD(12, _omitFieldNames ? '' : 'selfMs')
    ..aD(13, _omitFieldNames ? '' : 'timeShare')
    ..aD(14, _omitFieldNames ? '' : 'misestimateFactor')
    ..aOS(15, _omitFieldNames ? '' : 'io')
    ..pPM<$1.StatEntry>(16, _omitFieldNames ? '' : 'details',
        subBuilder: $1.StatEntry.create)
    ..pPM<PlanNode>(17, _omitFieldNames ? '' : 'children',
        subBuilder: PlanNode.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PlanNode clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PlanNode copyWith(void Function(PlanNode) updates) =>
      super.copyWith((message) => updates(message as PlanNode)) as PlanNode;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PlanNode create() => PlanNode._();
  @$core.override
  PlanNode createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PlanNode getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PlanNode>(create);
  static PlanNode? _defaultInstance;

  /// Id unique within the plan; findings refer to it.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Normalised category.
  @$pb.TagNumber(2)
  PlanOperation get operation => $_getN(1);
  @$pb.TagNumber(2)
  set operation(PlanOperation value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasOperation() => $_has(1);
  @$pb.TagNumber(2)
  void clearOperation() => $_clearField(2);

  /// The engine's own operator name, for example "Hash Join" or "IXSCAN".
  @$pb.TagNumber(3)
  $core.String get label => $_getSZ(2);
  @$pb.TagNumber(3)
  set label($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLabel() => $_has(2);
  @$pb.TagNumber(3)
  void clearLabel() => $_clearField(3);

  /// Table or collection the node reads or writes; empty if none.
  @$pb.TagNumber(4)
  $core.String get object => $_getSZ(3);
  @$pb.TagNumber(4)
  set object($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasObject() => $_has(3);
  @$pb.TagNumber(4)
  void clearObject() => $_clearField(4);

  /// Index the node uses; empty if none.
  @$pb.TagNumber(5)
  $core.String get index => $_getSZ(4);
  @$pb.TagNumber(5)
  set index($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasIndex() => $_has(4);
  @$pb.TagNumber(5)
  void clearIndex() => $_clearField(5);

  /// Planner's estimated output rows.
  @$pb.TagNumber(6)
  $core.double get estimatedRows => $_getN(5);
  @$pb.TagNumber(6)
  set estimatedRows($core.double value) => $_setDouble(5, value);
  @$pb.TagNumber(6)
  $core.bool hasEstimatedRows() => $_has(5);
  @$pb.TagNumber(6)
  void clearEstimatedRows() => $_clearField(6);

  /// Planner's estimated cost before the first row, in engine units.
  @$pb.TagNumber(7)
  $core.double get estimatedStartupCost => $_getN(6);
  @$pb.TagNumber(7)
  set estimatedStartupCost($core.double value) => $_setDouble(6, value);
  @$pb.TagNumber(7)
  $core.bool hasEstimatedStartupCost() => $_has(6);
  @$pb.TagNumber(7)
  void clearEstimatedStartupCost() => $_clearField(7);

  /// Planner's estimated total cost, in engine units.
  @$pb.TagNumber(8)
  $core.double get estimatedTotalCost => $_getN(7);
  @$pb.TagNumber(8)
  set estimatedTotalCost($core.double value) => $_setDouble(7, value);
  @$pb.TagNumber(8)
  $core.bool hasEstimatedTotalCost() => $_has(7);
  @$pb.TagNumber(8)
  void clearEstimatedTotalCost() => $_clearField(8);

  /// Actual output rows per loop (ANALYZE only).
  @$pb.TagNumber(9)
  $core.double get actualRows => $_getN(8);
  @$pb.TagNumber(9)
  set actualRows($core.double value) => $_setDouble(8, value);
  @$pb.TagNumber(9)
  $core.bool hasActualRows() => $_has(8);
  @$pb.TagNumber(9)
  void clearActualRows() => $_clearField(9);

  /// Times the node ran (ANALYZE only).
  @$pb.TagNumber(10)
  $core.double get actualLoops => $_getN(9);
  @$pb.TagNumber(10)
  set actualLoops($core.double value) => $_setDouble(9, value);
  @$pb.TagNumber(10)
  $core.bool hasActualLoops() => $_has(9);
  @$pb.TagNumber(10)
  void clearActualLoops() => $_clearField(10);

  /// Actual time per loop including children, in milliseconds (ANALYZE only).
  @$pb.TagNumber(11)
  $core.double get actualTotalMs => $_getN(10);
  @$pb.TagNumber(11)
  set actualTotalMs($core.double value) => $_setDouble(10, value);
  @$pb.TagNumber(11)
  $core.bool hasActualTotalMs() => $_has(10);
  @$pb.TagNumber(11)
  void clearActualTotalMs() => $_clearField(11);

  /// Time spent in this node alone over all loops, in milliseconds. Derived by
  /// core.
  @$pb.TagNumber(12)
  $core.double get selfMs => $_getN(11);
  @$pb.TagNumber(12)
  set selfMs($core.double value) => $_setDouble(11, value);
  @$pb.TagNumber(12)
  $core.bool hasSelfMs() => $_has(11);
  @$pb.TagNumber(12)
  void clearSelfMs() => $_clearField(12);

  /// Share of the plan's total self time or cost spent here, 0 to 1. Derived
  /// by core.
  @$pb.TagNumber(13)
  $core.double get timeShare => $_getN(12);
  @$pb.TagNumber(13)
  set timeShare($core.double value) => $_setDouble(12, value);
  @$pb.TagNumber(13)
  $core.bool hasTimeShare() => $_has(12);
  @$pb.TagNumber(13)
  void clearTimeShare() => $_clearField(13);

  /// Actual rows divided by estimated rows. Derived by core (ANALYZE only).
  @$pb.TagNumber(14)
  $core.double get misestimateFactor => $_getN(13);
  @$pb.TagNumber(14)
  set misestimateFactor($core.double value) => $_setDouble(13, value);
  @$pb.TagNumber(14)
  $core.bool hasMisestimateFactor() => $_has(13);
  @$pb.TagNumber(14)
  void clearMisestimateFactor() => $_clearField(14);

  /// Main I/O figure, for example "shared hit 120 read 4" or "docs examined
  /// 1000000".
  @$pb.TagNumber(15)
  $core.String get io => $_getSZ(14);
  @$pb.TagNumber(15)
  set io($core.String value) => $_setString(14, value);
  @$pb.TagNumber(15)
  $core.bool hasIo() => $_has(14);
  @$pb.TagNumber(15)
  void clearIo() => $_clearField(15);

  /// Engine-specific figures, such as filter conditions or sort keys.
  @$pb.TagNumber(16)
  $pb.PbList<$1.StatEntry> get details => $_getList(15);

  /// Inputs of this node.
  @$pb.TagNumber(17)
  $pb.PbList<PlanNode> get children => $_getList(16);
}

/// PlanFinding is a hint attached to a node.
class PlanFinding extends $pb.GeneratedMessage {
  factory PlanFinding({
    $core.String? nodeId,
    PlanFindingKind? kind,
    $core.String? message,
  }) {
    final result = create();
    if (nodeId != null) result.nodeId = nodeId;
    if (kind != null) result.kind = kind;
    if (message != null) result.message = message;
    return result;
  }

  PlanFinding._();

  factory PlanFinding.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PlanFinding.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PlanFinding',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'nodeId')
    ..aE<PlanFindingKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: PlanFindingKind.values)
    ..aOS(3, _omitFieldNames ? '' : 'message')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PlanFinding clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PlanFinding copyWith(void Function(PlanFinding) updates) =>
      super.copyWith((message) => updates(message as PlanFinding))
          as PlanFinding;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PlanFinding create() => PlanFinding._();
  @$core.override
  PlanFinding createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PlanFinding getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PlanFinding>(create);
  static PlanFinding? _defaultInstance;

  /// Node the finding refers to.
  @$pb.TagNumber(1)
  $core.String get nodeId => $_getSZ(0);
  @$pb.TagNumber(1)
  set nodeId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNodeId() => $_has(0);
  @$pb.TagNumber(1)
  void clearNodeId() => $_clearField(1);

  /// Finding class.
  @$pb.TagNumber(2)
  PlanFindingKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(PlanFindingKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  /// Short explanation, safe to show.
  @$pb.TagNumber(3)
  $core.String get message => $_getSZ(2);
  @$pb.TagNumber(3)
  set message($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessage() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessage() => $_clearField(3);
}

/// ShardPlan is the plan one shard ran, for a sharded Mongo cluster.
class ShardPlan extends $pb.GeneratedMessage {
  factory ShardPlan({
    $core.String? shard,
    PlanNode? root,
  }) {
    final result = create();
    if (shard != null) result.shard = shard;
    if (root != null) result.root = root;
    return result;
  }

  ShardPlan._();

  factory ShardPlan.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ShardPlan.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ShardPlan',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'shard')
    ..aOM<PlanNode>(2, _omitFieldNames ? '' : 'root',
        subBuilder: PlanNode.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ShardPlan clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ShardPlan copyWith(void Function(ShardPlan) updates) =>
      super.copyWith((message) => updates(message as ShardPlan)) as ShardPlan;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ShardPlan create() => ShardPlan._();
  @$core.override
  ShardPlan createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ShardPlan getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ShardPlan>(create);
  static ShardPlan? _defaultInstance;

  /// Shard name.
  @$pb.TagNumber(1)
  $core.String get shard => $_getSZ(0);
  @$pb.TagNumber(1)
  set shard($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasShard() => $_has(0);
  @$pb.TagNumber(1)
  void clearShard() => $_clearField(1);

  /// Root of that shard's winning plan.
  @$pb.TagNumber(2)
  PlanNode get root => $_getN(1);
  @$pb.TagNumber(2)
  set root(PlanNode value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRoot() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoot() => $_clearField(2);
  @$pb.TagNumber(2)
  PlanNode ensureRoot() => $_ensure(1);
}

/// Plan is a normalised query plan.
class Plan extends $pb.GeneratedMessage {
  factory Plan({
    PlanNode? root,
    ExplainMode? mode,
    $core.double? planningMs,
    $core.double? executionMs,
    $core.Iterable<PlanNode>? rejected,
    $core.Iterable<ShardPlan>? shards,
    $core.Iterable<PlanFinding>? findings,
    $core.Iterable<$core.String>? warnings,
    $core.String? raw,
    PlanRawFormat? rawFormat,
  }) {
    final result = create();
    if (root != null) result.root = root;
    if (mode != null) result.mode = mode;
    if (planningMs != null) result.planningMs = planningMs;
    if (executionMs != null) result.executionMs = executionMs;
    if (rejected != null) result.rejected.addAll(rejected);
    if (shards != null) result.shards.addAll(shards);
    if (findings != null) result.findings.addAll(findings);
    if (warnings != null) result.warnings.addAll(warnings);
    if (raw != null) result.raw = raw;
    if (rawFormat != null) result.rawFormat = rawFormat;
    return result;
  }

  Plan._();

  factory Plan.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Plan.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Plan',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PlanNode>(1, _omitFieldNames ? '' : 'root',
        subBuilder: PlanNode.create)
    ..aE<ExplainMode>(2, _omitFieldNames ? '' : 'mode',
        enumValues: ExplainMode.values)
    ..aD(3, _omitFieldNames ? '' : 'planningMs')
    ..aD(4, _omitFieldNames ? '' : 'executionMs')
    ..pPM<PlanNode>(5, _omitFieldNames ? '' : 'rejected',
        subBuilder: PlanNode.create)
    ..pPM<ShardPlan>(6, _omitFieldNames ? '' : 'shards',
        subBuilder: ShardPlan.create)
    ..pPM<PlanFinding>(7, _omitFieldNames ? '' : 'findings',
        subBuilder: PlanFinding.create)
    ..pPS(8, _omitFieldNames ? '' : 'warnings')
    ..aOS(9, _omitFieldNames ? '' : 'raw')
    ..aE<PlanRawFormat>(10, _omitFieldNames ? '' : 'rawFormat',
        enumValues: PlanRawFormat.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Plan clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Plan copyWith(void Function(Plan) updates) =>
      super.copyWith((message) => updates(message as Plan)) as Plan;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Plan create() => Plan._();
  @$core.override
  Plan createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Plan getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Plan>(create);
  static Plan? _defaultInstance;

  /// Root of the winning plan. On a sharded cluster it is the merge stage and
  /// shards hold the per-shard plans.
  @$pb.TagNumber(1)
  PlanNode get root => $_getN(0);
  @$pb.TagNumber(1)
  set root(PlanNode value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRoot() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoot() => $_clearField(1);
  @$pb.TagNumber(1)
  PlanNode ensureRoot() => $_ensure(0);

  /// Mode the plan was produced in.
  @$pb.TagNumber(2)
  ExplainMode get mode => $_getN(1);
  @$pb.TagNumber(2)
  set mode(ExplainMode value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMode() => $_has(1);
  @$pb.TagNumber(2)
  void clearMode() => $_clearField(2);

  /// Planning time in milliseconds, when reported.
  @$pb.TagNumber(3)
  $core.double get planningMs => $_getN(2);
  @$pb.TagNumber(3)
  set planningMs($core.double value) => $_setDouble(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPlanningMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearPlanningMs() => $_clearField(3);

  /// Execution time in milliseconds (ANALYZE only).
  @$pb.TagNumber(4)
  $core.double get executionMs => $_getN(3);
  @$pb.TagNumber(4)
  set executionMs($core.double value) => $_setDouble(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExecutionMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearExecutionMs() => $_clearField(4);

  /// Plans the optimizer considered and rejected (Mongo).
  @$pb.TagNumber(5)
  $pb.PbList<PlanNode> get rejected => $_getList(4);

  /// Per-shard plans (sharded Mongo).
  @$pb.TagNumber(6)
  $pb.PbList<ShardPlan> get shards => $_getList(5);

  /// Hints derived by core.
  @$pb.TagNumber(7)
  $pb.PbList<PlanFinding> get findings => $_getList(6);

  /// Notes for the user, for example "ran inside a transaction that was rolled
  /// back".
  @$pb.TagNumber(8)
  $pb.PbList<$core.String> get warnings => $_getList(7);

  /// The plan as the server returned it.
  @$pb.TagNumber(9)
  $core.String get raw => $_getSZ(8);
  @$pb.TagNumber(9)
  set raw($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasRaw() => $_has(8);
  @$pb.TagNumber(9)
  void clearRaw() => $_clearField(9);

  /// Format of raw.
  @$pb.TagNumber(10)
  PlanRawFormat get rawFormat => $_getN(9);
  @$pb.TagNumber(10)
  set rawFormat(PlanRawFormat value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasRawFormat() => $_has(9);
  @$pb.TagNumber(10)
  void clearRawFormat() => $_clearField(10);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
