// This is a generated file - do not edit.
//
// Generated from queravue/v1/dashboard.proto.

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
    as $2;

import 'dashboard.pbenum.dart';
import 'query.pb.dart' as $1;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'dashboard.pbenum.dart';

/// DashboardError is a typed failure.
class DashboardError extends $pb.GeneratedMessage {
  factory DashboardError({
    DashboardErrorKind? kind,
    $core.String? message,
    $core.String? hint,
    $core.String? currentHash,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (message != null) result.message = message;
    if (hint != null) result.hint = hint;
    if (currentHash != null) result.currentHash = currentHash;
    return result;
  }

  DashboardError._();

  factory DashboardError.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DashboardError.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DashboardError',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<DashboardErrorKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: DashboardErrorKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..aOS(3, _omitFieldNames ? '' : 'hint')
    ..aOS(4, _omitFieldNames ? '' : 'currentHash')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DashboardError clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DashboardError copyWith(void Function(DashboardError) updates) =>
      super.copyWith((message) => updates(message as DashboardError))
          as DashboardError;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DashboardError create() => DashboardError._();
  @$core.override
  DashboardError createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DashboardError getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DashboardError>(create);
  static DashboardError? _defaultInstance;

  /// Failure class.
  @$pb.TagNumber(1)
  DashboardErrorKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(DashboardErrorKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Human-readable detail. Never holds cell values.
  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);

  /// What the user can do about it, if core knows.
  @$pb.TagNumber(3)
  $core.String get hint => $_getSZ(2);
  @$pb.TagNumber(3)
  set hint($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHint() => $_has(2);
  @$pb.TagNumber(3)
  void clearHint() => $_clearField(3);

  /// For CONFLICT: SHA-256 hex of the file on disk now. Empty if it was deleted.
  @$pb.TagNumber(4)
  $core.String get currentHash => $_getSZ(3);
  @$pb.TagNumber(4)
  set currentHash($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCurrentHash() => $_has(3);
  @$pb.TagNumber(4)
  void clearCurrentHash() => $_clearField(4);
}

/// Dashboard is the typed content of a .qvdash.json file.
class Dashboard extends $pb.GeneratedMessage {
  factory Dashboard({
    $core.int? formatVersion,
    $core.String? title,
    $core.String? description,
    RefreshPolicy? refresh,
    $core.Iterable<Tile>? tiles,
  }) {
    final result = create();
    if (formatVersion != null) result.formatVersion = formatVersion;
    if (title != null) result.title = title;
    if (description != null) result.description = description;
    if (refresh != null) result.refresh = refresh;
    if (tiles != null) result.tiles.addAll(tiles);
    return result;
  }

  Dashboard._();

  factory Dashboard.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Dashboard.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Dashboard',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'formatVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aOS(3, _omitFieldNames ? '' : 'description')
    ..aOM<RefreshPolicy>(4, _omitFieldNames ? '' : 'refresh',
        subBuilder: RefreshPolicy.create)
    ..pPM<Tile>(5, _omitFieldNames ? '' : 'tiles', subBuilder: Tile.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Dashboard clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Dashboard copyWith(void Function(Dashboard) updates) =>
      super.copyWith((message) => updates(message as Dashboard)) as Dashboard;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Dashboard create() => Dashboard._();
  @$core.override
  Dashboard createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Dashboard getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Dashboard>(create);
  static Dashboard? _defaultInstance;

  /// File format revision. 1 in protocol 17.
  @$pb.TagNumber(1)
  $core.int get formatVersion => $_getIZ(0);
  @$pb.TagNumber(1)
  set formatVersion($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasFormatVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearFormatVersion() => $_clearField(1);

  /// Display title.
  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => $_clearField(2);

  /// Free-text description.
  @$pb.TagNumber(3)
  $core.String get description => $_getSZ(2);
  @$pb.TagNumber(3)
  set description($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDescription() => $_has(2);
  @$pb.TagNumber(3)
  void clearDescription() => $_clearField(3);

  /// Default refresh of every tile without an override.
  @$pb.TagNumber(4)
  RefreshPolicy get refresh => $_getN(3);
  @$pb.TagNumber(4)
  set refresh(RefreshPolicy value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasRefresh() => $_has(3);
  @$pb.TagNumber(4)
  void clearRefresh() => $_clearField(4);
  @$pb.TagNumber(4)
  RefreshPolicy ensureRefresh() => $_ensure(3);

  /// Tiles, at most 64.
  @$pb.TagNumber(5)
  $pb.PbList<Tile> get tiles => $_getList(4);
}

/// RefreshPolicy is a refresh interval.
class RefreshPolicy extends $pb.GeneratedMessage {
  factory RefreshPolicy({
    $core.int? intervalSeconds,
  }) {
    final result = create();
    if (intervalSeconds != null) result.intervalSeconds = intervalSeconds;
    return result;
  }

  RefreshPolicy._();

  factory RefreshPolicy.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RefreshPolicy.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RefreshPolicy',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'intervalSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RefreshPolicy clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RefreshPolicy copyWith(void Function(RefreshPolicy) updates) =>
      super.copyWith((message) => updates(message as RefreshPolicy))
          as RefreshPolicy;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RefreshPolicy create() => RefreshPolicy._();
  @$core.override
  RefreshPolicy createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RefreshPolicy getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RefreshPolicy>(create);
  static RefreshPolicy? _defaultInstance;

  /// Seconds between refreshes. 0 means manual only.
  @$pb.TagNumber(1)
  $core.int get intervalSeconds => $_getIZ(0);
  @$pb.TagNumber(1)
  set intervalSeconds($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIntervalSeconds() => $_has(0);
  @$pb.TagNumber(1)
  void clearIntervalSeconds() => $_clearField(1);
}

/// Tile is one chart on the dashboard grid.
class Tile extends $pb.GeneratedMessage {
  factory Tile({
    $core.String? id,
    $core.String? title,
    TileSource? source,
    ChartSpec? chart,
    AccumulatePolicy? accumulate,
    RefreshPolicy? refreshOverride,
    Layout? layout,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (title != null) result.title = title;
    if (source != null) result.source = source;
    if (chart != null) result.chart = chart;
    if (accumulate != null) result.accumulate = accumulate;
    if (refreshOverride != null) result.refreshOverride = refreshOverride;
    if (layout != null) result.layout = layout;
    return result;
  }

  Tile._();

  factory Tile.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Tile.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Tile',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aOM<TileSource>(3, _omitFieldNames ? '' : 'source',
        subBuilder: TileSource.create)
    ..aOM<ChartSpec>(4, _omitFieldNames ? '' : 'chart',
        subBuilder: ChartSpec.create)
    ..aOM<AccumulatePolicy>(5, _omitFieldNames ? '' : 'accumulate',
        subBuilder: AccumulatePolicy.create)
    ..aOM<RefreshPolicy>(6, _omitFieldNames ? '' : 'refreshOverride',
        subBuilder: RefreshPolicy.create)
    ..aOM<Layout>(7, _omitFieldNames ? '' : 'layout', subBuilder: Layout.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Tile clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Tile copyWith(void Function(Tile) updates) =>
      super.copyWith((message) => updates(message as Tile)) as Tile;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Tile create() => Tile._();
  @$core.override
  Tile createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Tile getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Tile>(create);
  static Tile? _defaultInstance;

  /// Stable id, unique within the dashboard.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Display title.
  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => $_clearField(2);

  /// Where the tile's data comes from.
  @$pb.TagNumber(3)
  TileSource get source => $_getN(2);
  @$pb.TagNumber(3)
  set source(TileSource value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasSource() => $_has(2);
  @$pb.TagNumber(3)
  void clearSource() => $_clearField(3);
  @$pb.TagNumber(3)
  TileSource ensureSource() => $_ensure(2);

  /// How the data is drawn.
  @$pb.TagNumber(4)
  ChartSpec get chart => $_getN(3);
  @$pb.TagNumber(4)
  set chart(ChartSpec value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasChart() => $_has(3);
  @$pb.TagNumber(4)
  void clearChart() => $_clearField(4);
  @$pb.TagNumber(4)
  ChartSpec ensureChart() => $_ensure(3);

  /// In-memory time series for one-row queries.
  @$pb.TagNumber(5)
  AccumulatePolicy get accumulate => $_getN(4);
  @$pb.TagNumber(5)
  set accumulate(AccumulatePolicy value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasAccumulate() => $_has(4);
  @$pb.TagNumber(5)
  void clearAccumulate() => $_clearField(5);
  @$pb.TagNumber(5)
  AccumulatePolicy ensureAccumulate() => $_ensure(4);

  /// Overrides the dashboard refresh when set.
  @$pb.TagNumber(6)
  RefreshPolicy get refreshOverride => $_getN(5);
  @$pb.TagNumber(6)
  set refreshOverride(RefreshPolicy value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasRefreshOverride() => $_has(5);
  @$pb.TagNumber(6)
  void clearRefreshOverride() => $_clearField(6);
  @$pb.TagNumber(6)
  RefreshPolicy ensureRefreshOverride() => $_ensure(5);

  /// Position and size on the 12-column grid.
  @$pb.TagNumber(7)
  Layout get layout => $_getN(6);
  @$pb.TagNumber(7)
  set layout(Layout value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasLayout() => $_has(6);
  @$pb.TagNumber(7)
  void clearLayout() => $_clearField(7);
  @$pb.TagNumber(7)
  Layout ensureLayout() => $_ensure(6);
}

enum TileSource_Query { savedQuery, inline, notSet }

/// TileSource is a connection reference and a SQL query.
class TileSource extends $pb.GeneratedMessage {
  factory TileSource({
    $core.String? connection,
    SavedQueryRef? savedQuery,
    InlineQuery? inline,
  }) {
    final result = create();
    if (connection != null) result.connection = connection;
    if (savedQuery != null) result.savedQuery = savedQuery;
    if (inline != null) result.inline = inline;
    return result;
  }

  TileSource._();

  factory TileSource.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TileSource.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, TileSource_Query> _TileSource_QueryByTag = {
    2: TileSource_Query.savedQuery,
    3: TileSource_Query.inline,
    0: TileSource_Query.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TileSource',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [2, 3])
    ..aOS(1, _omitFieldNames ? '' : 'connection')
    ..aOM<SavedQueryRef>(2, _omitFieldNames ? '' : 'savedQuery',
        subBuilder: SavedQueryRef.create)
    ..aOM<InlineQuery>(3, _omitFieldNames ? '' : 'inline',
        subBuilder: InlineQuery.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TileSource clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TileSource copyWith(void Function(TileSource) updates) =>
      super.copyWith((message) => updates(message as TileSource)) as TileSource;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TileSource create() => TileSource._();
  @$core.override
  TileSource createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TileSource getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TileSource>(create);
  static TileSource? _defaultInstance;

  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  TileSource_Query whichQuery() => _TileSource_QueryByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearQuery() => $_clearField($_whichOneof(0));

  /// Connection id or name, as in saved-query headers. Never credentials.
  @$pb.TagNumber(1)
  $core.String get connection => $_getSZ(0);
  @$pb.TagNumber(1)
  set connection($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConnection() => $_has(0);
  @$pb.TagNumber(1)
  void clearConnection() => $_clearField(1);

  /// A saved .sql file in the dashboard's root.
  @$pb.TagNumber(2)
  SavedQueryRef get savedQuery => $_getN(1);
  @$pb.TagNumber(2)
  set savedQuery(SavedQueryRef value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSavedQuery() => $_has(1);
  @$pb.TagNumber(2)
  void clearSavedQuery() => $_clearField(2);
  @$pb.TagNumber(2)
  SavedQueryRef ensureSavedQuery() => $_ensure(1);

  /// SQL stored in the dashboard itself.
  @$pb.TagNumber(3)
  InlineQuery get inline => $_getN(2);
  @$pb.TagNumber(3)
  set inline(InlineQuery value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasInline() => $_has(2);
  @$pb.TagNumber(3)
  void clearInline() => $_clearField(3);
  @$pb.TagNumber(3)
  InlineQuery ensureInline() => $_ensure(2);
}

/// SavedQueryRef points at a saved query file.
class SavedQueryRef extends $pb.GeneratedMessage {
  factory SavedQueryRef({
    $core.String? path,
  }) {
    final result = create();
    if (path != null) result.path = path;
    return result;
  }

  SavedQueryRef._();

  factory SavedQueryRef.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SavedQueryRef.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SavedQueryRef',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'path')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SavedQueryRef clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SavedQueryRef copyWith(void Function(SavedQueryRef) updates) =>
      super.copyWith((message) => updates(message as SavedQueryRef))
          as SavedQueryRef;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SavedQueryRef create() => SavedQueryRef._();
  @$core.override
  SavedQueryRef createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SavedQueryRef getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SavedQueryRef>(create);
  static SavedQueryRef? _defaultInstance;

  /// Path relative to the root that holds the dashboard.
  @$pb.TagNumber(1)
  $core.String get path => $_getSZ(0);
  @$pb.TagNumber(1)
  set path($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPath() => $_has(0);
  @$pb.TagNumber(1)
  void clearPath() => $_clearField(1);
}

/// InlineQuery is SQL kept in the dashboard file.
class InlineQuery extends $pb.GeneratedMessage {
  factory InlineQuery({
    $core.String? sql,
  }) {
    final result = create();
    if (sql != null) result.sql = sql;
    return result;
  }

  InlineQuery._();

  factory InlineQuery.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory InlineQuery.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'InlineQuery',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sql')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InlineQuery clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InlineQuery copyWith(void Function(InlineQuery) updates) =>
      super.copyWith((message) => updates(message as InlineQuery))
          as InlineQuery;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static InlineQuery create() => InlineQuery._();
  @$core.override
  InlineQuery createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static InlineQuery getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<InlineQuery>(create);
  static InlineQuery? _defaultInstance;

  /// One SQL statement, or SQL Mode text on Mongo.
  @$pb.TagNumber(1)
  $core.String get sql => $_getSZ(0);
  @$pb.TagNumber(1)
  set sql($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSql() => $_has(0);
  @$pb.TagNumber(1)
  void clearSql() => $_clearField(1);
}

/// AccumulatePolicy turns a one-row query into a time series held by the app
/// while the dashboard is open.
class AccumulatePolicy extends $pb.GeneratedMessage {
  factory AccumulatePolicy({
    $core.bool? enabled,
    $core.int? maxPoints,
  }) {
    final result = create();
    if (enabled != null) result.enabled = enabled;
    if (maxPoints != null) result.maxPoints = maxPoints;
    return result;
  }

  AccumulatePolicy._();

  factory AccumulatePolicy.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AccumulatePolicy.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AccumulatePolicy',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'enabled')
    ..aI(2, _omitFieldNames ? '' : 'maxPoints', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccumulatePolicy clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccumulatePolicy copyWith(void Function(AccumulatePolicy) updates) =>
      super.copyWith((message) => updates(message as AccumulatePolicy))
          as AccumulatePolicy;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AccumulatePolicy create() => AccumulatePolicy._();
  @$core.override
  AccumulatePolicy createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AccumulatePolicy getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AccumulatePolicy>(create);
  static AccumulatePolicy? _defaultInstance;

  /// Append each refresh's row as a timestamped point.
  @$pb.TagNumber(1)
  $core.bool get enabled => $_getBF(0);
  @$pb.TagNumber(1)
  set enabled($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEnabled() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnabled() => $_clearField(1);

  /// Ring buffer size. 0 means 120; at most 720.
  @$pb.TagNumber(2)
  $core.int get maxPoints => $_getIZ(1);
  @$pb.TagNumber(2)
  set maxPoints($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMaxPoints() => $_has(1);
  @$pb.TagNumber(2)
  void clearMaxPoints() => $_clearField(2);
}

/// Layout is a tile's place on the grid, in grid cells.
class Layout extends $pb.GeneratedMessage {
  factory Layout({
    $core.int? x,
    $core.int? y,
    $core.int? w,
    $core.int? h,
  }) {
    final result = create();
    if (x != null) result.x = x;
    if (y != null) result.y = y;
    if (w != null) result.w = w;
    if (h != null) result.h = h;
    return result;
  }

  Layout._();

  factory Layout.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Layout.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Layout',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'x', fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'y', fieldType: $pb.PbFieldType.OU3)
    ..aI(3, _omitFieldNames ? '' : 'w', fieldType: $pb.PbFieldType.OU3)
    ..aI(4, _omitFieldNames ? '' : 'h', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Layout clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Layout copyWith(void Function(Layout) updates) =>
      super.copyWith((message) => updates(message as Layout)) as Layout;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Layout create() => Layout._();
  @$core.override
  Layout createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Layout getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Layout>(create);
  static Layout? _defaultInstance;

  /// Column of the left edge, 0 to 11.
  @$pb.TagNumber(1)
  $core.int get x => $_getIZ(0);
  @$pb.TagNumber(1)
  set x($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasX() => $_has(0);
  @$pb.TagNumber(1)
  void clearX() => $_clearField(1);

  /// Row of the top edge.
  @$pb.TagNumber(2)
  $core.int get y => $_getIZ(1);
  @$pb.TagNumber(2)
  set y($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasY() => $_has(1);
  @$pb.TagNumber(2)
  void clearY() => $_clearField(2);

  /// Width in columns, 2 to 12.
  @$pb.TagNumber(3)
  $core.int get w => $_getIZ(2);
  @$pb.TagNumber(3)
  set w($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasW() => $_has(2);
  @$pb.TagNumber(3)
  void clearW() => $_clearField(3);

  /// Height in rows, at least 2.
  @$pb.TagNumber(4)
  $core.int get h => $_getIZ(3);
  @$pb.TagNumber(4)
  set h($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasH() => $_has(3);
  @$pb.TagNumber(4)
  void clearH() => $_clearField(4);
}

enum ChartSpec_Kind { line, bar, pie, kpi, table, notSet }

/// ChartSpec is the chart type with its column mapping and options.
/// Column fields name result columns by label (Column.name). A mapped label
/// must occur once in the result; ADR 0037 §12 covers duplicates.
class ChartSpec extends $pb.GeneratedMessage {
  factory ChartSpec({
    LineChart? line,
    BarChart? bar,
    PieChart? pie,
    KpiChart? kpi,
    TableChart? table,
  }) {
    final result = create();
    if (line != null) result.line = line;
    if (bar != null) result.bar = bar;
    if (pie != null) result.pie = pie;
    if (kpi != null) result.kpi = kpi;
    if (table != null) result.table = table;
    return result;
  }

  ChartSpec._();

  factory ChartSpec.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ChartSpec.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ChartSpec_Kind> _ChartSpec_KindByTag = {
    1: ChartSpec_Kind.line,
    2: ChartSpec_Kind.bar,
    3: ChartSpec_Kind.pie,
    4: ChartSpec_Kind.kpi,
    5: ChartSpec_Kind.table,
    0: ChartSpec_Kind.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChartSpec',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3, 4, 5])
    ..aOM<LineChart>(1, _omitFieldNames ? '' : 'line',
        subBuilder: LineChart.create)
    ..aOM<BarChart>(2, _omitFieldNames ? '' : 'bar',
        subBuilder: BarChart.create)
    ..aOM<PieChart>(3, _omitFieldNames ? '' : 'pie',
        subBuilder: PieChart.create)
    ..aOM<KpiChart>(4, _omitFieldNames ? '' : 'kpi',
        subBuilder: KpiChart.create)
    ..aOM<TableChart>(5, _omitFieldNames ? '' : 'table',
        subBuilder: TableChart.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChartSpec clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChartSpec copyWith(void Function(ChartSpec) updates) =>
      super.copyWith((message) => updates(message as ChartSpec)) as ChartSpec;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ChartSpec create() => ChartSpec._();
  @$core.override
  ChartSpec createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ChartSpec getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ChartSpec>(create);
  static ChartSpec? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  ChartSpec_Kind whichKind() => _ChartSpec_KindByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  void clearKind() => $_clearField($_whichOneof(0));

  /// Lines over an x column.
  @$pb.TagNumber(1)
  LineChart get line => $_getN(0);
  @$pb.TagNumber(1)
  set line(LineChart value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasLine() => $_has(0);
  @$pb.TagNumber(1)
  void clearLine() => $_clearField(1);
  @$pb.TagNumber(1)
  LineChart ensureLine() => $_ensure(0);

  /// Bars per category.
  @$pb.TagNumber(2)
  BarChart get bar => $_getN(1);
  @$pb.TagNumber(2)
  set bar(BarChart value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasBar() => $_has(1);
  @$pb.TagNumber(2)
  void clearBar() => $_clearField(2);
  @$pb.TagNumber(2)
  BarChart ensureBar() => $_ensure(1);

  /// Slices of a whole.
  @$pb.TagNumber(3)
  PieChart get pie => $_getN(2);
  @$pb.TagNumber(3)
  set pie(PieChart value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasPie() => $_has(2);
  @$pb.TagNumber(3)
  void clearPie() => $_clearField(3);
  @$pb.TagNumber(3)
  PieChart ensurePie() => $_ensure(2);

  /// One headline number.
  @$pb.TagNumber(4)
  KpiChart get kpi => $_getN(3);
  @$pb.TagNumber(4)
  set kpi(KpiChart value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasKpi() => $_has(3);
  @$pb.TagNumber(4)
  void clearKpi() => $_clearField(4);
  @$pb.TagNumber(4)
  KpiChart ensureKpi() => $_ensure(3);

  /// The rows as a table.
  @$pb.TagNumber(5)
  TableChart get table => $_getN(4);
  @$pb.TagNumber(5)
  set table(TableChart value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasTable() => $_has(4);
  @$pb.TagNumber(5)
  void clearTable() => $_clearField(5);
  @$pb.TagNumber(5)
  TableChart ensureTable() => $_ensure(4);
}

/// LineChart draws one line per y column, or per series value.
class LineChart extends $pb.GeneratedMessage {
  factory LineChart({
    $core.String? xColumn,
    $core.Iterable<$core.String>? yColumns,
    $core.String? seriesColumn,
    $core.bool? area,
  }) {
    final result = create();
    if (xColumn != null) result.xColumn = xColumn;
    if (yColumns != null) result.yColumns.addAll(yColumns);
    if (seriesColumn != null) result.seriesColumn = seriesColumn;
    if (area != null) result.area = area;
    return result;
  }

  LineChart._();

  factory LineChart.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory LineChart.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LineChart',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'xColumn')
    ..pPS(2, _omitFieldNames ? '' : 'yColumns')
    ..aOS(3, _omitFieldNames ? '' : 'seriesColumn')
    ..aOB(4, _omitFieldNames ? '' : 'area')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LineChart clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LineChart copyWith(void Function(LineChart) updates) =>
      super.copyWith((message) => updates(message as LineChart)) as LineChart;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static LineChart create() => LineChart._();
  @$core.override
  LineChart createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static LineChart getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LineChart>(create);
  static LineChart? _defaultInstance;

  /// Column for the x axis, usually a timestamp or number.
  @$pb.TagNumber(1)
  $core.String get xColumn => $_getSZ(0);
  @$pb.TagNumber(1)
  set xColumn($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasXColumn() => $_has(0);
  @$pb.TagNumber(1)
  void clearXColumn() => $_clearField(1);

  /// Columns drawn as lines.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get yColumns => $_getList(1);

  /// Optional column whose values split one y column into several lines.
  @$pb.TagNumber(3)
  $core.String get seriesColumn => $_getSZ(2);
  @$pb.TagNumber(3)
  set seriesColumn($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSeriesColumn() => $_has(2);
  @$pb.TagNumber(3)
  void clearSeriesColumn() => $_clearField(3);

  /// Fill the area under each line.
  @$pb.TagNumber(4)
  $core.bool get area => $_getBF(3);
  @$pb.TagNumber(4)
  set area($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasArea() => $_has(3);
  @$pb.TagNumber(4)
  void clearArea() => $_clearField(4);
}

/// BarChart draws bars per category.
class BarChart extends $pb.GeneratedMessage {
  factory BarChart({
    $core.String? categoryColumn,
    $core.Iterable<$core.String>? valueColumns,
    $core.String? seriesColumn,
    BarOrientation? orientation,
    BarMode? mode,
  }) {
    final result = create();
    if (categoryColumn != null) result.categoryColumn = categoryColumn;
    if (valueColumns != null) result.valueColumns.addAll(valueColumns);
    if (seriesColumn != null) result.seriesColumn = seriesColumn;
    if (orientation != null) result.orientation = orientation;
    if (mode != null) result.mode = mode;
    return result;
  }

  BarChart._();

  factory BarChart.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory BarChart.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BarChart',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'categoryColumn')
    ..pPS(2, _omitFieldNames ? '' : 'valueColumns')
    ..aOS(3, _omitFieldNames ? '' : 'seriesColumn')
    ..aE<BarOrientation>(4, _omitFieldNames ? '' : 'orientation',
        enumValues: BarOrientation.values)
    ..aE<BarMode>(5, _omitFieldNames ? '' : 'mode', enumValues: BarMode.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BarChart clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BarChart copyWith(void Function(BarChart) updates) =>
      super.copyWith((message) => updates(message as BarChart)) as BarChart;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BarChart create() => BarChart._();
  @$core.override
  BarChart createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static BarChart getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BarChart>(create);
  static BarChart? _defaultInstance;

  /// Column holding the category labels.
  @$pb.TagNumber(1)
  $core.String get categoryColumn => $_getSZ(0);
  @$pb.TagNumber(1)
  set categoryColumn($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCategoryColumn() => $_has(0);
  @$pb.TagNumber(1)
  void clearCategoryColumn() => $_clearField(1);

  /// Columns drawn as bars.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get valueColumns => $_getList(1);

  /// Optional column whose values split one value column into several bars.
  @$pb.TagNumber(3)
  $core.String get seriesColumn => $_getSZ(2);
  @$pb.TagNumber(3)
  set seriesColumn($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSeriesColumn() => $_has(2);
  @$pb.TagNumber(3)
  void clearSeriesColumn() => $_clearField(3);

  /// Which way bars grow.
  @$pb.TagNumber(4)
  BarOrientation get orientation => $_getN(3);
  @$pb.TagNumber(4)
  set orientation(BarOrientation value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasOrientation() => $_has(3);
  @$pb.TagNumber(4)
  void clearOrientation() => $_clearField(4);

  /// How several bars share a category.
  @$pb.TagNumber(5)
  BarMode get mode => $_getN(4);
  @$pb.TagNumber(5)
  set mode(BarMode value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasMode() => $_has(4);
  @$pb.TagNumber(5)
  void clearMode() => $_clearField(5);
}

/// PieChart draws one slice per row.
class PieChart extends $pb.GeneratedMessage {
  factory PieChart({
    $core.String? labelColumn,
    $core.String? valueColumn,
    $core.bool? donut,
  }) {
    final result = create();
    if (labelColumn != null) result.labelColumn = labelColumn;
    if (valueColumn != null) result.valueColumn = valueColumn;
    if (donut != null) result.donut = donut;
    return result;
  }

  PieChart._();

  factory PieChart.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PieChart.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PieChart',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'labelColumn')
    ..aOS(2, _omitFieldNames ? '' : 'valueColumn')
    ..aOB(3, _omitFieldNames ? '' : 'donut')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PieChart clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PieChart copyWith(void Function(PieChart) updates) =>
      super.copyWith((message) => updates(message as PieChart)) as PieChart;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PieChart create() => PieChart._();
  @$core.override
  PieChart createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PieChart getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PieChart>(create);
  static PieChart? _defaultInstance;

  /// Column holding the slice labels.
  @$pb.TagNumber(1)
  $core.String get labelColumn => $_getSZ(0);
  @$pb.TagNumber(1)
  set labelColumn($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLabelColumn() => $_has(0);
  @$pb.TagNumber(1)
  void clearLabelColumn() => $_clearField(1);

  /// Column holding the slice sizes.
  @$pb.TagNumber(2)
  $core.String get valueColumn => $_getSZ(1);
  @$pb.TagNumber(2)
  set valueColumn($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasValueColumn() => $_has(1);
  @$pb.TagNumber(2)
  void clearValueColumn() => $_clearField(2);

  /// Draw a ring instead of a disc.
  @$pb.TagNumber(3)
  $core.bool get donut => $_getBF(2);
  @$pb.TagNumber(3)
  set donut($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDonut() => $_has(2);
  @$pb.TagNumber(3)
  void clearDonut() => $_clearField(3);
}

/// KpiThreshold colours the KPI when its value reaches at_least.
class KpiThreshold extends $pb.GeneratedMessage {
  factory KpiThreshold({
    $core.double? atLeast,
    ThresholdTone? tone,
  }) {
    final result = create();
    if (atLeast != null) result.atLeast = atLeast;
    if (tone != null) result.tone = tone;
    return result;
  }

  KpiThreshold._();

  factory KpiThreshold.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory KpiThreshold.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'KpiThreshold',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aD(1, _omitFieldNames ? '' : 'atLeast')
    ..aE<ThresholdTone>(2, _omitFieldNames ? '' : 'tone',
        enumValues: ThresholdTone.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KpiThreshold clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KpiThreshold copyWith(void Function(KpiThreshold) updates) =>
      super.copyWith((message) => updates(message as KpiThreshold))
          as KpiThreshold;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static KpiThreshold create() => KpiThreshold._();
  @$core.override
  KpiThreshold createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static KpiThreshold getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<KpiThreshold>(create);
  static KpiThreshold? _defaultInstance;

  /// Lowest value the tone applies to.
  @$pb.TagNumber(1)
  $core.double get atLeast => $_getN(0);
  @$pb.TagNumber(1)
  set atLeast($core.double value) => $_setDouble(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAtLeast() => $_has(0);
  @$pb.TagNumber(1)
  void clearAtLeast() => $_clearField(1);

  /// Tone from this value up to the next threshold.
  @$pb.TagNumber(2)
  ThresholdTone get tone => $_getN(1);
  @$pb.TagNumber(2)
  set tone(ThresholdTone value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTone() => $_has(1);
  @$pb.TagNumber(2)
  void clearTone() => $_clearField(2);
}

/// KpiChart shows one value from the first row.
class KpiChart extends $pb.GeneratedMessage {
  factory KpiChart({
    $core.String? valueColumn,
    $core.String? unit,
    $core.bool? showDelta,
    $core.bool? showSparkline,
    $core.Iterable<KpiThreshold>? thresholds,
  }) {
    final result = create();
    if (valueColumn != null) result.valueColumn = valueColumn;
    if (unit != null) result.unit = unit;
    if (showDelta != null) result.showDelta = showDelta;
    if (showSparkline != null) result.showSparkline = showSparkline;
    if (thresholds != null) result.thresholds.addAll(thresholds);
    return result;
  }

  KpiChart._();

  factory KpiChart.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory KpiChart.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'KpiChart',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'valueColumn')
    ..aOS(2, _omitFieldNames ? '' : 'unit')
    ..aOB(3, _omitFieldNames ? '' : 'showDelta')
    ..aOB(4, _omitFieldNames ? '' : 'showSparkline')
    ..pPM<KpiThreshold>(5, _omitFieldNames ? '' : 'thresholds',
        subBuilder: KpiThreshold.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KpiChart clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KpiChart copyWith(void Function(KpiChart) updates) =>
      super.copyWith((message) => updates(message as KpiChart)) as KpiChart;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static KpiChart create() => KpiChart._();
  @$core.override
  KpiChart createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static KpiChart getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<KpiChart>(create);
  static KpiChart? _defaultInstance;

  /// Column holding the value.
  @$pb.TagNumber(1)
  $core.String get valueColumn => $_getSZ(0);
  @$pb.TagNumber(1)
  set valueColumn($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasValueColumn() => $_has(0);
  @$pb.TagNumber(1)
  void clearValueColumn() => $_clearField(1);

  /// Unit shown after the value, e.g. "ms" or "%".
  @$pb.TagNumber(2)
  $core.String get unit => $_getSZ(1);
  @$pb.TagNumber(2)
  set unit($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUnit() => $_has(1);
  @$pb.TagNumber(2)
  void clearUnit() => $_clearField(2);

  /// Show the change against the previous refresh.
  @$pb.TagNumber(3)
  $core.bool get showDelta => $_getBF(2);
  @$pb.TagNumber(3)
  set showDelta($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasShowDelta() => $_has(2);
  @$pb.TagNumber(3)
  void clearShowDelta() => $_clearField(3);

  /// Show a sparkline of accumulated values.
  @$pb.TagNumber(4)
  $core.bool get showSparkline => $_getBF(3);
  @$pb.TagNumber(4)
  set showSparkline($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasShowSparkline() => $_has(3);
  @$pb.TagNumber(4)
  void clearShowSparkline() => $_clearField(4);

  /// Thresholds in ascending order of at_least.
  @$pb.TagNumber(5)
  $pb.PbList<KpiThreshold> get thresholds => $_getList(4);
}

/// TableChart shows the rows as a virtualized table.
class TableChart extends $pb.GeneratedMessage {
  factory TableChart({
    $core.Iterable<$core.String>? columns,
  }) {
    final result = create();
    if (columns != null) result.columns.addAll(columns);
    return result;
  }

  TableChart._();

  factory TableChart.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TableChart.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TableChart',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPS(1, _omitFieldNames ? '' : 'columns')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TableChart clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TableChart copyWith(void Function(TableChart) updates) =>
      super.copyWith((message) => updates(message as TableChart)) as TableChart;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TableChart create() => TableChart._();
  @$core.override
  TableChart createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TableChart getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TableChart>(create);
  static TableChart? _defaultInstance;

  /// Columns to show, in order. Empty shows all.
  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get columns => $_getList(0);
}

/// ChartData is one tile result, complete in one reply.
class ChartData extends $pb.GeneratedMessage {
  factory ChartData({
    $core.Iterable<$1.Column>? columns,
    $core.Iterable<$1.Row>? rows,
    $core.bool? truncated,
    $fixnum.Int64? rowCountSeen,
    $core.int? elapsedMs,
    $2.Timestamp? executedAt,
  }) {
    final result = create();
    if (columns != null) result.columns.addAll(columns);
    if (rows != null) result.rows.addAll(rows);
    if (truncated != null) result.truncated = truncated;
    if (rowCountSeen != null) result.rowCountSeen = rowCountSeen;
    if (elapsedMs != null) result.elapsedMs = elapsedMs;
    if (executedAt != null) result.executedAt = executedAt;
    return result;
  }

  ChartData._();

  factory ChartData.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ChartData.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChartData',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<$1.Column>(1, _omitFieldNames ? '' : 'columns',
        subBuilder: $1.Column.create)
    ..pPM<$1.Row>(2, _omitFieldNames ? '' : 'rows', subBuilder: $1.Row.create)
    ..aOB(3, _omitFieldNames ? '' : 'truncated')
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'rowCountSeen', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(5, _omitFieldNames ? '' : 'elapsedMs', fieldType: $pb.PbFieldType.OU3)
    ..aOM<$2.Timestamp>(6, _omitFieldNames ? '' : 'executedAt',
        subBuilder: $2.Timestamp.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChartData clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChartData copyWith(void Function(ChartData) updates) =>
      super.copyWith((message) => updates(message as ChartData)) as ChartData;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ChartData create() => ChartData._();
  @$core.override
  ChartData createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ChartData getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ChartData>(create);
  static ChartData? _defaultInstance;

  /// Result columns.
  @$pb.TagNumber(1)
  $pb.PbList<$1.Column> get columns => $_getList(0);

  /// At most 5,000 rows and 2 MiB of cell data.
  @$pb.TagNumber(2)
  $pb.PbList<$1.Row> get rows => $_getList(1);

  /// True when a cap stopped reading before the end of the result.
  @$pb.TagNumber(3)
  $core.bool get truncated => $_getBF(2);
  @$pb.TagNumber(3)
  set truncated($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTruncated() => $_has(2);
  @$pb.TagNumber(3)
  void clearTruncated() => $_clearField(3);

  /// Rows read before stopping; equals len(rows) unless truncated.
  @$pb.TagNumber(4)
  $fixnum.Int64 get rowCountSeen => $_getI64(3);
  @$pb.TagNumber(4)
  set rowCountSeen($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRowCountSeen() => $_has(3);
  @$pb.TagNumber(4)
  void clearRowCountSeen() => $_clearField(4);

  /// Time spent running the statement, in milliseconds.
  @$pb.TagNumber(5)
  $core.int get elapsedMs => $_getIZ(4);
  @$pb.TagNumber(5)
  set elapsedMs($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasElapsedMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearElapsedMs() => $_clearField(5);

  /// When the statement started.
  @$pb.TagNumber(6)
  $2.Timestamp get executedAt => $_getN(5);
  @$pb.TagNumber(6)
  set executedAt($2.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasExecutedAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearExecutedAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $2.Timestamp ensureExecutedAt() => $_ensure(5);
}

/// LoadDashboardRequest names the file to load.
class LoadDashboardRequest extends $pb.GeneratedMessage {
  factory LoadDashboardRequest({
    $core.String? rootId,
    $core.String? path,
  }) {
    final result = create();
    if (rootId != null) result.rootId = rootId;
    if (path != null) result.path = path;
    return result;
  }

  LoadDashboardRequest._();

  factory LoadDashboardRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory LoadDashboardRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LoadDashboardRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'rootId')
    ..aOS(2, _omitFieldNames ? '' : 'path')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LoadDashboardRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LoadDashboardRequest copyWith(void Function(LoadDashboardRequest) updates) =>
      super.copyWith((message) => updates(message as LoadDashboardRequest))
          as LoadDashboardRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static LoadDashboardRequest create() => LoadDashboardRequest._();
  @$core.override
  LoadDashboardRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static LoadDashboardRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<LoadDashboardRequest>(create);
  static LoadDashboardRequest? _defaultInstance;

  /// Workspace root id.
  @$pb.TagNumber(1)
  $core.String get rootId => $_getSZ(0);
  @$pb.TagNumber(1)
  set rootId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRootId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRootId() => $_clearField(1);

  /// Path of the .qvdash.json file relative to the root.
  @$pb.TagNumber(2)
  $core.String get path => $_getSZ(1);
  @$pb.TagNumber(2)
  set path($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPath() => $_has(1);
  @$pb.TagNumber(2)
  void clearPath() => $_clearField(2);
}

/// LoadDashboardResponse holds the dashboard or the failure.
class LoadDashboardResponse extends $pb.GeneratedMessage {
  factory LoadDashboardResponse({
    Dashboard? dashboard,
    $core.String? hash,
    $2.Timestamp? mtime,
    $core.bool? readOnly,
    DashboardError? error,
  }) {
    final result = create();
    if (dashboard != null) result.dashboard = dashboard;
    if (hash != null) result.hash = hash;
    if (mtime != null) result.mtime = mtime;
    if (readOnly != null) result.readOnly = readOnly;
    if (error != null) result.error = error;
    return result;
  }

  LoadDashboardResponse._();

  factory LoadDashboardResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory LoadDashboardResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LoadDashboardResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Dashboard>(1, _omitFieldNames ? '' : 'dashboard',
        subBuilder: Dashboard.create)
    ..aOS(2, _omitFieldNames ? '' : 'hash')
    ..aOM<$2.Timestamp>(3, _omitFieldNames ? '' : 'mtime',
        subBuilder: $2.Timestamp.create)
    ..aOB(4, _omitFieldNames ? '' : 'readOnly')
    ..aOM<DashboardError>(5, _omitFieldNames ? '' : 'error',
        subBuilder: DashboardError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LoadDashboardResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LoadDashboardResponse copyWith(
          void Function(LoadDashboardResponse) updates) =>
      super.copyWith((message) => updates(message as LoadDashboardResponse))
          as LoadDashboardResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static LoadDashboardResponse create() => LoadDashboardResponse._();
  @$core.override
  LoadDashboardResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static LoadDashboardResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<LoadDashboardResponse>(create);
  static LoadDashboardResponse? _defaultInstance;

  /// The dashboard.
  @$pb.TagNumber(1)
  Dashboard get dashboard => $_getN(0);
  @$pb.TagNumber(1)
  set dashboard(Dashboard value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasDashboard() => $_has(0);
  @$pb.TagNumber(1)
  void clearDashboard() => $_clearField(1);
  @$pb.TagNumber(1)
  Dashboard ensureDashboard() => $_ensure(0);

  /// SHA-256 hex of the file, for SaveDashboard.expected_hash.
  @$pb.TagNumber(2)
  $core.String get hash => $_getSZ(1);
  @$pb.TagNumber(2)
  set hash($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHash() => $_has(1);
  @$pb.TagNumber(2)
  void clearHash() => $_clearField(2);

  /// Last modification time.
  @$pb.TagNumber(3)
  $2.Timestamp get mtime => $_getN(2);
  @$pb.TagNumber(3)
  set mtime($2.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasMtime() => $_has(2);
  @$pb.TagNumber(3)
  void clearMtime() => $_clearField(3);
  @$pb.TagNumber(3)
  $2.Timestamp ensureMtime() => $_ensure(2);

  /// True when format_version is newer than this core knows; saving is refused.
  @$pb.TagNumber(4)
  $core.bool get readOnly => $_getBF(3);
  @$pb.TagNumber(4)
  set readOnly($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasReadOnly() => $_has(3);
  @$pb.TagNumber(4)
  void clearReadOnly() => $_clearField(4);

  /// Set when loading failed.
  @$pb.TagNumber(5)
  DashboardError get error => $_getN(4);
  @$pb.TagNumber(5)
  set error(DashboardError value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasError() => $_has(4);
  @$pb.TagNumber(5)
  void clearError() => $_clearField(5);
  @$pb.TagNumber(5)
  DashboardError ensureError() => $_ensure(4);
}

/// SaveDashboardRequest is the input of SaveDashboard.
class SaveDashboardRequest extends $pb.GeneratedMessage {
  factory SaveDashboardRequest({
    $core.String? rootId,
    $core.String? path,
    Dashboard? dashboard,
    $core.String? expectedHash,
    $core.bool? force,
  }) {
    final result = create();
    if (rootId != null) result.rootId = rootId;
    if (path != null) result.path = path;
    if (dashboard != null) result.dashboard = dashboard;
    if (expectedHash != null) result.expectedHash = expectedHash;
    if (force != null) result.force = force;
    return result;
  }

  SaveDashboardRequest._();

  factory SaveDashboardRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SaveDashboardRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SaveDashboardRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'rootId')
    ..aOS(2, _omitFieldNames ? '' : 'path')
    ..aOM<Dashboard>(3, _omitFieldNames ? '' : 'dashboard',
        subBuilder: Dashboard.create)
    ..aOS(4, _omitFieldNames ? '' : 'expectedHash')
    ..aOB(5, _omitFieldNames ? '' : 'force')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveDashboardRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveDashboardRequest copyWith(void Function(SaveDashboardRequest) updates) =>
      super.copyWith((message) => updates(message as SaveDashboardRequest))
          as SaveDashboardRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SaveDashboardRequest create() => SaveDashboardRequest._();
  @$core.override
  SaveDashboardRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SaveDashboardRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SaveDashboardRequest>(create);
  static SaveDashboardRequest? _defaultInstance;

  /// Workspace root id.
  @$pb.TagNumber(1)
  $core.String get rootId => $_getSZ(0);
  @$pb.TagNumber(1)
  set rootId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRootId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRootId() => $_clearField(1);

  /// Path of the .qvdash.json file relative to the root. Created if missing.
  @$pb.TagNumber(2)
  $core.String get path => $_getSZ(1);
  @$pb.TagNumber(2)
  set path($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPath() => $_has(1);
  @$pb.TagNumber(2)
  void clearPath() => $_clearField(2);

  /// Content to write.
  @$pb.TagNumber(3)
  Dashboard get dashboard => $_getN(2);
  @$pb.TagNumber(3)
  set dashboard(Dashboard value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDashboard() => $_has(2);
  @$pb.TagNumber(3)
  void clearDashboard() => $_clearField(3);
  @$pb.TagNumber(3)
  Dashboard ensureDashboard() => $_ensure(2);

  /// Hash from the last load or save. Empty for a new file.
  @$pb.TagNumber(4)
  $core.String get expectedHash => $_getSZ(3);
  @$pb.TagNumber(4)
  set expectedHash($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExpectedHash() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpectedHash() => $_clearField(4);

  /// Write even if the file changed on disk.
  @$pb.TagNumber(5)
  $core.bool get force => $_getBF(4);
  @$pb.TagNumber(5)
  set force($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasForce() => $_has(4);
  @$pb.TagNumber(5)
  void clearForce() => $_clearField(5);
}

/// SaveDashboardResponse reports the written file.
class SaveDashboardResponse extends $pb.GeneratedMessage {
  factory SaveDashboardResponse({
    $core.String? hash,
    $2.Timestamp? mtime,
    DashboardError? error,
  }) {
    final result = create();
    if (hash != null) result.hash = hash;
    if (mtime != null) result.mtime = mtime;
    if (error != null) result.error = error;
    return result;
  }

  SaveDashboardResponse._();

  factory SaveDashboardResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SaveDashboardResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SaveDashboardResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'hash')
    ..aOM<$2.Timestamp>(2, _omitFieldNames ? '' : 'mtime',
        subBuilder: $2.Timestamp.create)
    ..aOM<DashboardError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: DashboardError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveDashboardResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveDashboardResponse copyWith(
          void Function(SaveDashboardResponse) updates) =>
      super.copyWith((message) => updates(message as SaveDashboardResponse))
          as SaveDashboardResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SaveDashboardResponse create() => SaveDashboardResponse._();
  @$core.override
  SaveDashboardResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SaveDashboardResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SaveDashboardResponse>(create);
  static SaveDashboardResponse? _defaultInstance;

  /// SHA-256 hex of the written file.
  @$pb.TagNumber(1)
  $core.String get hash => $_getSZ(0);
  @$pb.TagNumber(1)
  set hash($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasHash() => $_has(0);
  @$pb.TagNumber(1)
  void clearHash() => $_clearField(1);

  /// Modification time of the written file.
  @$pb.TagNumber(2)
  $2.Timestamp get mtime => $_getN(1);
  @$pb.TagNumber(2)
  set mtime($2.Timestamp value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMtime() => $_has(1);
  @$pb.TagNumber(2)
  void clearMtime() => $_clearField(2);
  @$pb.TagNumber(2)
  $2.Timestamp ensureMtime() => $_ensure(1);

  /// Set when saving failed.
  @$pb.TagNumber(3)
  DashboardError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(DashboardError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  DashboardError ensureError() => $_ensure(2);
}

/// RunTileRequest is one tile run.
class RunTileRequest extends $pb.GeneratedMessage {
  factory RunTileRequest({
    $core.String? sessionId,
    $core.String? rootId,
    TileSource? source,
    $core.int? limitRows,
    $core.int? timeoutMs,
    $core.String? tileId,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (rootId != null) result.rootId = rootId;
    if (source != null) result.source = source;
    if (limitRows != null) result.limitRows = limitRows;
    if (timeoutMs != null) result.timeoutMs = timeoutMs;
    if (tileId != null) result.tileId = tileId;
    return result;
  }

  RunTileRequest._();

  factory RunTileRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RunTileRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RunTileRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOS(2, _omitFieldNames ? '' : 'rootId')
    ..aOM<TileSource>(3, _omitFieldNames ? '' : 'source',
        subBuilder: TileSource.create)
    ..aI(4, _omitFieldNames ? '' : 'limitRows', fieldType: $pb.PbFieldType.OU3)
    ..aI(5, _omitFieldNames ? '' : 'timeoutMs', fieldType: $pb.PbFieldType.OU3)
    ..aOS(6, _omitFieldNames ? '' : 'tileId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunTileRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunTileRequest copyWith(void Function(RunTileRequest) updates) =>
      super.copyWith((message) => updates(message as RunTileRequest))
          as RunTileRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RunTileRequest create() => RunTileRequest._();
  @$core.override
  RunTileRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RunTileRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RunTileRequest>(create);
  static RunTileRequest? _defaultInstance;

  /// Open session of the tile's connection.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// Root holding the dashboard, for resolving saved_query paths.
  @$pb.TagNumber(2)
  $core.String get rootId => $_getSZ(1);
  @$pb.TagNumber(2)
  set rootId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRootId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRootId() => $_clearField(2);

  /// The tile's source. Its connection must match the session's.
  @$pb.TagNumber(3)
  TileSource get source => $_getN(2);
  @$pb.TagNumber(3)
  set source(TileSource value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasSource() => $_has(2);
  @$pb.TagNumber(3)
  void clearSource() => $_clearField(3);
  @$pb.TagNumber(3)
  TileSource ensureSource() => $_ensure(2);

  /// Row cap. 0 or above 5,000 means 5,000.
  @$pb.TagNumber(4)
  $core.int get limitRows => $_getIZ(3);
  @$pb.TagNumber(4)
  set limitRows($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLimitRows() => $_has(3);
  @$pb.TagNumber(4)
  void clearLimitRows() => $_clearField(4);

  /// Timeout in milliseconds. 0 means the default; at least 1,000, never
  /// above the default (30 s, 10 s on production).
  @$pb.TagNumber(5)
  $core.int get timeoutMs => $_getIZ(4);
  @$pb.TagNumber(5)
  set timeoutMs($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTimeoutMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearTimeoutMs() => $_clearField(5);

  /// The tile's id, for core's log line (ADR 0038 §8). Never interpreted.
  @$pb.TagNumber(6)
  $core.String get tileId => $_getSZ(5);
  @$pb.TagNumber(6)
  set tileId($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasTileId() => $_has(5);
  @$pb.TagNumber(6)
  void clearTileId() => $_clearField(6);
}

/// RunTileResponse holds the data or the failure.
class RunTileResponse extends $pb.GeneratedMessage {
  factory RunTileResponse({
    ChartData? data,
    DashboardError? error,
  }) {
    final result = create();
    if (data != null) result.data = data;
    if (error != null) result.error = error;
    return result;
  }

  RunTileResponse._();

  factory RunTileResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RunTileResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RunTileResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<ChartData>(1, _omitFieldNames ? '' : 'data',
        subBuilder: ChartData.create)
    ..aOM<DashboardError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: DashboardError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunTileResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RunTileResponse copyWith(void Function(RunTileResponse) updates) =>
      super.copyWith((message) => updates(message as RunTileResponse))
          as RunTileResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RunTileResponse create() => RunTileResponse._();
  @$core.override
  RunTileResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RunTileResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RunTileResponse>(create);
  static RunTileResponse? _defaultInstance;

  /// The result.
  @$pb.TagNumber(1)
  ChartData get data => $_getN(0);
  @$pb.TagNumber(1)
  set data(ChartData value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasData() => $_has(0);
  @$pb.TagNumber(1)
  void clearData() => $_clearField(1);
  @$pb.TagNumber(1)
  ChartData ensureData() => $_ensure(0);

  /// Set when the tile could not run.
  @$pb.TagNumber(2)
  DashboardError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(DashboardError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  DashboardError ensureError() => $_ensure(1);
}

/// Starter is a ready-made dashboard.
class Starter extends $pb.GeneratedMessage {
  factory Starter({
    $core.String? id,
    $core.String? title,
    $core.String? description,
    $core.Iterable<$core.String>? engines,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (title != null) result.title = title;
    if (description != null) result.description = description;
    if (engines != null) result.engines.addAll(engines);
    return result;
  }

  Starter._();

  factory Starter.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Starter.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Starter',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aOS(3, _omitFieldNames ? '' : 'description')
    ..pPS(4, _omitFieldNames ? '' : 'engines')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Starter clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Starter copyWith(void Function(Starter) updates) =>
      super.copyWith((message) => updates(message as Starter)) as Starter;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Starter create() => Starter._();
  @$core.override
  Starter createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Starter getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Starter>(create);
  static Starter? _defaultInstance;

  /// Stable id.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Display title.
  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => $_clearField(2);

  /// What it shows.
  @$pb.TagNumber(3)
  $core.String get description => $_getSZ(2);
  @$pb.TagNumber(3)
  set description($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDescription() => $_has(2);
  @$pb.TagNumber(3)
  void clearDescription() => $_clearField(3);

  /// Engines it works on, as engine names in connection configs.
  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get engines => $_getList(3);
}

/// ListStartersRequest is empty.
class ListStartersRequest extends $pb.GeneratedMessage {
  factory ListStartersRequest() => create();

  ListStartersRequest._();

  factory ListStartersRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListStartersRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListStartersRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListStartersRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListStartersRequest copyWith(void Function(ListStartersRequest) updates) =>
      super.copyWith((message) => updates(message as ListStartersRequest))
          as ListStartersRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListStartersRequest create() => ListStartersRequest._();
  @$core.override
  ListStartersRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListStartersRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListStartersRequest>(create);
  static ListStartersRequest? _defaultInstance;
}

/// ListStartersResponse lists the starters.
class ListStartersResponse extends $pb.GeneratedMessage {
  factory ListStartersResponse({
    $core.Iterable<Starter>? starters,
  }) {
    final result = create();
    if (starters != null) result.starters.addAll(starters);
    return result;
  }

  ListStartersResponse._();

  factory ListStartersResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListStartersResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListStartersResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<Starter>(1, _omitFieldNames ? '' : 'starters',
        subBuilder: Starter.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListStartersResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListStartersResponse copyWith(void Function(ListStartersResponse) updates) =>
      super.copyWith((message) => updates(message as ListStartersResponse))
          as ListStartersResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListStartersResponse create() => ListStartersResponse._();
  @$core.override
  ListStartersResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListStartersResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListStartersResponse>(create);
  static ListStartersResponse? _defaultInstance;

  /// Starters core can create.
  @$pb.TagNumber(1)
  $pb.PbList<Starter> get starters => $_getList(0);
}

/// CreateFromStarterRequest is the input of CreateFromStarter.
class CreateFromStarterRequest extends $pb.GeneratedMessage {
  factory CreateFromStarterRequest({
    $core.String? starterId,
    $core.String? connectionId,
    $core.String? rootId,
    $core.String? folder,
  }) {
    final result = create();
    if (starterId != null) result.starterId = starterId;
    if (connectionId != null) result.connectionId = connectionId;
    if (rootId != null) result.rootId = rootId;
    if (folder != null) result.folder = folder;
    return result;
  }

  CreateFromStarterRequest._();

  factory CreateFromStarterRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CreateFromStarterRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateFromStarterRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'starterId')
    ..aOS(2, _omitFieldNames ? '' : 'connectionId')
    ..aOS(3, _omitFieldNames ? '' : 'rootId')
    ..aOS(4, _omitFieldNames ? '' : 'folder')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateFromStarterRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateFromStarterRequest copyWith(
          void Function(CreateFromStarterRequest) updates) =>
      super.copyWith((message) => updates(message as CreateFromStarterRequest))
          as CreateFromStarterRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CreateFromStarterRequest create() => CreateFromStarterRequest._();
  @$core.override
  CreateFromStarterRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CreateFromStarterRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateFromStarterRequest>(create);
  static CreateFromStarterRequest? _defaultInstance;

  /// Starter id.
  @$pb.TagNumber(1)
  $core.String get starterId => $_getSZ(0);
  @$pb.TagNumber(1)
  set starterId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStarterId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStarterId() => $_clearField(1);

  /// Connection the tiles reference.
  @$pb.TagNumber(2)
  $core.String get connectionId => $_getSZ(1);
  @$pb.TagNumber(2)
  set connectionId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConnectionId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConnectionId() => $_clearField(2);

  /// Workspace root to write into.
  @$pb.TagNumber(3)
  $core.String get rootId => $_getSZ(2);
  @$pb.TagNumber(3)
  set rootId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRootId() => $_has(2);
  @$pb.TagNumber(3)
  void clearRootId() => $_clearField(3);

  /// Folder relative to the root. Empty is the root.
  @$pb.TagNumber(4)
  $core.String get folder => $_getSZ(3);
  @$pb.TagNumber(4)
  set folder($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFolder() => $_has(3);
  @$pb.TagNumber(4)
  void clearFolder() => $_clearField(4);
}

/// CreateFromStarterResponse reports the written files.
class CreateFromStarterResponse extends $pb.GeneratedMessage {
  factory CreateFromStarterResponse({
    $core.String? dashboardPath,
    $core.Iterable<$core.String>? queryPaths,
    DashboardError? error,
  }) {
    final result = create();
    if (dashboardPath != null) result.dashboardPath = dashboardPath;
    if (queryPaths != null) result.queryPaths.addAll(queryPaths);
    if (error != null) result.error = error;
    return result;
  }

  CreateFromStarterResponse._();

  factory CreateFromStarterResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CreateFromStarterResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateFromStarterResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'dashboardPath')
    ..pPS(2, _omitFieldNames ? '' : 'queryPaths')
    ..aOM<DashboardError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: DashboardError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateFromStarterResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateFromStarterResponse copyWith(
          void Function(CreateFromStarterResponse) updates) =>
      super.copyWith((message) => updates(message as CreateFromStarterResponse))
          as CreateFromStarterResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CreateFromStarterResponse create() => CreateFromStarterResponse._();
  @$core.override
  CreateFromStarterResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CreateFromStarterResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateFromStarterResponse>(create);
  static CreateFromStarterResponse? _defaultInstance;

  /// Path of the dashboard file relative to the root.
  @$pb.TagNumber(1)
  $core.String get dashboardPath => $_getSZ(0);
  @$pb.TagNumber(1)
  set dashboardPath($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDashboardPath() => $_has(0);
  @$pb.TagNumber(1)
  void clearDashboardPath() => $_clearField(1);

  /// Paths of the saved queries written for it.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get queryPaths => $_getList(1);

  /// Set when creation failed.
  @$pb.TagNumber(3)
  DashboardError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(DashboardError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  DashboardError ensureError() => $_ensure(2);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
