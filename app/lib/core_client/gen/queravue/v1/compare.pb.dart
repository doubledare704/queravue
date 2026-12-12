// This is a generated file - do not edit.
//
// Generated from queravue/v1/compare.proto.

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
    as $3;

import 'compare.pbenum.dart';
import 'design.pb.dart' as $1;
import 'schema.pb.dart' as $2;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'compare.pbenum.dart';

/// CompareError is a typed failure. The message never contains row values.
class CompareError extends $pb.GeneratedMessage {
  factory CompareError({
    CompareErrorKind? kind,
    $core.String? message,
    $core.String? hint,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (message != null) result.message = message;
    if (hint != null) result.hint = hint;
    return result;
  }

  CompareError._();

  factory CompareError.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CompareError.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CompareError',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<CompareErrorKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: CompareErrorKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..aOS(3, _omitFieldNames ? '' : 'hint')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompareError clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompareError copyWith(void Function(CompareError) updates) =>
      super.copyWith((message) => updates(message as CompareError))
          as CompareError;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CompareError create() => CompareError._();
  @$core.override
  CompareError createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CompareError getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CompareError>(create);
  static CompareError? _defaultInstance;

  /// Failure class.
  @$pb.TagNumber(1)
  CompareErrorKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(CompareErrorKind value) => $_setField(1, value);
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

/// CompareSide names one side of a comparison.
class CompareSide extends $pb.GeneratedMessage {
  factory CompareSide({
    $core.String? connectionId,
    $core.String? database,
    $core.String? schema,
  }) {
    final result = create();
    if (connectionId != null) result.connectionId = connectionId;
    if (database != null) result.database = database;
    if (schema != null) result.schema = schema;
    return result;
  }

  CompareSide._();

  factory CompareSide.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CompareSide.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CompareSide',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'connectionId')
    ..aOS(2, _omitFieldNames ? '' : 'database')
    ..aOS(3, _omitFieldNames ? '' : 'schema')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompareSide clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompareSide copyWith(void Function(CompareSide) updates) =>
      super.copyWith((message) => updates(message as CompareSide))
          as CompareSide;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CompareSide create() => CompareSide._();
  @$core.override
  CompareSide createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CompareSide getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CompareSide>(create);
  static CompareSide? _defaultInstance;

  /// Saved connection id.
  @$pb.TagNumber(1)
  $core.String get connectionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set connectionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConnectionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearConnectionId() => $_clearField(1);

  /// Database; empty for the connection default.
  @$pb.TagNumber(2)
  $core.String get database => $_getSZ(1);
  @$pb.TagNumber(2)
  set database($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDatabase() => $_has(1);
  @$pb.TagNumber(2)
  void clearDatabase() => $_clearField(2);

  /// Schema; empty for all or the default.
  @$pb.TagNumber(3)
  $core.String get schema => $_getSZ(2);
  @$pb.TagNumber(3)
  set schema($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSchema() => $_has(2);
  @$pb.TagNumber(3)
  void clearSchema() => $_clearField(3);
}

/// SchemaDiffOptions narrows a schema diff.
class SchemaDiffOptions extends $pb.GeneratedMessage {
  factory SchemaDiffOptions({
    $core.Iterable<$core.String>? tables,
    $core.bool? indexes,
    $core.bool? constraints,
  }) {
    final result = create();
    if (tables != null) result.tables.addAll(tables);
    if (indexes != null) result.indexes = indexes;
    if (constraints != null) result.constraints = constraints;
    return result;
  }

  SchemaDiffOptions._();

  factory SchemaDiffOptions.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SchemaDiffOptions.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SchemaDiffOptions',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPS(1, _omitFieldNames ? '' : 'tables')
    ..aOB(2, _omitFieldNames ? '' : 'indexes')
    ..aOB(3, _omitFieldNames ? '' : 'constraints')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SchemaDiffOptions clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SchemaDiffOptions copyWith(void Function(SchemaDiffOptions) updates) =>
      super.copyWith((message) => updates(message as SchemaDiffOptions))
          as SchemaDiffOptions;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SchemaDiffOptions create() => SchemaDiffOptions._();
  @$core.override
  SchemaDiffOptions createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SchemaDiffOptions getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SchemaDiffOptions>(create);
  static SchemaDiffOptions? _defaultInstance;

  /// Table names to include; empty means all.
  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get tables => $_getList(0);

  /// Compare indexes.
  @$pb.TagNumber(2)
  $core.bool get indexes => $_getBF(1);
  @$pb.TagNumber(2)
  set indexes($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIndexes() => $_has(1);
  @$pb.TagNumber(2)
  void clearIndexes() => $_clearField(2);

  /// Compare constraints (foreign, unique, check).
  @$pb.TagNumber(3)
  $core.bool get constraints => $_getBF(2);
  @$pb.TagNumber(3)
  set constraints($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasConstraints() => $_has(2);
  @$pb.TagNumber(3)
  void clearConstraints() => $_clearField(3);
}

/// StartSchemaDiffRequest starts a schema diff.
class StartSchemaDiffRequest extends $pb.GeneratedMessage {
  factory StartSchemaDiffRequest({
    CompareSide? source,
    CompareSide? target,
    SchemaDiffOptions? options,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (target != null) result.target = target;
    if (options != null) result.options = options;
    return result;
  }

  StartSchemaDiffRequest._();

  factory StartSchemaDiffRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StartSchemaDiffRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StartSchemaDiffRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<CompareSide>(1, _omitFieldNames ? '' : 'source',
        subBuilder: CompareSide.create)
    ..aOM<CompareSide>(2, _omitFieldNames ? '' : 'target',
        subBuilder: CompareSide.create)
    ..aOM<SchemaDiffOptions>(3, _omitFieldNames ? '' : 'options',
        subBuilder: SchemaDiffOptions.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StartSchemaDiffRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StartSchemaDiffRequest copyWith(
          void Function(StartSchemaDiffRequest) updates) =>
      super.copyWith((message) => updates(message as StartSchemaDiffRequest))
          as StartSchemaDiffRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StartSchemaDiffRequest create() => StartSchemaDiffRequest._();
  @$core.override
  StartSchemaDiffRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StartSchemaDiffRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StartSchemaDiffRequest>(create);
  static StartSchemaDiffRequest? _defaultInstance;

  /// Side that holds the wanted state.
  @$pb.TagNumber(1)
  CompareSide get source => $_getN(0);
  @$pb.TagNumber(1)
  set source(CompareSide value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);
  @$pb.TagNumber(1)
  CompareSide ensureSource() => $_ensure(0);

  /// Side that will be changed.
  @$pb.TagNumber(2)
  CompareSide get target => $_getN(1);
  @$pb.TagNumber(2)
  set target(CompareSide value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTarget() => $_has(1);
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField(2);
  @$pb.TagNumber(2)
  CompareSide ensureTarget() => $_ensure(1);

  /// Narrowing options.
  @$pb.TagNumber(3)
  SchemaDiffOptions get options => $_getN(2);
  @$pb.TagNumber(3)
  set options(SchemaDiffOptions value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasOptions() => $_has(2);
  @$pb.TagNumber(3)
  void clearOptions() => $_clearField(3);
  @$pb.TagNumber(3)
  SchemaDiffOptions ensureOptions() => $_ensure(2);
}

enum StartSchemaDiffResponse_Event { progress, summary, error, notSet }

/// StartSchemaDiffResponse is one event of the schema diff stream.
class StartSchemaDiffResponse extends $pb.GeneratedMessage {
  factory StartSchemaDiffResponse({
    CompareProgress? progress,
    SchemaDiffSummary? summary,
    CompareError? error,
  }) {
    final result = create();
    if (progress != null) result.progress = progress;
    if (summary != null) result.summary = summary;
    if (error != null) result.error = error;
    return result;
  }

  StartSchemaDiffResponse._();

  factory StartSchemaDiffResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StartSchemaDiffResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, StartSchemaDiffResponse_Event>
      _StartSchemaDiffResponse_EventByTag = {
    1: StartSchemaDiffResponse_Event.progress,
    2: StartSchemaDiffResponse_Event.summary,
    3: StartSchemaDiffResponse_Event.error,
    0: StartSchemaDiffResponse_Event.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StartSchemaDiffResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3])
    ..aOM<CompareProgress>(1, _omitFieldNames ? '' : 'progress',
        subBuilder: CompareProgress.create)
    ..aOM<SchemaDiffSummary>(2, _omitFieldNames ? '' : 'summary',
        subBuilder: SchemaDiffSummary.create)
    ..aOM<CompareError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StartSchemaDiffResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StartSchemaDiffResponse copyWith(
          void Function(StartSchemaDiffResponse) updates) =>
      super.copyWith((message) => updates(message as StartSchemaDiffResponse))
          as StartSchemaDiffResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StartSchemaDiffResponse create() => StartSchemaDiffResponse._();
  @$core.override
  StartSchemaDiffResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StartSchemaDiffResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StartSchemaDiffResponse>(create);
  static StartSchemaDiffResponse? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  StartSchemaDiffResponse_Event whichEvent() =>
      _StartSchemaDiffResponse_EventByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearEvent() => $_clearField($_whichOneof(0));

  /// Progress while reading catalogs.
  @$pb.TagNumber(1)
  CompareProgress get progress => $_getN(0);
  @$pb.TagNumber(1)
  set progress(CompareProgress value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProgress() => $_has(0);
  @$pb.TagNumber(1)
  void clearProgress() => $_clearField(1);
  @$pb.TagNumber(1)
  CompareProgress ensureProgress() => $_ensure(0);

  /// Final summary; the diff id is valid from here.
  @$pb.TagNumber(2)
  SchemaDiffSummary get summary => $_getN(1);
  @$pb.TagNumber(2)
  set summary(SchemaDiffSummary value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSummary() => $_has(1);
  @$pb.TagNumber(2)
  void clearSummary() => $_clearField(2);
  @$pb.TagNumber(2)
  SchemaDiffSummary ensureSummary() => $_ensure(1);

  /// The diff failed.
  @$pb.TagNumber(3)
  CompareError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(CompareError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  CompareError ensureError() => $_ensure(2);
}

/// CompareProgress reports a running compare step.
class CompareProgress extends $pb.GeneratedMessage {
  factory CompareProgress({
    $core.String? step,
    $fixnum.Int64? done,
    $fixnum.Int64? total,
  }) {
    final result = create();
    if (step != null) result.step = step;
    if (done != null) result.done = done;
    if (total != null) result.total = total;
    return result;
  }

  CompareProgress._();

  factory CompareProgress.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CompareProgress.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CompareProgress',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'step')
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'done', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'total', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompareProgress clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompareProgress copyWith(void Function(CompareProgress) updates) =>
      super.copyWith((message) => updates(message as CompareProgress))
          as CompareProgress;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CompareProgress create() => CompareProgress._();
  @$core.override
  CompareProgress createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CompareProgress getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CompareProgress>(create);
  static CompareProgress? _defaultInstance;

  /// Short step name, for example "reading target catalog".
  @$pb.TagNumber(1)
  $core.String get step => $_getSZ(0);
  @$pb.TagNumber(1)
  set step($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStep() => $_has(0);
  @$pb.TagNumber(1)
  void clearStep() => $_clearField(1);

  /// Items done.
  @$pb.TagNumber(2)
  $fixnum.Int64 get done => $_getI64(1);
  @$pb.TagNumber(2)
  set done($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDone() => $_has(1);
  @$pb.TagNumber(2)
  void clearDone() => $_clearField(2);

  /// Items total; 0 when unknown.
  @$pb.TagNumber(3)
  $fixnum.Int64 get total => $_getI64(2);
  @$pb.TagNumber(3)
  set total($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTotal() => $_has(2);
  @$pb.TagNumber(3)
  void clearTotal() => $_clearField(3);
}

/// SchemaDiffSummary counts a finished schema diff.
class SchemaDiffSummary extends $pb.GeneratedMessage {
  factory SchemaDiffSummary({
    $core.String? diffId,
    $fixnum.Int64? changeCount,
    $core.Iterable<$core.MapEntry<$core.String, $fixnum.Int64>>? byRisk,
    $core.Iterable<$core.String>? notMigrated,
    $core.Iterable<$core.MapEntry<$core.String, $fixnum.Int64>>?
        unsupportedObjects,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    if (changeCount != null) result.changeCount = changeCount;
    if (byRisk != null) result.byRisk.addEntries(byRisk);
    if (notMigrated != null) result.notMigrated.addAll(notMigrated);
    if (unsupportedObjects != null)
      result.unsupportedObjects.addEntries(unsupportedObjects);
    return result;
  }

  SchemaDiffSummary._();

  factory SchemaDiffSummary.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SchemaDiffSummary.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SchemaDiffSummary',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'changeCount', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..m<$core.String, $fixnum.Int64>(3, _omitFieldNames ? '' : 'byRisk',
        entryClassName: 'SchemaDiffSummary.ByRiskEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OU6,
        packageName: const $pb.PackageName('queravue.v1'))
    ..pPS(4, _omitFieldNames ? '' : 'notMigrated')
    ..m<$core.String, $fixnum.Int64>(
        5, _omitFieldNames ? '' : 'unsupportedObjects',
        entryClassName: 'SchemaDiffSummary.UnsupportedObjectsEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OU6,
        packageName: const $pb.PackageName('queravue.v1'))
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SchemaDiffSummary clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SchemaDiffSummary copyWith(void Function(SchemaDiffSummary) updates) =>
      super.copyWith((message) => updates(message as SchemaDiffSummary))
          as SchemaDiffSummary;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SchemaDiffSummary create() => SchemaDiffSummary._();
  @$core.override
  SchemaDiffSummary createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SchemaDiffSummary getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SchemaDiffSummary>(create);
  static SchemaDiffSummary? _defaultInstance;

  /// Id for later calls.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);

  /// Number of changes.
  @$pb.TagNumber(2)
  $fixnum.Int64 get changeCount => $_getI64(1);
  @$pb.TagNumber(2)
  set changeCount($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasChangeCount() => $_has(1);
  @$pb.TagNumber(2)
  void clearChangeCount() => $_clearField(2);

  /// Changes per risk.
  @$pb.TagNumber(3)
  $pb.PbMap<$core.String, $fixnum.Int64> get byRisk => $_getMap(2);

  /// Objects present on one side only and not migrated (views).
  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get notMigrated => $_getList(3);

  /// Objects that could not be compared, with counts per kind.
  @$pb.TagNumber(5)
  $pb.PbMap<$core.String, $fixnum.Int64> get unsupportedObjects => $_getMap(4);
}

/// SchemaChangeItem is one difference.
class SchemaChangeItem extends $pb.GeneratedMessage {
  factory SchemaChangeItem({
    $core.String? id,
    $1.SchemaChange? change,
    ChangeRisk? risk,
    $core.String? reason,
    $2.TableRef? table,
    $core.Iterable<$core.String>? breaksViews,
    $core.Iterable<$core.String>? dependsOn,
    $core.String? possibleRenameWith,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (change != null) result.change = change;
    if (risk != null) result.risk = risk;
    if (reason != null) result.reason = reason;
    if (table != null) result.table = table;
    if (breaksViews != null) result.breaksViews.addAll(breaksViews);
    if (dependsOn != null) result.dependsOn.addAll(dependsOn);
    if (possibleRenameWith != null)
      result.possibleRenameWith = possibleRenameWith;
    return result;
  }

  SchemaChangeItem._();

  factory SchemaChangeItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SchemaChangeItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SchemaChangeItem',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOM<$1.SchemaChange>(2, _omitFieldNames ? '' : 'change',
        subBuilder: $1.SchemaChange.create)
    ..aE<ChangeRisk>(3, _omitFieldNames ? '' : 'risk',
        enumValues: ChangeRisk.values)
    ..aOS(4, _omitFieldNames ? '' : 'reason')
    ..aOM<$2.TableRef>(5, _omitFieldNames ? '' : 'table',
        subBuilder: $2.TableRef.create)
    ..pPS(6, _omitFieldNames ? '' : 'breaksViews')
    ..pPS(7, _omitFieldNames ? '' : 'dependsOn')
    ..aOS(8, _omitFieldNames ? '' : 'possibleRenameWith')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SchemaChangeItem clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SchemaChangeItem copyWith(void Function(SchemaChangeItem) updates) =>
      super.copyWith((message) => updates(message as SchemaChangeItem))
          as SchemaChangeItem;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SchemaChangeItem create() => SchemaChangeItem._();
  @$core.override
  SchemaChangeItem createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SchemaChangeItem getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SchemaChangeItem>(create);
  static SchemaChangeItem? _defaultInstance;

  /// Stable id within the diff.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// The structured step.
  @$pb.TagNumber(2)
  $1.SchemaChange get change => $_getN(1);
  @$pb.TagNumber(2)
  set change($1.SchemaChange value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasChange() => $_has(1);
  @$pb.TagNumber(2)
  void clearChange() => $_clearField(2);
  @$pb.TagNumber(2)
  $1.SchemaChange ensureChange() => $_ensure(1);

  /// Risk grade.
  @$pb.TagNumber(3)
  ChangeRisk get risk => $_getN(2);
  @$pb.TagNumber(3)
  set risk(ChangeRisk value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasRisk() => $_has(2);
  @$pb.TagNumber(3)
  void clearRisk() => $_clearField(3);

  /// Why the change is unsupported or lossy.
  @$pb.TagNumber(4)
  $core.String get reason => $_getSZ(3);
  @$pb.TagNumber(4)
  set reason($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasReason() => $_has(3);
  @$pb.TagNumber(4)
  void clearReason() => $_clearField(4);

  /// Table the change belongs to.
  @$pb.TagNumber(5)
  $2.TableRef get table => $_getN(4);
  @$pb.TagNumber(5)
  set table($2.TableRef value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasTable() => $_has(4);
  @$pb.TagNumber(5)
  void clearTable() => $_clearField(5);
  @$pb.TagNumber(5)
  $2.TableRef ensureTable() => $_ensure(4);

  /// Target views this change would break.
  @$pb.TagNumber(6)
  $pb.PbList<$core.String> get breaksViews => $_getList(5);

  /// Ids of changes this one depends on.
  @$pb.TagNumber(7)
  $pb.PbList<$core.String> get dependsOn => $_getList(6);

  /// Id of the paired drop column or add column change when the two look like
  /// one renamed column; the migration still drops and adds.
  @$pb.TagNumber(8)
  $core.String get possibleRenameWith => $_getSZ(7);
  @$pb.TagNumber(8)
  set possibleRenameWith($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasPossibleRenameWith() => $_has(7);
  @$pb.TagNumber(8)
  void clearPossibleRenameWith() => $_clearField(8);
}

/// GetSchemaDiffRequest pages a schema diff.
class GetSchemaDiffRequest extends $pb.GeneratedMessage {
  factory GetSchemaDiffRequest({
    $core.String? diffId,
    $core.String? pageToken,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  GetSchemaDiffRequest._();

  factory GetSchemaDiffRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetSchemaDiffRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetSchemaDiffRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSchemaDiffRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSchemaDiffRequest copyWith(void Function(GetSchemaDiffRequest) updates) =>
      super.copyWith((message) => updates(message as GetSchemaDiffRequest))
          as GetSchemaDiffRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetSchemaDiffRequest create() => GetSchemaDiffRequest._();
  @$core.override
  GetSchemaDiffRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetSchemaDiffRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetSchemaDiffRequest>(create);
  static GetSchemaDiffRequest? _defaultInstance;

  /// Diff id.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);

  /// Token from the previous page; empty for the first.
  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);
}

/// GetSchemaDiffResponse is one page of changes.
class GetSchemaDiffResponse extends $pb.GeneratedMessage {
  factory GetSchemaDiffResponse({
    $core.Iterable<SchemaChangeItem>? changes,
    $core.String? nextPageToken,
    CompareError? error,
  }) {
    final result = create();
    if (changes != null) result.changes.addAll(changes);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (error != null) result.error = error;
    return result;
  }

  GetSchemaDiffResponse._();

  factory GetSchemaDiffResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetSchemaDiffResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetSchemaDiffResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<SchemaChangeItem>(1, _omitFieldNames ? '' : 'changes',
        subBuilder: SchemaChangeItem.create)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..aOM<CompareError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSchemaDiffResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSchemaDiffResponse copyWith(
          void Function(GetSchemaDiffResponse) updates) =>
      super.copyWith((message) => updates(message as GetSchemaDiffResponse))
          as GetSchemaDiffResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetSchemaDiffResponse create() => GetSchemaDiffResponse._();
  @$core.override
  GetSchemaDiffResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetSchemaDiffResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetSchemaDiffResponse>(create);
  static GetSchemaDiffResponse? _defaultInstance;

  /// Changes.
  @$pb.TagNumber(1)
  $pb.PbList<SchemaChangeItem> get changes => $_getList(0);

  /// Token for the next page; empty at the end.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  /// Set on failure.
  @$pb.TagNumber(3)
  CompareError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(CompareError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  CompareError ensureError() => $_ensure(2);
}

/// BuildMigrationRequest selects changes.
class BuildMigrationRequest extends $pb.GeneratedMessage {
  factory BuildMigrationRequest({
    $core.String? diffId,
    $core.Iterable<$core.String>? selectedChangeIds,
    MigrationDirection? direction,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    if (selectedChangeIds != null)
      result.selectedChangeIds.addAll(selectedChangeIds);
    if (direction != null) result.direction = direction;
    return result;
  }

  BuildMigrationRequest._();

  factory BuildMigrationRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory BuildMigrationRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BuildMigrationRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..pPS(2, _omitFieldNames ? '' : 'selectedChangeIds')
    ..aE<MigrationDirection>(3, _omitFieldNames ? '' : 'direction',
        enumValues: MigrationDirection.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BuildMigrationRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BuildMigrationRequest copyWith(
          void Function(BuildMigrationRequest) updates) =>
      super.copyWith((message) => updates(message as BuildMigrationRequest))
          as BuildMigrationRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BuildMigrationRequest create() => BuildMigrationRequest._();
  @$core.override
  BuildMigrationRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static BuildMigrationRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BuildMigrationRequest>(create);
  static BuildMigrationRequest? _defaultInstance;

  /// Diff id.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);

  /// Chosen change ids; dependencies are added and reported.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get selectedChangeIds => $_getList(1);

  /// Direction.
  @$pb.TagNumber(3)
  MigrationDirection get direction => $_getN(2);
  @$pb.TagNumber(3)
  set direction(MigrationDirection value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDirection() => $_has(2);
  @$pb.TagNumber(3)
  void clearDirection() => $_clearField(3);
}

/// BuildMigrationResponse is the preview.
class BuildMigrationResponse extends $pb.GeneratedMessage {
  factory BuildMigrationResponse({
    $core.Iterable<$1.DdlStatement>? statements,
    $core.Iterable<$core.String>? warnings,
    $core.Iterable<$core.String>? addedChangeIds,
    $core.bool? transactional,
    CompareError? error,
  }) {
    final result = create();
    if (statements != null) result.statements.addAll(statements);
    if (warnings != null) result.warnings.addAll(warnings);
    if (addedChangeIds != null) result.addedChangeIds.addAll(addedChangeIds);
    if (transactional != null) result.transactional = transactional;
    if (error != null) result.error = error;
    return result;
  }

  BuildMigrationResponse._();

  factory BuildMigrationResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory BuildMigrationResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BuildMigrationResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<$1.DdlStatement>(1, _omitFieldNames ? '' : 'statements',
        subBuilder: $1.DdlStatement.create)
    ..pPS(2, _omitFieldNames ? '' : 'warnings')
    ..pPS(3, _omitFieldNames ? '' : 'addedChangeIds')
    ..aOB(4, _omitFieldNames ? '' : 'transactional')
    ..aOM<CompareError>(5, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BuildMigrationResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BuildMigrationResponse copyWith(
          void Function(BuildMigrationResponse) updates) =>
      super.copyWith((message) => updates(message as BuildMigrationResponse))
          as BuildMigrationResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BuildMigrationResponse create() => BuildMigrationResponse._();
  @$core.override
  BuildMigrationResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static BuildMigrationResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BuildMigrationResponse>(create);
  static BuildMigrationResponse? _defaultInstance;

  /// Statements in run order.
  @$pb.TagNumber(1)
  $pb.PbList<$1.DdlStatement> get statements => $_getList(0);

  /// Warnings, including dependencies that were added.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get warnings => $_getList(1);

  /// Change ids that were added to satisfy dependencies.
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get addedChangeIds => $_getList(2);

  /// True when the engine runs the DDL in one transaction.
  @$pb.TagNumber(4)
  $core.bool get transactional => $_getBF(3);
  @$pb.TagNumber(4)
  set transactional($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTransactional() => $_has(3);
  @$pb.TagNumber(4)
  void clearTransactional() => $_clearField(4);

  /// Set on failure.
  @$pb.TagNumber(5)
  CompareError get error => $_getN(4);
  @$pb.TagNumber(5)
  set error(CompareError value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasError() => $_has(4);
  @$pb.TagNumber(5)
  void clearError() => $_clearField(5);
  @$pb.TagNumber(5)
  CompareError ensureError() => $_ensure(4);
}

/// ApplyMigrationRequest runs a migration.
class ApplyMigrationRequest extends $pb.GeneratedMessage {
  factory ApplyMigrationRequest({
    $core.String? diffId,
    $core.Iterable<$core.String>? selectedChangeIds,
    MigrationDirection? direction,
    $core.bool? confirmed,
    $core.Iterable<$core.String>? acknowledgedChangeIds,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    if (selectedChangeIds != null)
      result.selectedChangeIds.addAll(selectedChangeIds);
    if (direction != null) result.direction = direction;
    if (confirmed != null) result.confirmed = confirmed;
    if (acknowledgedChangeIds != null)
      result.acknowledgedChangeIds.addAll(acknowledgedChangeIds);
    return result;
  }

  ApplyMigrationRequest._();

  factory ApplyMigrationRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ApplyMigrationRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplyMigrationRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..pPS(2, _omitFieldNames ? '' : 'selectedChangeIds')
    ..aE<MigrationDirection>(3, _omitFieldNames ? '' : 'direction',
        enumValues: MigrationDirection.values)
    ..aOB(4, _omitFieldNames ? '' : 'confirmed')
    ..pPS(5, _omitFieldNames ? '' : 'acknowledgedChangeIds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyMigrationRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyMigrationRequest copyWith(
          void Function(ApplyMigrationRequest) updates) =>
      super.copyWith((message) => updates(message as ApplyMigrationRequest))
          as ApplyMigrationRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ApplyMigrationRequest create() => ApplyMigrationRequest._();
  @$core.override
  ApplyMigrationRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ApplyMigrationRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApplyMigrationRequest>(create);
  static ApplyMigrationRequest? _defaultInstance;

  /// Diff id.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);

  /// Chosen change ids.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get selectedChangeIds => $_getList(1);

  /// Direction.
  @$pb.TagNumber(3)
  MigrationDirection get direction => $_getN(2);
  @$pb.TagNumber(3)
  set direction(MigrationDirection value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDirection() => $_has(2);
  @$pb.TagNumber(3)
  void clearDirection() => $_clearField(3);

  /// Confirms production and destructive statements.
  @$pb.TagNumber(4)
  $core.bool get confirmed => $_getBF(3);
  @$pb.TagNumber(4)
  set confirmed($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasConfirmed() => $_has(3);
  @$pb.TagNumber(4)
  void clearConfirmed() => $_clearField(4);

  /// Changes that break target views and are acknowledged.
  @$pb.TagNumber(5)
  $pb.PbList<$core.String> get acknowledgedChangeIds => $_getList(4);
}

/// ApplyMigrationResponse reports the run.
class ApplyMigrationResponse extends $pb.GeneratedMessage {
  factory ApplyMigrationResponse({
    $fixnum.Int64? executed,
    $fixnum.Int64? total,
    CompareError? error,
  }) {
    final result = create();
    if (executed != null) result.executed = executed;
    if (total != null) result.total = total;
    if (error != null) result.error = error;
    return result;
  }

  ApplyMigrationResponse._();

  factory ApplyMigrationResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ApplyMigrationResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplyMigrationResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'executed', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'total', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<CompareError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyMigrationResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyMigrationResponse copyWith(
          void Function(ApplyMigrationResponse) updates) =>
      super.copyWith((message) => updates(message as ApplyMigrationResponse))
          as ApplyMigrationResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ApplyMigrationResponse create() => ApplyMigrationResponse._();
  @$core.override
  ApplyMigrationResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ApplyMigrationResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApplyMigrationResponse>(create);
  static ApplyMigrationResponse? _defaultInstance;

  /// Statements that ran.
  @$pb.TagNumber(1)
  $fixnum.Int64 get executed => $_getI64(0);
  @$pb.TagNumber(1)
  set executed($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasExecuted() => $_has(0);
  @$pb.TagNumber(1)
  void clearExecuted() => $_clearField(1);

  /// Statements in the migration.
  @$pb.TagNumber(2)
  $fixnum.Int64 get total => $_getI64(1);
  @$pb.TagNumber(2)
  set total($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTotal() => $_has(1);
  @$pb.TagNumber(2)
  void clearTotal() => $_clearField(2);

  /// Set on failure; partial runs report executed below total.
  @$pb.TagNumber(3)
  CompareError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(CompareError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  CompareError ensureError() => $_ensure(2);
}

/// TablePair is one source table matched with one target table. It is also
/// the stored form inside COMPARE and SYNC specs.
class TablePair extends $pb.GeneratedMessage {
  factory TablePair({
    $2.TableRef? source,
    $2.TableRef? target,
    $core.Iterable<$core.String>? keyColumns,
    $core.Iterable<$core.MapEntry<$core.String, $core.String>>? columnMap,
    $core.Iterable<$core.String>? ignoredColumns,
    $core.Iterable<$core.MapEntry<$core.String, $core.double>>? tolerances,
    $core.Iterable<$core.String>? ignoredTargetColumns,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (target != null) result.target = target;
    if (keyColumns != null) result.keyColumns.addAll(keyColumns);
    if (columnMap != null) result.columnMap.addEntries(columnMap);
    if (ignoredColumns != null) result.ignoredColumns.addAll(ignoredColumns);
    if (tolerances != null) result.tolerances.addEntries(tolerances);
    if (ignoredTargetColumns != null)
      result.ignoredTargetColumns.addAll(ignoredTargetColumns);
    return result;
  }

  TablePair._();

  factory TablePair.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TablePair.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TablePair',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<$2.TableRef>(1, _omitFieldNames ? '' : 'source',
        subBuilder: $2.TableRef.create)
    ..aOM<$2.TableRef>(2, _omitFieldNames ? '' : 'target',
        subBuilder: $2.TableRef.create)
    ..pPS(3, _omitFieldNames ? '' : 'keyColumns')
    ..m<$core.String, $core.String>(4, _omitFieldNames ? '' : 'columnMap',
        entryClassName: 'TablePair.ColumnMapEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('queravue.v1'))
    ..pPS(5, _omitFieldNames ? '' : 'ignoredColumns')
    ..m<$core.String, $core.double>(6, _omitFieldNames ? '' : 'tolerances',
        entryClassName: 'TablePair.TolerancesEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OD,
        packageName: const $pb.PackageName('queravue.v1'))
    ..pPS(7, _omitFieldNames ? '' : 'ignoredTargetColumns')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TablePair clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TablePair copyWith(void Function(TablePair) updates) =>
      super.copyWith((message) => updates(message as TablePair)) as TablePair;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TablePair create() => TablePair._();
  @$core.override
  TablePair createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TablePair getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TablePair>(create);
  static TablePair? _defaultInstance;

  /// Source table.
  @$pb.TagNumber(1)
  $2.TableRef get source => $_getN(0);
  @$pb.TagNumber(1)
  set source($2.TableRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);
  @$pb.TagNumber(1)
  $2.TableRef ensureSource() => $_ensure(0);

  /// Target table.
  @$pb.TagNumber(2)
  $2.TableRef get target => $_getN(1);
  @$pb.TagNumber(2)
  set target($2.TableRef value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTarget() => $_has(1);
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField(2);
  @$pb.TagNumber(2)
  $2.TableRef ensureTarget() => $_ensure(1);

  /// Key columns on the source.
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get keyColumns => $_getList(2);

  /// Source to target column names; a column absent here keeps its name.
  @$pb.TagNumber(4)
  $pb.PbMap<$core.String, $core.String> get columnMap => $_getMap(3);

  /// Source columns left out of the comparison.
  @$pb.TagNumber(5)
  $pb.PbList<$core.String> get ignoredColumns => $_getList(4);

  /// Absolute tolerance per source column for numeric comparison; absent means exact.
  @$pb.TagNumber(6)
  $pb.PbMap<$core.String, $core.double> get tolerances => $_getMap(5);

  /// Target columns left out of the comparison.
  @$pb.TagNumber(7)
  $pb.PbList<$core.String> get ignoredTargetColumns => $_getList(6);
}

/// ProposeTablePairsRequest asks for default pairs.
class ProposeTablePairsRequest extends $pb.GeneratedMessage {
  factory ProposeTablePairsRequest({
    CompareSide? source,
    CompareSide? target,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (target != null) result.target = target;
    return result;
  }

  ProposeTablePairsRequest._();

  factory ProposeTablePairsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ProposeTablePairsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ProposeTablePairsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<CompareSide>(1, _omitFieldNames ? '' : 'source',
        subBuilder: CompareSide.create)
    ..aOM<CompareSide>(2, _omitFieldNames ? '' : 'target',
        subBuilder: CompareSide.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProposeTablePairsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProposeTablePairsRequest copyWith(
          void Function(ProposeTablePairsRequest) updates) =>
      super.copyWith((message) => updates(message as ProposeTablePairsRequest))
          as ProposeTablePairsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ProposeTablePairsRequest create() => ProposeTablePairsRequest._();
  @$core.override
  ProposeTablePairsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ProposeTablePairsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ProposeTablePairsRequest>(create);
  static ProposeTablePairsRequest? _defaultInstance;

  /// Source side.
  @$pb.TagNumber(1)
  CompareSide get source => $_getN(0);
  @$pb.TagNumber(1)
  set source(CompareSide value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);
  @$pb.TagNumber(1)
  CompareSide ensureSource() => $_ensure(0);

  /// Target side.
  @$pb.TagNumber(2)
  CompareSide get target => $_getN(1);
  @$pb.TagNumber(2)
  set target(CompareSide value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTarget() => $_has(1);
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField(2);
  @$pb.TagNumber(2)
  CompareSide ensureTarget() => $_ensure(1);
}

/// ProposeTablePairsResponse lists pairs and refusals.
class ProposeTablePairsResponse extends $pb.GeneratedMessage {
  factory ProposeTablePairsResponse({
    $core.Iterable<TablePair>? pairs,
    $core.Iterable<CompareError>? refused,
    CompareError? error,
  }) {
    final result = create();
    if (pairs != null) result.pairs.addAll(pairs);
    if (refused != null) result.refused.addAll(refused);
    if (error != null) result.error = error;
    return result;
  }

  ProposeTablePairsResponse._();

  factory ProposeTablePairsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ProposeTablePairsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ProposeTablePairsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<TablePair>(1, _omitFieldNames ? '' : 'pairs',
        subBuilder: TablePair.create)
    ..pPM<CompareError>(2, _omitFieldNames ? '' : 'refused',
        subBuilder: CompareError.create)
    ..aOM<CompareError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProposeTablePairsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProposeTablePairsResponse copyWith(
          void Function(ProposeTablePairsResponse) updates) =>
      super.copyWith((message) => updates(message as ProposeTablePairsResponse))
          as ProposeTablePairsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ProposeTablePairsResponse create() => ProposeTablePairsResponse._();
  @$core.override
  ProposeTablePairsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ProposeTablePairsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ProposeTablePairsResponse>(create);
  static ProposeTablePairsResponse? _defaultInstance;

  /// Proposed pairs.
  @$pb.TagNumber(1)
  $pb.PbList<TablePair> get pairs => $_getList(0);

  /// Pairs refused, one error each (for example UNMAPPED_COLUMNS).
  @$pb.TagNumber(2)
  $pb.PbList<CompareError> get refused => $_getList(1);

  /// Set on failure.
  @$pb.TagNumber(3)
  CompareError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(CompareError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  CompareError ensureError() => $_ensure(2);
}

/// DataDiffOptions tunes a data diff.
class DataDiffOptions extends $pb.GeneratedMessage {
  factory DataDiffOptions({
    $fixnum.Int64? diskCapBytes,
    $core.int? throttleRowsPerSecond,
  }) {
    final result = create();
    if (diskCapBytes != null) result.diskCapBytes = diskCapBytes;
    if (throttleRowsPerSecond != null)
      result.throttleRowsPerSecond = throttleRowsPerSecond;
    return result;
  }

  DataDiffOptions._();

  factory DataDiffOptions.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DataDiffOptions.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DataDiffOptions',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'diskCapBytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(2, _omitFieldNames ? '' : 'throttleRowsPerSecond',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DataDiffOptions clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DataDiffOptions copyWith(void Function(DataDiffOptions) updates) =>
      super.copyWith((message) => updates(message as DataDiffOptions))
          as DataDiffOptions;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DataDiffOptions create() => DataDiffOptions._();
  @$core.override
  DataDiffOptions createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DataDiffOptions getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DataDiffOptions>(create);
  static DataDiffOptions? _defaultInstance;

  /// Maximum size of the on-disk diff file; 0 uses the default.
  @$pb.TagNumber(1)
  $fixnum.Int64 get diskCapBytes => $_getI64(0);
  @$pb.TagNumber(1)
  set diskCapBytes($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiskCapBytes() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiskCapBytes() => $_clearField(1);

  /// Rows per second per side on production; 0 uses the default.
  @$pb.TagNumber(2)
  $core.int get throttleRowsPerSecond => $_getIZ(1);
  @$pb.TagNumber(2)
  set throttleRowsPerSecond($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasThrottleRowsPerSecond() => $_has(1);
  @$pb.TagNumber(2)
  void clearThrottleRowsPerSecond() => $_clearField(2);
}

/// StartDataDiffRequest starts a data diff.
class StartDataDiffRequest extends $pb.GeneratedMessage {
  factory StartDataDiffRequest({
    CompareSide? source,
    CompareSide? target,
    $core.Iterable<TablePair>? pairs,
    DataDiffOptions? options,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (target != null) result.target = target;
    if (pairs != null) result.pairs.addAll(pairs);
    if (options != null) result.options = options;
    return result;
  }

  StartDataDiffRequest._();

  factory StartDataDiffRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StartDataDiffRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StartDataDiffRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<CompareSide>(1, _omitFieldNames ? '' : 'source',
        subBuilder: CompareSide.create)
    ..aOM<CompareSide>(2, _omitFieldNames ? '' : 'target',
        subBuilder: CompareSide.create)
    ..pPM<TablePair>(3, _omitFieldNames ? '' : 'pairs',
        subBuilder: TablePair.create)
    ..aOM<DataDiffOptions>(4, _omitFieldNames ? '' : 'options',
        subBuilder: DataDiffOptions.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StartDataDiffRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StartDataDiffRequest copyWith(void Function(StartDataDiffRequest) updates) =>
      super.copyWith((message) => updates(message as StartDataDiffRequest))
          as StartDataDiffRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StartDataDiffRequest create() => StartDataDiffRequest._();
  @$core.override
  StartDataDiffRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StartDataDiffRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StartDataDiffRequest>(create);
  static StartDataDiffRequest? _defaultInstance;

  /// Source side.
  @$pb.TagNumber(1)
  CompareSide get source => $_getN(0);
  @$pb.TagNumber(1)
  set source(CompareSide value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);
  @$pb.TagNumber(1)
  CompareSide ensureSource() => $_ensure(0);

  /// Target side.
  @$pb.TagNumber(2)
  CompareSide get target => $_getN(1);
  @$pb.TagNumber(2)
  set target(CompareSide value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTarget() => $_has(1);
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField(2);
  @$pb.TagNumber(2)
  CompareSide ensureTarget() => $_ensure(1);

  /// Pairs to compare.
  @$pb.TagNumber(3)
  $pb.PbList<TablePair> get pairs => $_getList(2);

  /// Options.
  @$pb.TagNumber(4)
  DataDiffOptions get options => $_getN(3);
  @$pb.TagNumber(4)
  set options(DataDiffOptions value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasOptions() => $_has(3);
  @$pb.TagNumber(4)
  void clearOptions() => $_clearField(4);
  @$pb.TagNumber(4)
  DataDiffOptions ensureOptions() => $_ensure(3);
}

/// PairCounts are the counts of one pair.
class PairCounts extends $pb.GeneratedMessage {
  factory PairCounts({
    $core.int? pair,
    $fixnum.Int64? onlySource,
    $fixnum.Int64? onlyTarget,
    $fixnum.Int64? changed,
    $fixnum.Int64? same,
    $core.int? columnsCompared,
    $core.int? columnsTotal,
    $core.Iterable<$core.String>? warnings,
  }) {
    final result = create();
    if (pair != null) result.pair = pair;
    if (onlySource != null) result.onlySource = onlySource;
    if (onlyTarget != null) result.onlyTarget = onlyTarget;
    if (changed != null) result.changed = changed;
    if (same != null) result.same = same;
    if (columnsCompared != null) result.columnsCompared = columnsCompared;
    if (columnsTotal != null) result.columnsTotal = columnsTotal;
    if (warnings != null) result.warnings.addAll(warnings);
    return result;
  }

  PairCounts._();

  factory PairCounts.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PairCounts.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PairCounts',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'pair', fieldType: $pb.PbFieldType.OU3)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'onlySource', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'onlyTarget', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(4, _omitFieldNames ? '' : 'changed', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(5, _omitFieldNames ? '' : 'same', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(6, _omitFieldNames ? '' : 'columnsCompared',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(7, _omitFieldNames ? '' : 'columnsTotal',
        fieldType: $pb.PbFieldType.OU3)
    ..pPS(8, _omitFieldNames ? '' : 'warnings')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PairCounts clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PairCounts copyWith(void Function(PairCounts) updates) =>
      super.copyWith((message) => updates(message as PairCounts)) as PairCounts;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PairCounts create() => PairCounts._();
  @$core.override
  PairCounts createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PairCounts getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PairCounts>(create);
  static PairCounts? _defaultInstance;

  /// Pair index in the request.
  @$pb.TagNumber(1)
  $core.int get pair => $_getIZ(0);
  @$pb.TagNumber(1)
  set pair($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPair() => $_has(0);
  @$pb.TagNumber(1)
  void clearPair() => $_clearField(1);

  /// Rows only on the source.
  @$pb.TagNumber(2)
  $fixnum.Int64 get onlySource => $_getI64(1);
  @$pb.TagNumber(2)
  set onlySource($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOnlySource() => $_has(1);
  @$pb.TagNumber(2)
  void clearOnlySource() => $_clearField(2);

  /// Rows only on the target.
  @$pb.TagNumber(3)
  $fixnum.Int64 get onlyTarget => $_getI64(2);
  @$pb.TagNumber(3)
  set onlyTarget($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasOnlyTarget() => $_has(2);
  @$pb.TagNumber(3)
  void clearOnlyTarget() => $_clearField(3);

  /// Rows on both sides with different hashes.
  @$pb.TagNumber(4)
  $fixnum.Int64 get changed => $_getI64(3);
  @$pb.TagNumber(4)
  set changed($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasChanged() => $_has(3);
  @$pb.TagNumber(4)
  void clearChanged() => $_clearField(4);

  /// Rows equal on both sides.
  @$pb.TagNumber(5)
  $fixnum.Int64 get same => $_getI64(4);
  @$pb.TagNumber(5)
  set same($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSame() => $_has(4);
  @$pb.TagNumber(5)
  void clearSame() => $_clearField(5);

  /// Columns compared and columns total, for "equal on N of M columns".
  @$pb.TagNumber(6)
  $core.int get columnsCompared => $_getIZ(5);
  @$pb.TagNumber(6)
  set columnsCompared($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasColumnsCompared() => $_has(5);
  @$pb.TagNumber(6)
  void clearColumnsCompared() => $_clearField(6);

  /// Columns in the pair.
  @$pb.TagNumber(7)
  $core.int get columnsTotal => $_getIZ(6);
  @$pb.TagNumber(7)
  set columnsTotal($core.int value) => $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasColumnsTotal() => $_has(6);
  @$pb.TagNumber(7)
  void clearColumnsTotal() => $_clearField(7);

  /// Warnings such as NaN with no counterpart.
  @$pb.TagNumber(8)
  $pb.PbList<$core.String> get warnings => $_getList(7);
}

enum StartDataDiffResponse_Event { progress, pairDone, done, error, notSet }

/// StartDataDiffResponse is one event of the data diff stream.
class StartDataDiffResponse extends $pb.GeneratedMessage {
  factory StartDataDiffResponse({
    DataDiffProgress? progress,
    PairCounts? pairDone,
    DataDiffDone? done,
    CompareError? error,
  }) {
    final result = create();
    if (progress != null) result.progress = progress;
    if (pairDone != null) result.pairDone = pairDone;
    if (done != null) result.done = done;
    if (error != null) result.error = error;
    return result;
  }

  StartDataDiffResponse._();

  factory StartDataDiffResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StartDataDiffResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, StartDataDiffResponse_Event>
      _StartDataDiffResponse_EventByTag = {
    1: StartDataDiffResponse_Event.progress,
    2: StartDataDiffResponse_Event.pairDone,
    3: StartDataDiffResponse_Event.done,
    4: StartDataDiffResponse_Event.error,
    0: StartDataDiffResponse_Event.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StartDataDiffResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3, 4])
    ..aOM<DataDiffProgress>(1, _omitFieldNames ? '' : 'progress',
        subBuilder: DataDiffProgress.create)
    ..aOM<PairCounts>(2, _omitFieldNames ? '' : 'pairDone',
        subBuilder: PairCounts.create)
    ..aOM<DataDiffDone>(3, _omitFieldNames ? '' : 'done',
        subBuilder: DataDiffDone.create)
    ..aOM<CompareError>(4, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StartDataDiffResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StartDataDiffResponse copyWith(
          void Function(StartDataDiffResponse) updates) =>
      super.copyWith((message) => updates(message as StartDataDiffResponse))
          as StartDataDiffResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StartDataDiffResponse create() => StartDataDiffResponse._();
  @$core.override
  StartDataDiffResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StartDataDiffResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StartDataDiffResponse>(create);
  static StartDataDiffResponse? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  StartDataDiffResponse_Event whichEvent() =>
      _StartDataDiffResponse_EventByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  void clearEvent() => $_clearField($_whichOneof(0));

  /// Progress per pair.
  @$pb.TagNumber(1)
  DataDiffProgress get progress => $_getN(0);
  @$pb.TagNumber(1)
  set progress(DataDiffProgress value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProgress() => $_has(0);
  @$pb.TagNumber(1)
  void clearProgress() => $_clearField(1);
  @$pb.TagNumber(1)
  DataDiffProgress ensureProgress() => $_ensure(0);

  /// A pair finished.
  @$pb.TagNumber(2)
  PairCounts get pairDone => $_getN(1);
  @$pb.TagNumber(2)
  set pairDone(PairCounts value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPairDone() => $_has(1);
  @$pb.TagNumber(2)
  void clearPairDone() => $_clearField(2);
  @$pb.TagNumber(2)
  PairCounts ensurePairDone() => $_ensure(1);

  /// All pairs finished; the diff id is valid from here.
  @$pb.TagNumber(3)
  DataDiffDone get done => $_getN(2);
  @$pb.TagNumber(3)
  set done(DataDiffDone value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDone() => $_has(2);
  @$pb.TagNumber(3)
  void clearDone() => $_clearField(3);
  @$pb.TagNumber(3)
  DataDiffDone ensureDone() => $_ensure(2);

  /// The diff failed.
  @$pb.TagNumber(4)
  CompareError get error => $_getN(3);
  @$pb.TagNumber(4)
  set error(CompareError value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasError() => $_has(3);
  @$pb.TagNumber(4)
  void clearError() => $_clearField(4);
  @$pb.TagNumber(4)
  CompareError ensureError() => $_ensure(3);
}

/// DataDiffProgress reports rows read.
class DataDiffProgress extends $pb.GeneratedMessage {
  factory DataDiffProgress({
    $core.int? pair,
    $fixnum.Int64? sourceRows,
    $fixnum.Int64? targetRows,
  }) {
    final result = create();
    if (pair != null) result.pair = pair;
    if (sourceRows != null) result.sourceRows = sourceRows;
    if (targetRows != null) result.targetRows = targetRows;
    return result;
  }

  DataDiffProgress._();

  factory DataDiffProgress.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DataDiffProgress.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DataDiffProgress',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'pair', fieldType: $pb.PbFieldType.OU3)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'sourceRows', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'targetRows', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DataDiffProgress clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DataDiffProgress copyWith(void Function(DataDiffProgress) updates) =>
      super.copyWith((message) => updates(message as DataDiffProgress))
          as DataDiffProgress;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DataDiffProgress create() => DataDiffProgress._();
  @$core.override
  DataDiffProgress createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DataDiffProgress getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DataDiffProgress>(create);
  static DataDiffProgress? _defaultInstance;

  /// Pair index.
  @$pb.TagNumber(1)
  $core.int get pair => $_getIZ(0);
  @$pb.TagNumber(1)
  set pair($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPair() => $_has(0);
  @$pb.TagNumber(1)
  void clearPair() => $_clearField(1);

  /// Rows read from the source.
  @$pb.TagNumber(2)
  $fixnum.Int64 get sourceRows => $_getI64(1);
  @$pb.TagNumber(2)
  set sourceRows($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSourceRows() => $_has(1);
  @$pb.TagNumber(2)
  void clearSourceRows() => $_clearField(2);

  /// Rows read from the target.
  @$pb.TagNumber(3)
  $fixnum.Int64 get targetRows => $_getI64(2);
  @$pb.TagNumber(3)
  set targetRows($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTargetRows() => $_has(2);
  @$pb.TagNumber(3)
  void clearTargetRows() => $_clearField(3);
}

/// DataDiffDone ends a data diff.
class DataDiffDone extends $pb.GeneratedMessage {
  factory DataDiffDone({
    $core.String? diffId,
    $3.Timestamp? readAt,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    if (readAt != null) result.readAt = readAt;
    return result;
  }

  DataDiffDone._();

  factory DataDiffDone.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DataDiffDone.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DataDiffDone',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..aOM<$3.Timestamp>(2, _omitFieldNames ? '' : 'readAt',
        subBuilder: $3.Timestamp.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DataDiffDone clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DataDiffDone copyWith(void Function(DataDiffDone) updates) =>
      super.copyWith((message) => updates(message as DataDiffDone))
          as DataDiffDone;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DataDiffDone create() => DataDiffDone._();
  @$core.override
  DataDiffDone createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DataDiffDone getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DataDiffDone>(create);
  static DataDiffDone? _defaultInstance;

  /// Id for later calls.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);

  /// When the diff was read.
  @$pb.TagNumber(2)
  $3.Timestamp get readAt => $_getN(1);
  @$pb.TagNumber(2)
  set readAt($3.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasReadAt() => $_has(1);
  @$pb.TagNumber(2)
  void clearReadAt() => $_clearField(2);
  @$pb.TagNumber(2)
  $3.Timestamp ensureReadAt() => $_ensure(1);
}

/// KeyValues are the key columns of one row in pair key order, as canonical text.
class KeyValues extends $pb.GeneratedMessage {
  factory KeyValues({
    $core.Iterable<$core.String>? values,
  }) {
    final result = create();
    if (values != null) result.values.addAll(values);
    return result;
  }

  KeyValues._();

  factory KeyValues.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory KeyValues.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'KeyValues',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPS(1, _omitFieldNames ? '' : 'values')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KeyValues clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KeyValues copyWith(void Function(KeyValues) updates) =>
      super.copyWith((message) => updates(message as KeyValues)) as KeyValues;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static KeyValues create() => KeyValues._();
  @$core.override
  KeyValues createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static KeyValues getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<KeyValues>(create);
  static KeyValues? _defaultInstance;

  /// One value per key column; the canonical text form.
  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get values => $_getList(0);
}

/// ListDiffRowsRequest pages differing keys.
class ListDiffRowsRequest extends $pb.GeneratedMessage {
  factory ListDiffRowsRequest({
    $core.String? diffId,
    $core.int? pair,
    DiffRowKind? kind,
    KeyValues? keyFilter,
    $core.String? pageToken,
    $core.int? pageSize,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    if (pair != null) result.pair = pair;
    if (kind != null) result.kind = kind;
    if (keyFilter != null) result.keyFilter = keyFilter;
    if (pageToken != null) result.pageToken = pageToken;
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  ListDiffRowsRequest._();

  factory ListDiffRowsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListDiffRowsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListDiffRowsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..aI(2, _omitFieldNames ? '' : 'pair', fieldType: $pb.PbFieldType.OU3)
    ..aE<DiffRowKind>(3, _omitFieldNames ? '' : 'kind',
        enumValues: DiffRowKind.values)
    ..aOM<KeyValues>(4, _omitFieldNames ? '' : 'keyFilter',
        subBuilder: KeyValues.create)
    ..aOS(5, _omitFieldNames ? '' : 'pageToken')
    ..aI(6, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListDiffRowsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListDiffRowsRequest copyWith(void Function(ListDiffRowsRequest) updates) =>
      super.copyWith((message) => updates(message as ListDiffRowsRequest))
          as ListDiffRowsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListDiffRowsRequest create() => ListDiffRowsRequest._();
  @$core.override
  ListDiffRowsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListDiffRowsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListDiffRowsRequest>(create);
  static ListDiffRowsRequest? _defaultInstance;

  /// Diff id.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);

  /// Pair index.
  @$pb.TagNumber(2)
  $core.int get pair => $_getIZ(1);
  @$pb.TagNumber(2)
  set pair($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPair() => $_has(1);
  @$pb.TagNumber(2)
  void clearPair() => $_clearField(2);

  /// Kind filter.
  @$pb.TagNumber(3)
  DiffRowKind get kind => $_getN(2);
  @$pb.TagNumber(3)
  set kind(DiffRowKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearKind() => $_clearField(3);

  /// Exact key to look up; empty for no filter.
  @$pb.TagNumber(4)
  KeyValues get keyFilter => $_getN(3);
  @$pb.TagNumber(4)
  set keyFilter(KeyValues value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasKeyFilter() => $_has(3);
  @$pb.TagNumber(4)
  void clearKeyFilter() => $_clearField(4);
  @$pb.TagNumber(4)
  KeyValues ensureKeyFilter() => $_ensure(3);

  /// Token from the previous page.
  @$pb.TagNumber(5)
  $core.String get pageToken => $_getSZ(4);
  @$pb.TagNumber(5)
  set pageToken($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPageToken() => $_has(4);
  @$pb.TagNumber(5)
  void clearPageToken() => $_clearField(5);

  /// Page size; 0 uses the default.
  @$pb.TagNumber(6)
  $core.int get pageSize => $_getIZ(5);
  @$pb.TagNumber(6)
  set pageSize($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPageSize() => $_has(5);
  @$pb.TagNumber(6)
  void clearPageSize() => $_clearField(6);
}

/// DiffRowRef is one differing key.
class DiffRowRef extends $pb.GeneratedMessage {
  factory DiffRowRef({
    KeyValues? key,
    DiffRowKind? kind,
  }) {
    final result = create();
    if (key != null) result.key = key;
    if (kind != null) result.kind = kind;
    return result;
  }

  DiffRowRef._();

  factory DiffRowRef.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DiffRowRef.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DiffRowRef',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<KeyValues>(1, _omitFieldNames ? '' : 'key',
        subBuilder: KeyValues.create)
    ..aE<DiffRowKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: DiffRowKind.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DiffRowRef clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DiffRowRef copyWith(void Function(DiffRowRef) updates) =>
      super.copyWith((message) => updates(message as DiffRowRef)) as DiffRowRef;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DiffRowRef create() => DiffRowRef._();
  @$core.override
  DiffRowRef createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DiffRowRef getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DiffRowRef>(create);
  static DiffRowRef? _defaultInstance;

  /// The key.
  @$pb.TagNumber(1)
  KeyValues get key => $_getN(0);
  @$pb.TagNumber(1)
  set key(KeyValues value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearKey() => $_clearField(1);
  @$pb.TagNumber(1)
  KeyValues ensureKey() => $_ensure(0);

  /// Kind.
  @$pb.TagNumber(2)
  DiffRowKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(DiffRowKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);
}

/// ListDiffRowsResponse is one page.
class ListDiffRowsResponse extends $pb.GeneratedMessage {
  factory ListDiffRowsResponse({
    $core.Iterable<DiffRowRef>? rows,
    $core.String? nextPageToken,
    CompareError? error,
  }) {
    final result = create();
    if (rows != null) result.rows.addAll(rows);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (error != null) result.error = error;
    return result;
  }

  ListDiffRowsResponse._();

  factory ListDiffRowsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListDiffRowsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListDiffRowsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<DiffRowRef>(1, _omitFieldNames ? '' : 'rows',
        subBuilder: DiffRowRef.create)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..aOM<CompareError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListDiffRowsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListDiffRowsResponse copyWith(void Function(ListDiffRowsResponse) updates) =>
      super.copyWith((message) => updates(message as ListDiffRowsResponse))
          as ListDiffRowsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListDiffRowsResponse create() => ListDiffRowsResponse._();
  @$core.override
  ListDiffRowsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListDiffRowsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListDiffRowsResponse>(create);
  static ListDiffRowsResponse? _defaultInstance;

  /// Rows.
  @$pb.TagNumber(1)
  $pb.PbList<DiffRowRef> get rows => $_getList(0);

  /// Token for the next page; empty at the end.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  /// Set on failure.
  @$pb.TagNumber(3)
  CompareError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(CompareError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  CompareError ensureError() => $_ensure(2);
}

/// GetRowPairsRequest asks for full rows.
class GetRowPairsRequest extends $pb.GeneratedMessage {
  factory GetRowPairsRequest({
    $core.String? diffId,
    $core.int? pair,
    $core.Iterable<KeyValues>? keys,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    if (pair != null) result.pair = pair;
    if (keys != null) result.keys.addAll(keys);
    return result;
  }

  GetRowPairsRequest._();

  factory GetRowPairsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetRowPairsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetRowPairsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..aI(2, _omitFieldNames ? '' : 'pair', fieldType: $pb.PbFieldType.OU3)
    ..pPM<KeyValues>(3, _omitFieldNames ? '' : 'keys',
        subBuilder: KeyValues.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRowPairsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRowPairsRequest copyWith(void Function(GetRowPairsRequest) updates) =>
      super.copyWith((message) => updates(message as GetRowPairsRequest))
          as GetRowPairsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetRowPairsRequest create() => GetRowPairsRequest._();
  @$core.override
  GetRowPairsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetRowPairsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetRowPairsRequest>(create);
  static GetRowPairsRequest? _defaultInstance;

  /// Diff id.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);

  /// Pair index.
  @$pb.TagNumber(2)
  $core.int get pair => $_getIZ(1);
  @$pb.TagNumber(2)
  set pair($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPair() => $_has(1);
  @$pb.TagNumber(2)
  void clearPair() => $_clearField(2);

  /// Keys to fetch.
  @$pb.TagNumber(3)
  $pb.PbList<KeyValues> get keys => $_getList(2);
}

/// RowSide is one row as column names and display text.
class RowSide extends $pb.GeneratedMessage {
  factory RowSide({
    $core.bool? present,
    $core.Iterable<$core.String>? columns,
    $core.Iterable<$core.String>? values,
    $core.Iterable<$core.String>? differingColumns,
  }) {
    final result = create();
    if (present != null) result.present = present;
    if (columns != null) result.columns.addAll(columns);
    if (values != null) result.values.addAll(values);
    if (differingColumns != null)
      result.differingColumns.addAll(differingColumns);
    return result;
  }

  RowSide._();

  factory RowSide.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RowSide.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RowSide',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'present')
    ..pPS(2, _omitFieldNames ? '' : 'columns')
    ..pPS(3, _omitFieldNames ? '' : 'values')
    ..pPS(4, _omitFieldNames ? '' : 'differingColumns')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RowSide clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RowSide copyWith(void Function(RowSide) updates) =>
      super.copyWith((message) => updates(message as RowSide)) as RowSide;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RowSide create() => RowSide._();
  @$core.override
  RowSide createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RowSide getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RowSide>(create);
  static RowSide? _defaultInstance;

  /// False when the row is absent on this side.
  @$pb.TagNumber(1)
  $core.bool get present => $_getBF(0);
  @$pb.TagNumber(1)
  set present($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPresent() => $_has(0);
  @$pb.TagNumber(1)
  void clearPresent() => $_clearField(1);

  /// Column names in order.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get columns => $_getList(1);

  /// Display values, parallel to columns.
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get values => $_getList(2);

  /// Columns that differ from the other side.
  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get differingColumns => $_getList(3);
}

/// RowPair is both sides of one key.
class RowPair extends $pb.GeneratedMessage {
  factory RowPair({
    KeyValues? key,
    RowSide? source,
    RowSide? target,
  }) {
    final result = create();
    if (key != null) result.key = key;
    if (source != null) result.source = source;
    if (target != null) result.target = target;
    return result;
  }

  RowPair._();

  factory RowPair.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RowPair.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RowPair',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<KeyValues>(1, _omitFieldNames ? '' : 'key',
        subBuilder: KeyValues.create)
    ..aOM<RowSide>(2, _omitFieldNames ? '' : 'source',
        subBuilder: RowSide.create)
    ..aOM<RowSide>(3, _omitFieldNames ? '' : 'target',
        subBuilder: RowSide.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RowPair clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RowPair copyWith(void Function(RowPair) updates) =>
      super.copyWith((message) => updates(message as RowPair)) as RowPair;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RowPair create() => RowPair._();
  @$core.override
  RowPair createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RowPair getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RowPair>(create);
  static RowPair? _defaultInstance;

  /// Key.
  @$pb.TagNumber(1)
  KeyValues get key => $_getN(0);
  @$pb.TagNumber(1)
  set key(KeyValues value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearKey() => $_clearField(1);
  @$pb.TagNumber(1)
  KeyValues ensureKey() => $_ensure(0);

  /// Source row.
  @$pb.TagNumber(2)
  RowSide get source => $_getN(1);
  @$pb.TagNumber(2)
  set source(RowSide value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSource() => $_has(1);
  @$pb.TagNumber(2)
  void clearSource() => $_clearField(2);
  @$pb.TagNumber(2)
  RowSide ensureSource() => $_ensure(1);

  /// Target row.
  @$pb.TagNumber(3)
  RowSide get target => $_getN(2);
  @$pb.TagNumber(3)
  set target(RowSide value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasTarget() => $_has(2);
  @$pb.TagNumber(3)
  void clearTarget() => $_clearField(3);
  @$pb.TagNumber(3)
  RowSide ensureTarget() => $_ensure(2);
}

/// GetRowPairsResponse holds the rows.
class GetRowPairsResponse extends $pb.GeneratedMessage {
  factory GetRowPairsResponse({
    $core.Iterable<RowPair>? pairs,
    CompareError? error,
  }) {
    final result = create();
    if (pairs != null) result.pairs.addAll(pairs);
    if (error != null) result.error = error;
    return result;
  }

  GetRowPairsResponse._();

  factory GetRowPairsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetRowPairsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetRowPairsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<RowPair>(1, _omitFieldNames ? '' : 'pairs',
        subBuilder: RowPair.create)
    ..aOM<CompareError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRowPairsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRowPairsResponse copyWith(void Function(GetRowPairsResponse) updates) =>
      super.copyWith((message) => updates(message as GetRowPairsResponse))
          as GetRowPairsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetRowPairsResponse create() => GetRowPairsResponse._();
  @$core.override
  GetRowPairsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetRowPairsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetRowPairsResponse>(create);
  static GetRowPairsResponse? _defaultInstance;

  /// Pairs in the order of the request.
  @$pb.TagNumber(1)
  $pb.PbList<RowPair> get pairs => $_getList(0);

  /// Set on failure.
  @$pb.TagNumber(2)
  CompareError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(CompareError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  CompareError ensureError() => $_ensure(1);
}

/// SyncSelection says which diff rows go into the plan.
class SyncSelection extends $pb.GeneratedMessage {
  factory SyncSelection({
    $core.int? pair,
    $core.Iterable<DiffRowKind>? kinds,
    $core.Iterable<KeyValues>? keys,
  }) {
    final result = create();
    if (pair != null) result.pair = pair;
    if (kinds != null) result.kinds.addAll(kinds);
    if (keys != null) result.keys.addAll(keys);
    return result;
  }

  SyncSelection._();

  factory SyncSelection.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SyncSelection.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncSelection',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'pair', fieldType: $pb.PbFieldType.OU3)
    ..pc<DiffRowKind>(2, _omitFieldNames ? '' : 'kinds', $pb.PbFieldType.KE,
        valueOf: DiffRowKind.valueOf,
        enumValues: DiffRowKind.values,
        defaultEnumValue: DiffRowKind.DIFF_ROW_KIND_UNSPECIFIED)
    ..pPM<KeyValues>(3, _omitFieldNames ? '' : 'keys',
        subBuilder: KeyValues.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncSelection clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncSelection copyWith(void Function(SyncSelection) updates) =>
      super.copyWith((message) => updates(message as SyncSelection))
          as SyncSelection;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SyncSelection create() => SyncSelection._();
  @$core.override
  SyncSelection createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SyncSelection getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SyncSelection>(create);
  static SyncSelection? _defaultInstance;

  /// Pair index.
  @$pb.TagNumber(1)
  $core.int get pair => $_getIZ(0);
  @$pb.TagNumber(1)
  set pair($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPair() => $_has(0);
  @$pb.TagNumber(1)
  void clearPair() => $_clearField(1);

  /// Kinds to include; empty with no keys means none.
  @$pb.TagNumber(2)
  $pb.PbList<DiffRowKind> get kinds => $_getList(1);

  /// Explicit keys; when set, only these rows are included.
  @$pb.TagNumber(3)
  $pb.PbList<KeyValues> get keys => $_getList(2);
}

/// BuildSyncScriptRequest asks for a script.
class BuildSyncScriptRequest extends $pb.GeneratedMessage {
  factory BuildSyncScriptRequest({
    $core.String? diffId,
    $core.Iterable<SyncSelection>? selections,
    SyncDirection? direction,
    $core.bool? includeDeletes,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    if (selections != null) result.selections.addAll(selections);
    if (direction != null) result.direction = direction;
    if (includeDeletes != null) result.includeDeletes = includeDeletes;
    return result;
  }

  BuildSyncScriptRequest._();

  factory BuildSyncScriptRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory BuildSyncScriptRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BuildSyncScriptRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..pPM<SyncSelection>(2, _omitFieldNames ? '' : 'selections',
        subBuilder: SyncSelection.create)
    ..aE<SyncDirection>(3, _omitFieldNames ? '' : 'direction',
        enumValues: SyncDirection.values)
    ..aOB(4, _omitFieldNames ? '' : 'includeDeletes')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BuildSyncScriptRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BuildSyncScriptRequest copyWith(
          void Function(BuildSyncScriptRequest) updates) =>
      super.copyWith((message) => updates(message as BuildSyncScriptRequest))
          as BuildSyncScriptRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BuildSyncScriptRequest create() => BuildSyncScriptRequest._();
  @$core.override
  BuildSyncScriptRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static BuildSyncScriptRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BuildSyncScriptRequest>(create);
  static BuildSyncScriptRequest? _defaultInstance;

  /// Diff id.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);

  /// Selections.
  @$pb.TagNumber(2)
  $pb.PbList<SyncSelection> get selections => $_getList(1);

  /// Direction.
  @$pb.TagNumber(3)
  SyncDirection get direction => $_getN(2);
  @$pb.TagNumber(3)
  set direction(SyncDirection value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDirection() => $_has(2);
  @$pb.TagNumber(3)
  void clearDirection() => $_clearField(3);

  /// Include DELETE statements.
  @$pb.TagNumber(4)
  $core.bool get includeDeletes => $_getBF(3);
  @$pb.TagNumber(4)
  set includeDeletes($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasIncludeDeletes() => $_has(3);
  @$pb.TagNumber(4)
  void clearIncludeDeletes() => $_clearField(4);
}

/// BuildSyncScriptResponse is the script.
class BuildSyncScriptResponse extends $pb.GeneratedMessage {
  factory BuildSyncScriptResponse({
    $core.String? script,
    $3.Timestamp? readAt,
    PairCounts? counts,
    CompareError? error,
  }) {
    final result = create();
    if (script != null) result.script = script;
    if (readAt != null) result.readAt = readAt;
    if (counts != null) result.counts = counts;
    if (error != null) result.error = error;
    return result;
  }

  BuildSyncScriptResponse._();

  factory BuildSyncScriptResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory BuildSyncScriptResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BuildSyncScriptResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'script')
    ..aOM<$3.Timestamp>(2, _omitFieldNames ? '' : 'readAt',
        subBuilder: $3.Timestamp.create)
    ..aOM<PairCounts>(3, _omitFieldNames ? '' : 'counts',
        subBuilder: PairCounts.create)
    ..aOM<CompareError>(4, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BuildSyncScriptResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BuildSyncScriptResponse copyWith(
          void Function(BuildSyncScriptResponse) updates) =>
      super.copyWith((message) => updates(message as BuildSyncScriptResponse))
          as BuildSyncScriptResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BuildSyncScriptResponse create() => BuildSyncScriptResponse._();
  @$core.override
  BuildSyncScriptResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static BuildSyncScriptResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BuildSyncScriptResponse>(create);
  static BuildSyncScriptResponse? _defaultInstance;

  /// Script text; a user export, not stored by core.
  @$pb.TagNumber(1)
  $core.String get script => $_getSZ(0);
  @$pb.TagNumber(1)
  set script($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasScript() => $_has(0);
  @$pb.TagNumber(1)
  void clearScript() => $_clearField(1);

  /// "values as read at" time.
  @$pb.TagNumber(2)
  $3.Timestamp get readAt => $_getN(1);
  @$pb.TagNumber(2)
  set readAt($3.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasReadAt() => $_has(1);
  @$pb.TagNumber(2)
  void clearReadAt() => $_clearField(2);
  @$pb.TagNumber(2)
  $3.Timestamp ensureReadAt() => $_ensure(1);

  /// Statement counts per kind.
  @$pb.TagNumber(3)
  PairCounts get counts => $_getN(2);
  @$pb.TagNumber(3)
  set counts(PairCounts value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasCounts() => $_has(2);
  @$pb.TagNumber(3)
  void clearCounts() => $_clearField(3);
  @$pb.TagNumber(3)
  PairCounts ensureCounts() => $_ensure(2);

  /// Set on failure.
  @$pb.TagNumber(4)
  CompareError get error => $_getN(3);
  @$pb.TagNumber(4)
  set error(CompareError value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasError() => $_has(3);
  @$pb.TagNumber(4)
  void clearError() => $_clearField(4);
  @$pb.TagNumber(4)
  CompareError ensureError() => $_ensure(3);
}

/// ApplySyncRequest applies a plan.
class ApplySyncRequest extends $pb.GeneratedMessage {
  factory ApplySyncRequest({
    $core.String? diffId,
    $core.Iterable<SyncSelection>? selections,
    SyncDirection? direction,
    $core.bool? dryRun,
    $core.bool? includeDeletes,
    $core.bool? confirmed,
    $core.int? batchSize,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    if (selections != null) result.selections.addAll(selections);
    if (direction != null) result.direction = direction;
    if (dryRun != null) result.dryRun = dryRun;
    if (includeDeletes != null) result.includeDeletes = includeDeletes;
    if (confirmed != null) result.confirmed = confirmed;
    if (batchSize != null) result.batchSize = batchSize;
    return result;
  }

  ApplySyncRequest._();

  factory ApplySyncRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ApplySyncRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplySyncRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..pPM<SyncSelection>(2, _omitFieldNames ? '' : 'selections',
        subBuilder: SyncSelection.create)
    ..aE<SyncDirection>(3, _omitFieldNames ? '' : 'direction',
        enumValues: SyncDirection.values)
    ..aOB(4, _omitFieldNames ? '' : 'dryRun')
    ..aOB(5, _omitFieldNames ? '' : 'includeDeletes')
    ..aOB(6, _omitFieldNames ? '' : 'confirmed')
    ..aI(7, _omitFieldNames ? '' : 'batchSize', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplySyncRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplySyncRequest copyWith(void Function(ApplySyncRequest) updates) =>
      super.copyWith((message) => updates(message as ApplySyncRequest))
          as ApplySyncRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ApplySyncRequest create() => ApplySyncRequest._();
  @$core.override
  ApplySyncRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ApplySyncRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApplySyncRequest>(create);
  static ApplySyncRequest? _defaultInstance;

  /// Diff id.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);

  /// Selections.
  @$pb.TagNumber(2)
  $pb.PbList<SyncSelection> get selections => $_getList(1);

  /// Direction.
  @$pb.TagNumber(3)
  SyncDirection get direction => $_getN(2);
  @$pb.TagNumber(3)
  set direction(SyncDirection value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDirection() => $_has(2);
  @$pb.TagNumber(3)
  void clearDirection() => $_clearField(3);

  /// Count only, change nothing.
  @$pb.TagNumber(4)
  $core.bool get dryRun => $_getBF(3);
  @$pb.TagNumber(4)
  set dryRun($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDryRun() => $_has(3);
  @$pb.TagNumber(4)
  void clearDryRun() => $_clearField(4);

  /// Allow DELETE.
  @$pb.TagNumber(5)
  $core.bool get includeDeletes => $_getBF(4);
  @$pb.TagNumber(5)
  set includeDeletes($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasIncludeDeletes() => $_has(4);
  @$pb.TagNumber(5)
  void clearIncludeDeletes() => $_clearField(5);

  /// Confirms production and deletes.
  @$pb.TagNumber(6)
  $core.bool get confirmed => $_getBF(5);
  @$pb.TagNumber(6)
  set confirmed($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasConfirmed() => $_has(5);
  @$pb.TagNumber(6)
  void clearConfirmed() => $_clearField(6);

  /// Rows per transaction; 0 uses 1,000.
  @$pb.TagNumber(7)
  $core.int get batchSize => $_getIZ(6);
  @$pb.TagNumber(7)
  set batchSize($core.int value) => $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasBatchSize() => $_has(6);
  @$pb.TagNumber(7)
  void clearBatchSize() => $_clearField(7);
}

enum ApplySyncResponse_Event { progress, result, error, notSet }

/// ApplySyncResponse is one event of the apply stream.
class ApplySyncResponse extends $pb.GeneratedMessage {
  factory ApplySyncResponse({
    ApplySyncProgress? progress,
    ApplySyncResult? result,
    CompareError? error,
  }) {
    final result$ = create();
    if (progress != null) result$.progress = progress;
    if (result != null) result$.result = result;
    if (error != null) result$.error = error;
    return result$;
  }

  ApplySyncResponse._();

  factory ApplySyncResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ApplySyncResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ApplySyncResponse_Event>
      _ApplySyncResponse_EventByTag = {
    1: ApplySyncResponse_Event.progress,
    2: ApplySyncResponse_Event.result,
    3: ApplySyncResponse_Event.error,
    0: ApplySyncResponse_Event.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplySyncResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3])
    ..aOM<ApplySyncProgress>(1, _omitFieldNames ? '' : 'progress',
        subBuilder: ApplySyncProgress.create)
    ..aOM<ApplySyncResult>(2, _omitFieldNames ? '' : 'result',
        subBuilder: ApplySyncResult.create)
    ..aOM<CompareError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplySyncResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplySyncResponse copyWith(void Function(ApplySyncResponse) updates) =>
      super.copyWith((message) => updates(message as ApplySyncResponse))
          as ApplySyncResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ApplySyncResponse create() => ApplySyncResponse._();
  @$core.override
  ApplySyncResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ApplySyncResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApplySyncResponse>(create);
  static ApplySyncResponse? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  ApplySyncResponse_Event whichEvent() =>
      _ApplySyncResponse_EventByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearEvent() => $_clearField($_whichOneof(0));

  /// Progress.
  @$pb.TagNumber(1)
  ApplySyncProgress get progress => $_getN(0);
  @$pb.TagNumber(1)
  set progress(ApplySyncProgress value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProgress() => $_has(0);
  @$pb.TagNumber(1)
  void clearProgress() => $_clearField(1);
  @$pb.TagNumber(1)
  ApplySyncProgress ensureProgress() => $_ensure(0);

  /// Final result.
  @$pb.TagNumber(2)
  ApplySyncResult get result => $_getN(1);
  @$pb.TagNumber(2)
  set result(ApplySyncResult value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasResult() => $_has(1);
  @$pb.TagNumber(2)
  void clearResult() => $_clearField(2);
  @$pb.TagNumber(2)
  ApplySyncResult ensureResult() => $_ensure(1);

  /// The apply failed.
  @$pb.TagNumber(3)
  CompareError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(CompareError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  CompareError ensureError() => $_ensure(2);
}

/// ApplySyncProgress reports committed rows.
class ApplySyncProgress extends $pb.GeneratedMessage {
  factory ApplySyncProgress({
    $fixnum.Int64? committed,
    $fixnum.Int64? total,
  }) {
    final result = create();
    if (committed != null) result.committed = committed;
    if (total != null) result.total = total;
    return result;
  }

  ApplySyncProgress._();

  factory ApplySyncProgress.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ApplySyncProgress.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplySyncProgress',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'committed', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'total', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplySyncProgress clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplySyncProgress copyWith(void Function(ApplySyncProgress) updates) =>
      super.copyWith((message) => updates(message as ApplySyncProgress))
          as ApplySyncProgress;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ApplySyncProgress create() => ApplySyncProgress._();
  @$core.override
  ApplySyncProgress createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ApplySyncProgress getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApplySyncProgress>(create);
  static ApplySyncProgress? _defaultInstance;

  /// Rows committed so far.
  @$pb.TagNumber(1)
  $fixnum.Int64 get committed => $_getI64(0);
  @$pb.TagNumber(1)
  set committed($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCommitted() => $_has(0);
  @$pb.TagNumber(1)
  void clearCommitted() => $_clearField(1);

  /// Rows in the plan.
  @$pb.TagNumber(2)
  $fixnum.Int64 get total => $_getI64(1);
  @$pb.TagNumber(2)
  set total($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTotal() => $_has(1);
  @$pb.TagNumber(2)
  void clearTotal() => $_clearField(2);
}

/// ApplySyncResult ends an apply.
class ApplySyncResult extends $pb.GeneratedMessage {
  factory ApplySyncResult({
    $fixnum.Int64? inserted,
    $fixnum.Int64? updated,
    $fixnum.Int64? deleted,
    $fixnum.Int64? conflicts,
    $core.Iterable<KeyValues>? conflictKeys,
  }) {
    final result = create();
    if (inserted != null) result.inserted = inserted;
    if (updated != null) result.updated = updated;
    if (deleted != null) result.deleted = deleted;
    if (conflicts != null) result.conflicts = conflicts;
    if (conflictKeys != null) result.conflictKeys.addAll(conflictKeys);
    return result;
  }

  ApplySyncResult._();

  factory ApplySyncResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ApplySyncResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplySyncResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'inserted', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'updated', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'deleted', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'conflicts', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..pPM<KeyValues>(5, _omitFieldNames ? '' : 'conflictKeys',
        subBuilder: KeyValues.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplySyncResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplySyncResult copyWith(void Function(ApplySyncResult) updates) =>
      super.copyWith((message) => updates(message as ApplySyncResult))
          as ApplySyncResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ApplySyncResult create() => ApplySyncResult._();
  @$core.override
  ApplySyncResult createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ApplySyncResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApplySyncResult>(create);
  static ApplySyncResult? _defaultInstance;

  /// Rows inserted.
  @$pb.TagNumber(1)
  $fixnum.Int64 get inserted => $_getI64(0);
  @$pb.TagNumber(1)
  set inserted($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasInserted() => $_has(0);
  @$pb.TagNumber(1)
  void clearInserted() => $_clearField(1);

  /// Rows updated.
  @$pb.TagNumber(2)
  $fixnum.Int64 get updated => $_getI64(1);
  @$pb.TagNumber(2)
  set updated($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUpdated() => $_has(1);
  @$pb.TagNumber(2)
  void clearUpdated() => $_clearField(2);

  /// Rows deleted.
  @$pb.TagNumber(3)
  $fixnum.Int64 get deleted => $_getI64(2);
  @$pb.TagNumber(3)
  set deleted($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDeleted() => $_has(2);
  @$pb.TagNumber(3)
  void clearDeleted() => $_clearField(3);

  /// Rows skipped as CONFLICT.
  @$pb.TagNumber(4)
  $fixnum.Int64 get conflicts => $_getI64(3);
  @$pb.TagNumber(4)
  set conflicts($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasConflicts() => $_has(3);
  @$pb.TagNumber(4)
  void clearConflicts() => $_clearField(4);

  /// Keys of the first conflicts, capped.
  @$pb.TagNumber(5)
  $pb.PbList<KeyValues> get conflictKeys => $_getList(4);
}

/// CloseDiffRequest names a diff.
class CloseDiffRequest extends $pb.GeneratedMessage {
  factory CloseDiffRequest({
    $core.String? diffId,
  }) {
    final result = create();
    if (diffId != null) result.diffId = diffId;
    return result;
  }

  CloseDiffRequest._();

  factory CloseDiffRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CloseDiffRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CloseDiffRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'diffId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CloseDiffRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CloseDiffRequest copyWith(void Function(CloseDiffRequest) updates) =>
      super.copyWith((message) => updates(message as CloseDiffRequest))
          as CloseDiffRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CloseDiffRequest create() => CloseDiffRequest._();
  @$core.override
  CloseDiffRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CloseDiffRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CloseDiffRequest>(create);
  static CloseDiffRequest? _defaultInstance;

  /// Diff id.
  @$pb.TagNumber(1)
  $core.String get diffId => $_getSZ(0);
  @$pb.TagNumber(1)
  set diffId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDiffId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDiffId() => $_clearField(1);
}

/// CloseDiffResponse has no fields.
class CloseDiffResponse extends $pb.GeneratedMessage {
  factory CloseDiffResponse() => create();

  CloseDiffResponse._();

  factory CloseDiffResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CloseDiffResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CloseDiffResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CloseDiffResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CloseDiffResponse copyWith(void Function(CloseDiffResponse) updates) =>
      super.copyWith((message) => updates(message as CloseDiffResponse))
          as CloseDiffResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CloseDiffResponse create() => CloseDiffResponse._();
  @$core.override
  CloseDiffResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CloseDiffResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CloseDiffResponse>(create);
  static CloseDiffResponse? _defaultInstance;
}

/// PreflightRequest carries the parts of a SYNC spec that the checks need.
class PreflightRequest extends $pb.GeneratedMessage {
  factory PreflightRequest({
    $core.String? sourceConnectionId,
    $core.String? targetConnectionId,
    $core.Iterable<$2.TableRef>? tables,
    $core.Iterable<TablePair>? mapping,
    $core.String? jobId,
  }) {
    final result = create();
    if (sourceConnectionId != null)
      result.sourceConnectionId = sourceConnectionId;
    if (targetConnectionId != null)
      result.targetConnectionId = targetConnectionId;
    if (tables != null) result.tables.addAll(tables);
    if (mapping != null) result.mapping.addAll(mapping);
    if (jobId != null) result.jobId = jobId;
    return result;
  }

  PreflightRequest._();

  factory PreflightRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PreflightRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PreflightRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sourceConnectionId')
    ..aOS(2, _omitFieldNames ? '' : 'targetConnectionId')
    ..pPM<$2.TableRef>(3, _omitFieldNames ? '' : 'tables',
        subBuilder: $2.TableRef.create)
    ..pPM<TablePair>(4, _omitFieldNames ? '' : 'mapping',
        subBuilder: TablePair.create)
    ..aOS(5, _omitFieldNames ? '' : 'jobId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreflightRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreflightRequest copyWith(void Function(PreflightRequest) updates) =>
      super.copyWith((message) => updates(message as PreflightRequest))
          as PreflightRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreflightRequest create() => PreflightRequest._();
  @$core.override
  PreflightRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PreflightRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PreflightRequest>(create);
  static PreflightRequest? _defaultInstance;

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

  /// Tables to sync, as source references.
  @$pb.TagNumber(3)
  $pb.PbList<$2.TableRef> get tables => $_getList(2);

  /// Column mappings and ignored columns per table.
  @$pb.TagNumber(4)
  $pb.PbList<TablePair> get mapping => $_getList(3);

  /// Job id when checking an existing job; empty for a new one.
  @$pb.TagNumber(5)
  $core.String get jobId => $_getSZ(4);
  @$pb.TagNumber(5)
  set jobId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasJobId() => $_has(4);
  @$pb.TagNumber(5)
  void clearJobId() => $_clearField(5);
}

/// PreflightCheck is one check.
class PreflightCheck extends $pb.GeneratedMessage {
  factory PreflightCheck({
    $core.String? name,
    PreflightSeverity? severity,
    $core.String? message,
    $core.String? fix,
  }) {
    final result = create();
    if (name != null) result.name = name;
    if (severity != null) result.severity = severity;
    if (message != null) result.message = message;
    if (fix != null) result.fix = fix;
    return result;
  }

  PreflightCheck._();

  factory PreflightCheck.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PreflightCheck.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PreflightCheck',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aE<PreflightSeverity>(2, _omitFieldNames ? '' : 'severity',
        enumValues: PreflightSeverity.values)
    ..aOS(3, _omitFieldNames ? '' : 'message')
    ..aOS(4, _omitFieldNames ? '' : 'fix')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreflightCheck clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreflightCheck copyWith(void Function(PreflightCheck) updates) =>
      super.copyWith((message) => updates(message as PreflightCheck))
          as PreflightCheck;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreflightCheck create() => PreflightCheck._();
  @$core.override
  PreflightCheck createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PreflightCheck getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PreflightCheck>(create);
  static PreflightCheck? _defaultInstance;

  /// Stable name, for example "wal_level" or "replica_identity".
  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  /// Result.
  @$pb.TagNumber(2)
  PreflightSeverity get severity => $_getN(1);
  @$pb.TagNumber(2)
  set severity(PreflightSeverity value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSeverity() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeverity() => $_clearField(2);

  /// What was found.
  @$pb.TagNumber(3)
  $core.String get message => $_getSZ(2);
  @$pb.TagNumber(3)
  set message($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessage() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessage() => $_clearField(3);

  /// The fix, with provider-specific text where known.
  @$pb.TagNumber(4)
  $core.String get fix => $_getSZ(3);
  @$pb.TagNumber(4)
  set fix($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFix() => $_has(3);
  @$pb.TagNumber(4)
  void clearFix() => $_clearField(4);
}

/// OrphanSlot is a queravue slot or publication no job owns.
class OrphanSlot extends $pb.GeneratedMessage {
  factory OrphanSlot({
    $core.String? name,
    $fixnum.Int64? retainedBytes,
  }) {
    final result = create();
    if (name != null) result.name = name;
    if (retainedBytes != null) result.retainedBytes = retainedBytes;
    return result;
  }

  OrphanSlot._();

  factory OrphanSlot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory OrphanSlot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OrphanSlot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'retainedBytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OrphanSlot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OrphanSlot copyWith(void Function(OrphanSlot) updates) =>
      super.copyWith((message) => updates(message as OrphanSlot)) as OrphanSlot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static OrphanSlot create() => OrphanSlot._();
  @$core.override
  OrphanSlot createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static OrphanSlot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<OrphanSlot>(create);
  static OrphanSlot? _defaultInstance;

  /// Slot name.
  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  /// Retained WAL in bytes.
  @$pb.TagNumber(2)
  $fixnum.Int64 get retainedBytes => $_getI64(1);
  @$pb.TagNumber(2)
  set retainedBytes($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRetainedBytes() => $_has(1);
  @$pb.TagNumber(2)
  void clearRetainedBytes() => $_clearField(2);
}

/// PreflightResponse lists the checks.
class PreflightResponse extends $pb.GeneratedMessage {
  factory PreflightResponse({
    $core.Iterable<PreflightCheck>? checks,
    $core.Iterable<OrphanSlot>? orphans,
    $core.Iterable<$core.String>? willCreate,
    CompareError? error,
  }) {
    final result = create();
    if (checks != null) result.checks.addAll(checks);
    if (orphans != null) result.orphans.addAll(orphans);
    if (willCreate != null) result.willCreate.addAll(willCreate);
    if (error != null) result.error = error;
    return result;
  }

  PreflightResponse._();

  factory PreflightResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PreflightResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PreflightResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<PreflightCheck>(1, _omitFieldNames ? '' : 'checks',
        subBuilder: PreflightCheck.create)
    ..pPM<OrphanSlot>(2, _omitFieldNames ? '' : 'orphans',
        subBuilder: OrphanSlot.create)
    ..pPS(3, _omitFieldNames ? '' : 'willCreate')
    ..aOM<CompareError>(4, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreflightResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreflightResponse copyWith(void Function(PreflightResponse) updates) =>
      super.copyWith((message) => updates(message as PreflightResponse))
          as PreflightResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreflightResponse create() => PreflightResponse._();
  @$core.override
  PreflightResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PreflightResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PreflightResponse>(create);
  static PreflightResponse? _defaultInstance;

  /// Checks in order.
  @$pb.TagNumber(1)
  $pb.PbList<PreflightCheck> get checks => $_getList(0);

  /// Slots no job owns.
  @$pb.TagNumber(2)
  $pb.PbList<OrphanSlot> get orphans => $_getList(1);

  /// Exactly what will be created on the source.
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get willCreate => $_getList(2);

  /// Set on failure.
  @$pb.TagNumber(4)
  CompareError get error => $_getN(3);
  @$pb.TagNumber(4)
  set error(CompareError value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasError() => $_has(3);
  @$pb.TagNumber(4)
  void clearError() => $_clearField(4);
  @$pb.TagNumber(4)
  CompareError ensureError() => $_ensure(3);
}

/// GetSyncStatusRequest names a job.
class GetSyncStatusRequest extends $pb.GeneratedMessage {
  factory GetSyncStatusRequest({
    $core.String? jobId,
  }) {
    final result = create();
    if (jobId != null) result.jobId = jobId;
    return result;
  }

  GetSyncStatusRequest._();

  factory GetSyncStatusRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetSyncStatusRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetSyncStatusRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'jobId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSyncStatusRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSyncStatusRequest copyWith(void Function(GetSyncStatusRequest) updates) =>
      super.copyWith((message) => updates(message as GetSyncStatusRequest))
          as GetSyncStatusRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetSyncStatusRequest create() => GetSyncStatusRequest._();
  @$core.override
  GetSyncStatusRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetSyncStatusRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetSyncStatusRequest>(create);
  static GetSyncStatusRequest? _defaultInstance;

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

/// GetSyncStatusResponse is a live status line.
class GetSyncStatusResponse extends $pb.GeneratedMessage {
  factory GetSyncStatusResponse({
    SyncPhase? phase,
    $core.double? changesPerSecond,
    $core.double? lagSeconds,
    $fixnum.Int64? retainedBytes,
    $core.String? checkpoint,
    $3.Timestamp? checkpointAt,
    $fixnum.Int64? skippedDeletes,
    $fixnum.Int64? copiedRows,
    $fixnum.Int64? copyTotalRows,
    CompareError? error,
    $core.bool? holdsSlot,
    $core.bool? retainedUnknown,
    $3.Timestamp? retainedReadAt,
  }) {
    final result = create();
    if (phase != null) result.phase = phase;
    if (changesPerSecond != null) result.changesPerSecond = changesPerSecond;
    if (lagSeconds != null) result.lagSeconds = lagSeconds;
    if (retainedBytes != null) result.retainedBytes = retainedBytes;
    if (checkpoint != null) result.checkpoint = checkpoint;
    if (checkpointAt != null) result.checkpointAt = checkpointAt;
    if (skippedDeletes != null) result.skippedDeletes = skippedDeletes;
    if (copiedRows != null) result.copiedRows = copiedRows;
    if (copyTotalRows != null) result.copyTotalRows = copyTotalRows;
    if (error != null) result.error = error;
    if (holdsSlot != null) result.holdsSlot = holdsSlot;
    if (retainedUnknown != null) result.retainedUnknown = retainedUnknown;
    if (retainedReadAt != null) result.retainedReadAt = retainedReadAt;
    return result;
  }

  GetSyncStatusResponse._();

  factory GetSyncStatusResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetSyncStatusResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetSyncStatusResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<SyncPhase>(1, _omitFieldNames ? '' : 'phase',
        enumValues: SyncPhase.values)
    ..aD(2, _omitFieldNames ? '' : 'changesPerSecond')
    ..aD(3, _omitFieldNames ? '' : 'lagSeconds')
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'retainedBytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(5, _omitFieldNames ? '' : 'checkpoint')
    ..aOM<$3.Timestamp>(6, _omitFieldNames ? '' : 'checkpointAt',
        subBuilder: $3.Timestamp.create)
    ..a<$fixnum.Int64>(
        7, _omitFieldNames ? '' : 'skippedDeletes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        8, _omitFieldNames ? '' : 'copiedRows', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        9, _omitFieldNames ? '' : 'copyTotalRows', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<CompareError>(10, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..aOB(11, _omitFieldNames ? '' : 'holdsSlot')
    ..aOB(12, _omitFieldNames ? '' : 'retainedUnknown')
    ..aOM<$3.Timestamp>(13, _omitFieldNames ? '' : 'retainedReadAt',
        subBuilder: $3.Timestamp.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSyncStatusResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetSyncStatusResponse copyWith(
          void Function(GetSyncStatusResponse) updates) =>
      super.copyWith((message) => updates(message as GetSyncStatusResponse))
          as GetSyncStatusResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetSyncStatusResponse create() => GetSyncStatusResponse._();
  @$core.override
  GetSyncStatusResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetSyncStatusResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetSyncStatusResponse>(create);
  static GetSyncStatusResponse? _defaultInstance;

  /// Phase.
  @$pb.TagNumber(1)
  SyncPhase get phase => $_getN(0);
  @$pb.TagNumber(1)
  set phase(SyncPhase value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPhase() => $_has(0);
  @$pb.TagNumber(1)
  void clearPhase() => $_clearField(1);

  /// Changes applied per second.
  @$pb.TagNumber(2)
  $core.double get changesPerSecond => $_getN(1);
  @$pb.TagNumber(2)
  set changesPerSecond($core.double value) => $_setDouble(1, value);
  @$pb.TagNumber(2)
  $core.bool hasChangesPerSecond() => $_has(1);
  @$pb.TagNumber(2)
  void clearChangesPerSecond() => $_clearField(2);

  /// Source commit time to target commit time.
  @$pb.TagNumber(3)
  $core.double get lagSeconds => $_getN(2);
  @$pb.TagNumber(3)
  set lagSeconds($core.double value) => $_setDouble(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLagSeconds() => $_has(2);
  @$pb.TagNumber(3)
  void clearLagSeconds() => $_clearField(3);

  /// WAL the source retains for this job; 0 for engines without it.
  @$pb.TagNumber(4)
  $fixnum.Int64 get retainedBytes => $_getI64(3);
  @$pb.TagNumber(4)
  set retainedBytes($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRetainedBytes() => $_has(3);
  @$pb.TagNumber(4)
  void clearRetainedBytes() => $_clearField(4);

  /// Opaque checkpoint of the last committed source transaction.
  @$pb.TagNumber(5)
  $core.String get checkpoint => $_getSZ(4);
  @$pb.TagNumber(5)
  set checkpoint($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasCheckpoint() => $_has(4);
  @$pb.TagNumber(5)
  void clearCheckpoint() => $_clearField(5);

  /// When the checkpoint was stored.
  @$pb.TagNumber(6)
  $3.Timestamp get checkpointAt => $_getN(5);
  @$pb.TagNumber(6)
  set checkpointAt($3.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasCheckpointAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearCheckpointAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $3.Timestamp ensureCheckpointAt() => $_ensure(5);

  /// Deletes and truncates skipped because replay is off.
  @$pb.TagNumber(7)
  $fixnum.Int64 get skippedDeletes => $_getI64(6);
  @$pb.TagNumber(7)
  set skippedDeletes($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasSkippedDeletes() => $_has(6);
  @$pb.TagNumber(7)
  void clearSkippedDeletes() => $_clearField(7);

  /// Rows copied and rows to copy during the initial copy.
  @$pb.TagNumber(8)
  $fixnum.Int64 get copiedRows => $_getI64(7);
  @$pb.TagNumber(8)
  set copiedRows($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasCopiedRows() => $_has(7);
  @$pb.TagNumber(8)
  void clearCopiedRows() => $_clearField(8);

  /// Rows to copy; 0 when unknown.
  @$pb.TagNumber(9)
  $fixnum.Int64 get copyTotalRows => $_getI64(8);
  @$pb.TagNumber(9)
  set copyTotalRows($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasCopyTotalRows() => $_has(8);
  @$pb.TagNumber(9)
  void clearCopyTotalRows() => $_clearField(9);

  /// Why the job needs attention or failed.
  @$pb.TagNumber(10)
  CompareError get error => $_getN(9);
  @$pb.TagNumber(10)
  set error(CompareError value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasError() => $_has(9);
  @$pb.TagNumber(10)
  void clearError() => $_clearField(10);
  @$pb.TagNumber(10)
  CompareError ensureError() => $_ensure(9);

  /// The job is stopped and its PostgreSQL slot still exists.
  @$pb.TagNumber(11)
  $core.bool get holdsSlot => $_getBF(10);
  @$pb.TagNumber(11)
  set holdsSlot($core.bool value) => $_setBool(10, value);
  @$pb.TagNumber(11)
  $core.bool hasHoldsSlot() => $_has(10);
  @$pb.TagNumber(11)
  void clearHoldsSlot() => $_clearField(11);

  /// retained_bytes of a stopped job could not be read; unknown, not 0.
  @$pb.TagNumber(12)
  $core.bool get retainedUnknown => $_getBF(11);
  @$pb.TagNumber(12)
  set retainedUnknown($core.bool value) => $_setBool(11, value);
  @$pb.TagNumber(12)
  $core.bool hasRetainedUnknown() => $_has(11);
  @$pb.TagNumber(12)
  void clearRetainedUnknown() => $_clearField(12);

  /// When retained_bytes of a stopped job was read from the source.
  @$pb.TagNumber(13)
  $3.Timestamp get retainedReadAt => $_getN(12);
  @$pb.TagNumber(13)
  set retainedReadAt($3.Timestamp value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasRetainedReadAt() => $_has(12);
  @$pb.TagNumber(13)
  void clearRetainedReadAt() => $_clearField(13);
  @$pb.TagNumber(13)
  $3.Timestamp ensureRetainedReadAt() => $_ensure(12);
}

/// DropSlotRequest names a job.
class DropSlotRequest extends $pb.GeneratedMessage {
  factory DropSlotRequest({
    $core.String? jobId,
    $core.bool? confirmed,
  }) {
    final result = create();
    if (jobId != null) result.jobId = jobId;
    if (confirmed != null) result.confirmed = confirmed;
    return result;
  }

  DropSlotRequest._();

  factory DropSlotRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DropSlotRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DropSlotRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'jobId')
    ..aOB(2, _omitFieldNames ? '' : 'confirmed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropSlotRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropSlotRequest copyWith(void Function(DropSlotRequest) updates) =>
      super.copyWith((message) => updates(message as DropSlotRequest))
          as DropSlotRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DropSlotRequest create() => DropSlotRequest._();
  @$core.override
  DropSlotRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DropSlotRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DropSlotRequest>(create);
  static DropSlotRequest? _defaultInstance;

  /// Job id.
  @$pb.TagNumber(1)
  $core.String get jobId => $_getSZ(0);
  @$pb.TagNumber(1)
  set jobId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasJobId() => $_has(0);
  @$pb.TagNumber(1)
  void clearJobId() => $_clearField(1);

  /// Confirms the drop.
  @$pb.TagNumber(2)
  $core.bool get confirmed => $_getBF(1);
  @$pb.TagNumber(2)
  set confirmed($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConfirmed() => $_has(1);
  @$pb.TagNumber(2)
  void clearConfirmed() => $_clearField(2);
}

/// DropSlotResponse reports the drop.
class DropSlotResponse extends $pb.GeneratedMessage {
  factory DropSlotResponse({
    $core.bool? dropped,
    CompareError? error,
  }) {
    final result = create();
    if (dropped != null) result.dropped = dropped;
    if (error != null) result.error = error;
    return result;
  }

  DropSlotResponse._();

  factory DropSlotResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DropSlotResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DropSlotResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'dropped')
    ..aOM<CompareError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropSlotResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropSlotResponse copyWith(void Function(DropSlotResponse) updates) =>
      super.copyWith((message) => updates(message as DropSlotResponse))
          as DropSlotResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DropSlotResponse create() => DropSlotResponse._();
  @$core.override
  DropSlotResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DropSlotResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DropSlotResponse>(create);
  static DropSlotResponse? _defaultInstance;

  /// True when the slot and publication are gone.
  @$pb.TagNumber(1)
  $core.bool get dropped => $_getBF(0);
  @$pb.TagNumber(1)
  set dropped($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDropped() => $_has(0);
  @$pb.TagNumber(1)
  void clearDropped() => $_clearField(1);

  /// Set on failure.
  @$pb.TagNumber(2)
  CompareError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(CompareError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  CompareError ensureError() => $_ensure(1);
}

/// DropOrphanRequest names an orphan that Preflight listed.
class DropOrphanRequest extends $pb.GeneratedMessage {
  factory DropOrphanRequest({
    $core.String? sourceConnectionId,
    $core.String? name,
    $core.bool? confirmed,
    $core.bool? productionConfirmed,
    $core.String? sourceRevision,
    $core.bool? forgetMissing,
  }) {
    final result = create();
    if (sourceConnectionId != null)
      result.sourceConnectionId = sourceConnectionId;
    if (name != null) result.name = name;
    if (confirmed != null) result.confirmed = confirmed;
    if (productionConfirmed != null)
      result.productionConfirmed = productionConfirmed;
    if (sourceRevision != null) result.sourceRevision = sourceRevision;
    if (forgetMissing != null) result.forgetMissing = forgetMissing;
    return result;
  }

  DropOrphanRequest._();

  factory DropOrphanRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DropOrphanRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DropOrphanRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sourceConnectionId')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOB(3, _omitFieldNames ? '' : 'confirmed')
    ..aOB(4, _omitFieldNames ? '' : 'productionConfirmed')
    ..aOS(5, _omitFieldNames ? '' : 'sourceRevision')
    ..aOB(6, _omitFieldNames ? '' : 'forgetMissing')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropOrphanRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropOrphanRequest copyWith(void Function(DropOrphanRequest) updates) =>
      super.copyWith((message) => updates(message as DropOrphanRequest))
          as DropOrphanRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DropOrphanRequest create() => DropOrphanRequest._();
  @$core.override
  DropOrphanRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DropOrphanRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DropOrphanRequest>(create);
  static DropOrphanRequest? _defaultInstance;

  /// Source connection the orphan was listed for.
  @$pb.TagNumber(1)
  $core.String get sourceConnectionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sourceConnectionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSourceConnectionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSourceConnectionId() => $_clearField(1);

  /// Slot or publication name, starting with queravue_.
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// Confirms the drop.
  @$pb.TagNumber(3)
  $core.bool get confirmed => $_getBF(2);
  @$pb.TagNumber(3)
  set confirmed($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasConfirmed() => $_has(2);
  @$pb.TagNumber(3)
  void clearConfirmed() => $_clearField(3);

  /// Confirms the drop on a connection flagged production; needed after confirmed.
  @$pb.TagNumber(4)
  $core.bool get productionConfirmed => $_getBF(3);
  @$pb.TagNumber(4)
  set productionConfirmed($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasProductionConfirmed() => $_has(3);
  @$pb.TagNumber(4)
  void clearProductionConfirmed() => $_clearField(4);

  /// source_revision from the response that asked for confirmation; a confirmation for another revision is refused.
  @$pb.TagNumber(5)
  $core.String get sourceRevision => $_getSZ(4);
  @$pb.TagNumber(5)
  set sourceRevision($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSourceRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearSourceRevision() => $_clearField(5);

  /// Forgets the record of a name the source no longer holds; the source is not changed. Needs source_revision.
  @$pb.TagNumber(6)
  $core.bool get forgetMissing => $_getBF(5);
  @$pb.TagNumber(6)
  set forgetMissing($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasForgetMissing() => $_has(5);
  @$pb.TagNumber(6)
  void clearForgetMissing() => $_clearField(6);
}

/// DropOrphanResponse reports the drop, or what the next confirmation is about.
class DropOrphanResponse extends $pb.GeneratedMessage {
  factory DropOrphanResponse({
    $core.bool? dropped,
    CompareError? error,
    $fixnum.Int64? retainedBytes,
    $core.bool? production,
    $core.String? sourceRevision,
    $core.bool? missing,
    $core.bool? forgotten,
  }) {
    final result = create();
    if (dropped != null) result.dropped = dropped;
    if (error != null) result.error = error;
    if (retainedBytes != null) result.retainedBytes = retainedBytes;
    if (production != null) result.production = production;
    if (sourceRevision != null) result.sourceRevision = sourceRevision;
    if (missing != null) result.missing = missing;
    if (forgotten != null) result.forgotten = forgotten;
    return result;
  }

  DropOrphanResponse._();

  factory DropOrphanResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DropOrphanResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DropOrphanResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'dropped')
    ..aOM<CompareError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: CompareError.create)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'retainedBytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(4, _omitFieldNames ? '' : 'production')
    ..aOS(5, _omitFieldNames ? '' : 'sourceRevision')
    ..aOB(6, _omitFieldNames ? '' : 'missing')
    ..aOB(7, _omitFieldNames ? '' : 'forgotten')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropOrphanResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropOrphanResponse copyWith(void Function(DropOrphanResponse) updates) =>
      super.copyWith((message) => updates(message as DropOrphanResponse))
          as DropOrphanResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DropOrphanResponse create() => DropOrphanResponse._();
  @$core.override
  DropOrphanResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DropOrphanResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DropOrphanResponse>(create);
  static DropOrphanResponse? _defaultInstance;

  /// True when the slot and publication are gone.
  @$pb.TagNumber(1)
  $core.bool get dropped => $_getBF(0);
  @$pb.TagNumber(1)
  set dropped($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDropped() => $_has(0);
  @$pb.TagNumber(1)
  void clearDropped() => $_clearField(1);

  /// Set on failure or when a confirmation is required.
  @$pb.TagNumber(2)
  CompareError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(CompareError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  CompareError ensureError() => $_ensure(1);

  /// WAL the slot retains, read before the drop.
  @$pb.TagNumber(3)
  $fixnum.Int64 get retainedBytes => $_getI64(2);
  @$pb.TagNumber(3)
  set retainedBytes($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRetainedBytes() => $_has(2);
  @$pb.TagNumber(3)
  void clearRetainedBytes() => $_clearField(3);

  /// The source connection is flagged production.
  @$pb.TagNumber(4)
  $core.bool get production => $_getBF(3);
  @$pb.TagNumber(4)
  set production($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasProduction() => $_has(3);
  @$pb.TagNumber(4)
  void clearProduction() => $_clearField(4);

  /// Identifies the saved source connection as inspected; send it back with each confirmation.
  @$pb.TagNumber(5)
  $core.String get sourceRevision => $_getSZ(4);
  @$pb.TagNumber(5)
  set sourceRevision($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSourceRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearSourceRevision() => $_clearField(5);

  /// The source holds neither a slot nor a publication under this name; any record is kept.
  @$pb.TagNumber(6)
  $core.bool get missing => $_getBF(5);
  @$pb.TagNumber(6)
  set missing($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasMissing() => $_has(5);
  @$pb.TagNumber(6)
  void clearMissing() => $_clearField(6);

  /// The record was forgotten after forget_missing; nothing on the source changed.
  @$pb.TagNumber(7)
  $core.bool get forgotten => $_getBF(6);
  @$pb.TagNumber(7)
  set forgotten($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasForgotten() => $_has(6);
  @$pb.TagNumber(7)
  void clearForgotten() => $_clearField(7);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
