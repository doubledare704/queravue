import 'package:flutter/foundation.dart';

import '../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../connections/domain/models.dart';

abstract final class DashboardLimits {
  static const int formatVersion = 1;
  static const String fileSuffix = '.qvdash.json';
  static const int maxTiles = 64;
  static const int maxFileBytes = 256 * 1024;
  static const int gridColumns = 12;
  static const int minTileWidth = 2;
  static const int minTileHeight = 2;
  static const int defaultTileWidth = 4;
  static const int defaultTileHeight = 3;
  static const int defaultAccumulatePoints = 120;
  static const int maxAccumulatePoints = 720;
  static const int maxThresholds = 16;
  static const int maxRows = 5000;
  static const int minProductionRefreshSeconds = 15;
  static const List<int> refreshIntervalOptions = [0, 5, 10, 30, 60, 300];
}

enum DashboardErrorKind {
  unspecified,
  notReadOnly,
  tooLarge,
  conflict,
  unsupportedEngine,
  connectionNotFound,
  unsupportedVersion,
  invalid,
  notFound,
  timeout,
  queryFailed,
  readOnlyUnavailable,
}

@immutable
class DashboardFailure implements Exception {
  const DashboardFailure(
    this.kind,
    this.message, {
    this.hint = '',
    this.currentHash = '',
    this.coreUnavailable = false,
    this.sessionLost = false,
  });

  final DashboardErrorKind kind;
  final String message;
  final String hint;
  final String currentHash;
  final bool coreUnavailable;
  final bool sessionLost;

  bool get isConflict => kind == DashboardErrorKind.conflict;
  bool get isConnectionNotFound =>
      kind == DashboardErrorKind.connectionNotFound;

  @override
  String toString() => hint.isEmpty ? message : '$message. $hint';

  @override
  bool operator ==(Object other) =>
      other is DashboardFailure &&
      other.kind == kind &&
      other.message == message &&
      other.hint == hint &&
      other.currentHash == currentHash &&
      other.coreUnavailable == coreUnavailable &&
      other.sessionLost == sessionLost;

  @override
  int get hashCode => Object.hash(
    kind,
    message,
    hint,
    currentHash,
    coreUnavailable,
    sessionLost,
  );
}

@immutable
class Dashboard {
  Dashboard({
    this.formatVersion = DashboardLimits.formatVersion,
    this.title = '',
    this.description = '',
    this.refreshIntervalSeconds = 0,
    List<DashboardTile> tiles = const [],
  }) : tiles = List<DashboardTile>.unmodifiable(tiles);

  const Dashboard.empty({
    this.formatVersion = DashboardLimits.formatVersion,
    this.title = '',
    this.description = '',
    this.refreshIntervalSeconds = 0,
  }) : tiles = const [];

  factory Dashboard.fromProto(pb.Dashboard proto) => Dashboard(
    formatVersion: proto.formatVersion == 0
        ? DashboardLimits.formatVersion
        : proto.formatVersion,
    title: proto.title,
    description: proto.description,
    refreshIntervalSeconds: proto.hasRefresh()
        ? proto.refresh.intervalSeconds
        : 0,
    tiles: [for (final t in proto.tiles) DashboardTile.fromProto(t)],
  );

  final int formatVersion;
  final String title;
  final String description;
  final int refreshIntervalSeconds;
  final List<DashboardTile> tiles;

  Dashboard copyWith({
    int? formatVersion,
    String? title,
    String? description,
    int? refreshIntervalSeconds,
    List<DashboardTile>? tiles,
  }) => Dashboard(
    formatVersion: formatVersion ?? this.formatVersion,
    title: title ?? this.title,
    description: description ?? this.description,
    refreshIntervalSeconds:
        refreshIntervalSeconds ?? this.refreshIntervalSeconds,
    tiles: tiles ?? this.tiles,
  );

  pb.Dashboard toProto() => pb.Dashboard(
    formatVersion: formatVersion,
    title: title,
    description: description,
    refresh: pb.RefreshPolicy(intervalSeconds: refreshIntervalSeconds),
    tiles: [for (final t in tiles) t.toProto()],
  );

  @override
  bool operator ==(Object other) =>
      other is Dashboard &&
      other.formatVersion == formatVersion &&
      other.title == title &&
      other.description == description &&
      other.refreshIntervalSeconds == refreshIntervalSeconds &&
      listEquals(other.tiles, tiles);

  @override
  int get hashCode => Object.hash(
    formatVersion,
    title,
    description,
    refreshIntervalSeconds,
    Object.hashAll(tiles),
  );
}

@immutable
class DashboardTile {
  const DashboardTile({
    required this.id,
    this.title = '',
    this.source = const TileSource(),
    this.chart = const TableChartSpec(),
    this.accumulate = const AccumulateConfig(),
    this.refreshOverrideSeconds,
    this.layout = const TileLayout(),
  });

  factory DashboardTile.fromProto(pb.Tile proto) => DashboardTile(
    id: proto.id,
    title: proto.title,
    source: proto.hasSource()
        ? TileSource.fromProto(proto.source)
        : const TileSource(),
    chart: proto.hasChart()
        ? TileChartSpec.fromProto(proto.chart)
        : const TableChartSpec(),
    accumulate: proto.hasAccumulate()
        ? AccumulateConfig.fromProto(proto.accumulate)
        : const AccumulateConfig(),
    refreshOverrideSeconds: proto.hasRefreshOverride()
        ? proto.refreshOverride.intervalSeconds
        : null,
    layout: proto.hasLayout()
        ? TileLayout.fromProto(proto.layout)
        : const TileLayout(),
  );

  final String id;
  final String title;
  final TileSource source;
  final TileChartSpec chart;
  final AccumulateConfig accumulate;
  final int? refreshOverrideSeconds;
  final TileLayout layout;

  DashboardTile copyWith({
    String? id,
    String? title,
    TileSource? source,
    TileChartSpec? chart,
    AccumulateConfig? accumulate,
    int? refreshOverrideSeconds,
    bool clearRefreshOverride = false,
    TileLayout? layout,
  }) => DashboardTile(
    id: id ?? this.id,
    title: title ?? this.title,
    source: source ?? this.source,
    chart: chart ?? this.chart,
    accumulate: accumulate ?? this.accumulate,
    refreshOverrideSeconds: clearRefreshOverride
        ? null
        : (refreshOverrideSeconds ?? this.refreshOverrideSeconds),
    layout: layout ?? this.layout,
  );

  pb.Tile toProto() => pb.Tile(
    id: id,
    title: title,
    source: source.toProto(),
    chart: chart.toProto(),
    accumulate: accumulate.enabled || accumulate.maxPoints != 0
        ? accumulate.toProto()
        : null,
    refreshOverride: refreshOverrideSeconds == null
        ? null
        : pb.RefreshPolicy(intervalSeconds: refreshOverrideSeconds!),
    layout: layout.toProto(),
  );

  @override
  bool operator ==(Object other) =>
      other is DashboardTile &&
      other.id == id &&
      other.title == title &&
      other.source == source &&
      other.chart == chart &&
      other.accumulate == accumulate &&
      other.refreshOverrideSeconds == refreshOverrideSeconds &&
      other.layout == layout;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    source,
    chart,
    accumulate,
    refreshOverrideSeconds,
    layout,
  );
}

sealed class TileQuery {
  const TileQuery();

  bool get isConfigured;
}

@immutable
class SavedQuerySource extends TileQuery {
  const SavedQuerySource(this.path);

  final String path;

  @override
  bool get isConfigured => path.trim().isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is SavedQuerySource && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

@immutable
class InlineQuerySource extends TileQuery {
  const InlineQuerySource(this.sql);

  final String sql;

  @override
  bool get isConfigured => sql.trim().isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is InlineQuerySource && other.sql == sql;

  @override
  int get hashCode => sql.hashCode;
}

@immutable
class TileSource {
  const TileSource({this.connection = '', this.query});

  factory TileSource.fromProto(pb.TileSource proto) => TileSource(
    connection: proto.connection,
    query: switch (proto.whichQuery()) {
      pb.TileSource_Query.savedQuery => SavedQuerySource(proto.savedQuery.path),
      pb.TileSource_Query.inline => InlineQuerySource(proto.inline.sql),
      pb.TileSource_Query.notSet => null,
    },
  );

  final String connection;
  final TileQuery? query;

  TileSource copyWith({
    String? connection,
    TileQuery? query,
    bool clearQuery = false,
  }) => TileSource(
    connection: connection ?? this.connection,
    query: clearQuery ? null : (query ?? this.query),
  );

  pb.TileSource toProto() => switch (query) {
    SavedQuerySource(:final path) => pb.TileSource(
      connection: connection,
      savedQuery: pb.SavedQueryRef(path: path),
    ),
    InlineQuerySource(:final sql) => pb.TileSource(
      connection: connection,
      inline: pb.InlineQuery(sql: sql),
    ),
    null => pb.TileSource(connection: connection),
  };

  @override
  bool operator ==(Object other) =>
      other is TileSource &&
      other.connection == connection &&
      other.query == query;

  @override
  int get hashCode => Object.hash(connection, query);
}

@immutable
class AccumulateConfig {
  const AccumulateConfig({this.enabled = false, this.maxPoints = 0});

  factory AccumulateConfig.fromProto(pb.AccumulatePolicy proto) =>
      AccumulateConfig(enabled: proto.enabled, maxPoints: proto.maxPoints);

  final bool enabled;
  final int maxPoints;

  int get effectiveMaxPoints => maxPoints <= 0
      ? DashboardLimits.defaultAccumulatePoints
      : maxPoints.clamp(1, DashboardLimits.maxAccumulatePoints);

  AccumulateConfig copyWith({bool? enabled, int? maxPoints}) =>
      AccumulateConfig(
        enabled: enabled ?? this.enabled,
        maxPoints: maxPoints ?? this.maxPoints,
      );

  pb.AccumulatePolicy toProto() =>
      pb.AccumulatePolicy(enabled: enabled, maxPoints: maxPoints);

  @override
  bool operator ==(Object other) =>
      other is AccumulateConfig &&
      other.enabled == enabled &&
      other.maxPoints == maxPoints;

  @override
  int get hashCode => Object.hash(enabled, maxPoints);
}

@immutable
class TileLayout {
  const TileLayout({
    this.x = 0,
    this.y = 0,
    this.w = DashboardLimits.defaultTileWidth,
    this.h = DashboardLimits.defaultTileHeight,
  });

  factory TileLayout.fromProto(pb.Layout proto) => TileLayout(
    x: proto.x,
    y: proto.y,
    w: proto.w == 0 ? DashboardLimits.defaultTileWidth : proto.w,
    h: proto.h == 0 ? DashboardLimits.defaultTileHeight : proto.h,
  );

  final int x;
  final int y;
  final int w;
  final int h;

  int get right => x + w;
  int get bottom => y + h;

  TileLayout copyWith({int? x, int? y, int? w, int? h}) => TileLayout(
    x: x ?? this.x,
    y: y ?? this.y,
    w: w ?? this.w,
    h: h ?? this.h,
  );

  pb.Layout toProto() => pb.Layout(x: x, y: y, w: w, h: h);

  @override
  bool operator ==(Object other) =>
      other is TileLayout &&
      other.x == x &&
      other.y == y &&
      other.w == w &&
      other.h == h;

  @override
  int get hashCode => Object.hash(x, y, w, h);
}

enum ChartType {
  line('Line'),
  bar('Bar'),
  pie('Pie'),
  kpi('KPI'),
  table('Table');

  const ChartType(this.label);
  final String label;
}

enum BarOrientation { vertical, horizontal }

enum BarMode { grouped, stacked }

enum ThresholdTone {
  neutral('Neutral'),
  positive('Positive'),
  warning('Warning'),
  critical('Critical');

  const ThresholdTone(this.label);
  final String label;
}

@immutable
class KpiThreshold {
  const KpiThreshold({
    required this.atLeast,
    this.tone = ThresholdTone.neutral,
  });

  factory KpiThreshold.fromProto(pb.KpiThreshold proto) => KpiThreshold(
    atLeast: proto.atLeast,
    tone: switch (proto.tone) {
      pb.ThresholdTone.THRESHOLD_TONE_POSITIVE => ThresholdTone.positive,
      pb.ThresholdTone.THRESHOLD_TONE_WARNING => ThresholdTone.warning,
      pb.ThresholdTone.THRESHOLD_TONE_CRITICAL => ThresholdTone.critical,
      _ => ThresholdTone.neutral,
    },
  );

  final double atLeast;
  final ThresholdTone tone;

  KpiThreshold copyWith({double? atLeast, ThresholdTone? tone}) =>
      KpiThreshold(atLeast: atLeast ?? this.atLeast, tone: tone ?? this.tone);

  pb.KpiThreshold toProto() => pb.KpiThreshold(
    atLeast: atLeast,
    tone: switch (tone) {
      ThresholdTone.neutral => pb.ThresholdTone.THRESHOLD_TONE_UNSPECIFIED,
      ThresholdTone.positive => pb.ThresholdTone.THRESHOLD_TONE_POSITIVE,
      ThresholdTone.warning => pb.ThresholdTone.THRESHOLD_TONE_WARNING,
      ThresholdTone.critical => pb.ThresholdTone.THRESHOLD_TONE_CRITICAL,
    },
  );

  @override
  bool operator ==(Object other) =>
      other is KpiThreshold && other.atLeast == atLeast && other.tone == tone;

  @override
  int get hashCode => Object.hash(atLeast, tone);
}

sealed class TileChartSpec {
  const TileChartSpec();

  factory TileChartSpec.fromProto(pb.ChartSpec proto) =>
      switch (proto.whichKind()) {
        pb.ChartSpec_Kind.line => LineChartSpec.fromProto(proto.line),
        pb.ChartSpec_Kind.bar => BarChartSpec.fromProto(proto.bar),
        pb.ChartSpec_Kind.pie => PieChartSpec.fromProto(proto.pie),
        pb.ChartSpec_Kind.kpi => KpiChartSpec.fromProto(proto.kpi),
        pb.ChartSpec_Kind.table => TableChartSpec.fromProto(proto.table),
        pb.ChartSpec_Kind.notSet => const TableChartSpec(),
      };

  ChartType get type;

  /// Returns an immutable snapshot for [DashboardChart].
  pb.ChartSpec toProto();
}

@immutable
class LineChartSpec extends TileChartSpec {
  LineChartSpec({
    this.xColumn = '',
    List<String> yColumns = const [],
    this.seriesColumn = '',
    this.area = false,
  }) : yColumns = List<String>.unmodifiable(yColumns);

  const LineChartSpec.empty({
    this.xColumn = '',
    this.seriesColumn = '',
    this.area = false,
  }) : yColumns = const [];

  factory LineChartSpec.fromProto(pb.LineChart proto) => LineChartSpec(
    xColumn: proto.xColumn,
    yColumns: proto.yColumns,
    seriesColumn: proto.seriesColumn,
    area: proto.area,
  );

  final String xColumn;
  final List<String> yColumns;
  final String seriesColumn;
  final bool area;

  @override
  ChartType get type => ChartType.line;

  LineChartSpec copyWith({
    String? xColumn,
    List<String>? yColumns,
    String? seriesColumn,
    bool? area,
  }) => LineChartSpec(
    xColumn: xColumn ?? this.xColumn,
    yColumns: yColumns ?? this.yColumns,
    seriesColumn: seriesColumn ?? this.seriesColumn,
    area: area ?? this.area,
  );

  @override
  pb.ChartSpec toProto() => pb.ChartSpec(
    line: pb.LineChart(
      xColumn: xColumn,
      yColumns: yColumns,
      seriesColumn: seriesColumn,
      area: area,
    ),
  )..freeze();

  @override
  bool operator ==(Object other) =>
      other is LineChartSpec &&
      other.xColumn == xColumn &&
      listEquals(other.yColumns, yColumns) &&
      other.seriesColumn == seriesColumn &&
      other.area == area;

  @override
  int get hashCode =>
      Object.hash(xColumn, Object.hashAll(yColumns), seriesColumn, area);
}

@immutable
class BarChartSpec extends TileChartSpec {
  BarChartSpec({
    this.categoryColumn = '',
    List<String> valueColumns = const [],
    this.seriesColumn = '',
    this.orientation = BarOrientation.vertical,
    this.mode = BarMode.grouped,
  }) : valueColumns = List<String>.unmodifiable(valueColumns);

  const BarChartSpec.empty({
    this.categoryColumn = '',
    this.seriesColumn = '',
    this.orientation = BarOrientation.vertical,
    this.mode = BarMode.grouped,
  }) : valueColumns = const [];

  factory BarChartSpec.fromProto(pb.BarChart proto) => BarChartSpec(
    categoryColumn: proto.categoryColumn,
    valueColumns: proto.valueColumns,
    seriesColumn: proto.seriesColumn,
    orientation:
        proto.orientation == pb.BarOrientation.BAR_ORIENTATION_HORIZONTAL
        ? BarOrientation.horizontal
        : BarOrientation.vertical,
    mode: proto.mode == pb.BarMode.BAR_MODE_STACKED
        ? BarMode.stacked
        : BarMode.grouped,
  );

  final String categoryColumn;
  final List<String> valueColumns;
  final String seriesColumn;
  final BarOrientation orientation;
  final BarMode mode;

  @override
  ChartType get type => ChartType.bar;

  BarChartSpec copyWith({
    String? categoryColumn,
    List<String>? valueColumns,
    String? seriesColumn,
    BarOrientation? orientation,
    BarMode? mode,
  }) => BarChartSpec(
    categoryColumn: categoryColumn ?? this.categoryColumn,
    valueColumns: valueColumns ?? this.valueColumns,
    seriesColumn: seriesColumn ?? this.seriesColumn,
    orientation: orientation ?? this.orientation,
    mode: mode ?? this.mode,
  );

  @override
  pb.ChartSpec toProto() => pb.ChartSpec(
    bar: pb.BarChart(
      categoryColumn: categoryColumn,
      valueColumns: valueColumns,
      seriesColumn: seriesColumn,
      orientation: orientation == BarOrientation.horizontal
          ? pb.BarOrientation.BAR_ORIENTATION_HORIZONTAL
          : pb.BarOrientation.BAR_ORIENTATION_VERTICAL,
      mode: mode == BarMode.stacked
          ? pb.BarMode.BAR_MODE_STACKED
          : pb.BarMode.BAR_MODE_GROUPED,
    ),
  )..freeze();

  @override
  bool operator ==(Object other) =>
      other is BarChartSpec &&
      other.categoryColumn == categoryColumn &&
      listEquals(other.valueColumns, valueColumns) &&
      other.seriesColumn == seriesColumn &&
      other.orientation == orientation &&
      other.mode == mode;

  @override
  int get hashCode => Object.hash(
    categoryColumn,
    Object.hashAll(valueColumns),
    seriesColumn,
    orientation,
    mode,
  );
}

@immutable
class PieChartSpec extends TileChartSpec {
  const PieChartSpec({
    this.labelColumn = '',
    this.valueColumn = '',
    this.donut = false,
  });

  factory PieChartSpec.fromProto(pb.PieChart proto) => PieChartSpec(
    labelColumn: proto.labelColumn,
    valueColumn: proto.valueColumn,
    donut: proto.donut,
  );

  final String labelColumn;
  final String valueColumn;
  final bool donut;

  @override
  ChartType get type => ChartType.pie;

  PieChartSpec copyWith({
    String? labelColumn,
    String? valueColumn,
    bool? donut,
  }) => PieChartSpec(
    labelColumn: labelColumn ?? this.labelColumn,
    valueColumn: valueColumn ?? this.valueColumn,
    donut: donut ?? this.donut,
  );

  @override
  pb.ChartSpec toProto() => pb.ChartSpec(
    pie: pb.PieChart(
      labelColumn: labelColumn,
      valueColumn: valueColumn,
      donut: donut,
    ),
  )..freeze();

  @override
  bool operator ==(Object other) =>
      other is PieChartSpec &&
      other.labelColumn == labelColumn &&
      other.valueColumn == valueColumn &&
      other.donut == donut;

  @override
  int get hashCode => Object.hash(labelColumn, valueColumn, donut);
}

@immutable
class KpiChartSpec extends TileChartSpec {
  KpiChartSpec({
    this.valueColumn = '',
    this.unit = '',
    this.showDelta = false,
    this.showSparkline = false,
    List<KpiThreshold> thresholds = const [],
  }) : thresholds = List<KpiThreshold>.unmodifiable(thresholds);

  const KpiChartSpec.empty({
    this.valueColumn = '',
    this.unit = '',
    this.showDelta = false,
    this.showSparkline = false,
  }) : thresholds = const [];

  factory KpiChartSpec.fromProto(pb.KpiChart proto) => KpiChartSpec(
    valueColumn: proto.valueColumn,
    unit: proto.unit,
    showDelta: proto.showDelta,
    showSparkline: proto.showSparkline,
    thresholds: [for (final t in proto.thresholds) KpiThreshold.fromProto(t)],
  );

  final String valueColumn;
  final String unit;
  final bool showDelta;
  final bool showSparkline;
  final List<KpiThreshold> thresholds;

  @override
  ChartType get type => ChartType.kpi;

  KpiChartSpec copyWith({
    String? valueColumn,
    String? unit,
    bool? showDelta,
    bool? showSparkline,
    List<KpiThreshold>? thresholds,
  }) => KpiChartSpec(
    valueColumn: valueColumn ?? this.valueColumn,
    unit: unit ?? this.unit,
    showDelta: showDelta ?? this.showDelta,
    showSparkline: showSparkline ?? this.showSparkline,
    thresholds: thresholds ?? this.thresholds,
  );

  @override
  pb.ChartSpec toProto() => pb.ChartSpec(
    kpi: pb.KpiChart(
      valueColumn: valueColumn,
      unit: unit,
      showDelta: showDelta,
      showSparkline: showSparkline,
      thresholds: [for (final t in thresholds) t.toProto()],
    ),
  )..freeze();

  @override
  bool operator ==(Object other) =>
      other is KpiChartSpec &&
      other.valueColumn == valueColumn &&
      other.unit == unit &&
      other.showDelta == showDelta &&
      other.showSparkline == showSparkline &&
      listEquals(other.thresholds, thresholds);

  @override
  int get hashCode => Object.hash(
    valueColumn,
    unit,
    showDelta,
    showSparkline,
    Object.hashAll(thresholds),
  );
}

@immutable
class TableChartSpec extends TileChartSpec {
  const TableChartSpec({this.columns = const []});

  TableChartSpec.withColumns(List<String> columns)
    : columns = List<String>.unmodifiable(columns);

  factory TableChartSpec.fromProto(pb.TableChart proto) =>
      TableChartSpec.withColumns(proto.columns);

  final List<String> columns;

  @override
  ChartType get type => ChartType.table;

  TableChartSpec copyWith({List<String>? columns}) =>
      TableChartSpec.withColumns(columns ?? this.columns);

  @override
  pb.ChartSpec toProto() =>
      pb.ChartSpec(table: pb.TableChart(columns: columns))..freeze();

  @override
  bool operator ==(Object other) =>
      other is TableChartSpec && listEquals(other.columns, columns);

  @override
  int get hashCode => Object.hashAll(columns);
}

enum TileRunPhase { idle, running, ready, failed }

@immutable
class TileRunState {
  const TileRunState({
    this.phase = TileRunPhase.idle,
    this.data,
    this.error,
    this.lateCount = 0,
    this.consecutiveFailures = 0,
    this.lastRunAt,
  });

  final TileRunPhase phase;
  final pb.ChartData? data;
  final DashboardFailure? error;
  final int lateCount;
  final int consecutiveFailures;
  final DateTime? lastRunAt;

  bool get isRunning => phase == TileRunPhase.running;
  bool get hasData => data != null;

  TileRunState copyWith({
    TileRunPhase? phase,
    pb.ChartData? data,
    bool clearData = false,
    DashboardFailure? error,
    bool clearError = false,
    int? lateCount,
    int? consecutiveFailures,
    DateTime? lastRunAt,
  }) => TileRunState(
    phase: phase ?? this.phase,
    data: clearData ? null : (data ?? this.data),
    error: clearError ? null : (error ?? this.error),
    lateCount: lateCount ?? this.lateCount,
    consecutiveFailures: consecutiveFailures ?? this.consecutiveFailures,
    lastRunAt: lastRunAt ?? this.lastRunAt,
  );
}

@immutable
class LoadedDashboard {
  const LoadedDashboard({
    required this.dashboard,
    required this.hash,
    required this.mtime,
    required this.readOnly,
  });

  final Dashboard dashboard;
  final String hash;
  final DateTime mtime;
  final bool readOnly;
}

@immutable
class SavedDashboard {
  const SavedDashboard({required this.hash, required this.mtime});

  final String hash;
  final DateTime mtime;
}

@immutable
class StarterInfo {
  StarterInfo({
    required this.id,
    required this.title,
    required this.description,
    List<String> engines = const [],
  }) : engines = List<String>.unmodifiable(engines);

  final String id;
  final String title;
  final String description;
  final List<String> engines;
}

@immutable
class CreatedStarter {
  CreatedStarter({
    required this.dashboardPath,
    List<String> queryPaths = const [],
  }) : queryPaths = List<String>.unmodifiable(queryPaths);

  final String dashboardPath;
  final List<String> queryPaths;
}

ConnectionProfile? resolveConnectionProfile(
  List<ConnectionProfile> profiles,
  String connectionRef,
) {
  if (connectionRef.isEmpty) return null;
  for (final p in profiles) {
    if (p.id == connectionRef) return p;
  }
  for (final p in profiles) {
    if (p.name == connectionRef) return p;
  }
  return null;
}

bool connectionSupportsTiles(
  ConnectionProfile profile,
  List<EngineSpec> engines,
) {
  final engine = engines.where((e) => e.id == profile.engineId).firstOrNull;
  if (engine == null) return true;
  return engine.capabilities.contains('execute') ||
      engine.capabilities.contains('shell');
}
