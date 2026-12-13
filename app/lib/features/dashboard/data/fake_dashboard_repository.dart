import 'dart:async';

import 'package:fixnum/fixnum.dart';

import '../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/query.pb.dart' as q;
import '../../connections/domain/cancellation.dart';
import '../domain/dashboard_models.dart';
import 'dashboard_repository.dart';

typedef RunTileCall = ({
  String sessionId,
  String rootId,
  TileSource source,
  int limitRows,
  int timeoutMs,
  String tileId,
});

typedef SaveDashboardCall = ({
  String rootId,
  String path,
  Dashboard dashboard,
  String expectedHash,
  bool force,
});

typedef CreateStarterCall = ({
  String starterId,
  String connectionId,
  String rootId,
  String folder,
});

class _StoredDashboard {
  _StoredDashboard({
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

class FakeDashboardRepository implements DashboardRepository {
  FakeDashboardRepository({pb.ChartData? defaultChartData})
    : defaultChartData =
          defaultChartData ??
          pb.ChartData(
            columns: [
              q.Column(name: 'value', kind: q.ValueKind.VALUE_KIND_INT),
            ],
            rows: [
              q.Row(values: [q.Value(intValue: Int64(1))]),
            ],
          );

  final Map<(String, String), _StoredDashboard> _store = {};
  int _clock = 0;
  int _hashSeq = 0;

  DashboardFailure? loadError;
  DashboardFailure? saveError;
  DashboardFailure? runError;
  DashboardFailure? createStarterError;
  Completer<void>? holdRun;
  Duration? runDelay;
  Future<pb.ChartData> Function(RunTileCall call)? onRunTile;

  final Map<String, pb.ChartData> resultsByTileId = {};
  final Map<String, pb.ChartData> resultsBySql = {};
  final Map<String, pb.ChartData> resultsBySavedPath = {};
  final Map<String, DashboardFailure> errorsByTileId = {};
  final Map<String, DashboardFailure> errorsBySql = {};
  final Map<String, DashboardFailure> errorsBySavedPath = {};

  pb.ChartData defaultChartData;

  List<StarterInfo> starters = [
    StarterInfo(
      id: 'postgres-activity',
      title: 'PostgreSQL activity',
      description: 'Active connections, transactions and cache hit ratio.',
      engines: const ['postgres'],
    ),
    StarterInfo(
      id: 'mysql-activity',
      title: 'MySQL activity',
      description: 'Threads, queries per second and InnoDB buffer pool.',
      engines: const ['mysql'],
    ),
  ];

  /// Optional engine map (`connectionId -> engineId`) for starter validation.
  final Map<String, String> connectionEngines = {};

  final List<(String, String)> loadCalls = [];
  final List<SaveDashboardCall> saveCalls = [];
  final List<RunTileCall> runCalls = [];
  final List<CreateStarterCall> createStarterCalls = [];

  void putDashboard(
    String rootId,
    String path,
    Dashboard dashboard, {
    bool readOnly = false,
    String? hash,
    DateTime? mtime,
  }) {
    _store[(rootId, path)] = _StoredDashboard(
      dashboard: dashboard,
      hash: hash ?? 'h-${++_hashSeq}',
      mtime:
          mtime ?? DateTime.utc(2026, 12, 1).add(Duration(seconds: ++_clock)),
      readOnly:
          readOnly || dashboard.formatVersion > DashboardLimits.formatVersion,
    );
  }

  void editExternally(
    String rootId,
    String path,
    Dashboard dashboard, {
    bool readOnly = false,
  }) => putDashboard(rootId, path, dashboard, readOnly: readOnly);

  void deleteExternally(String rootId, String path) =>
      _store.remove((rootId, path));

  Dashboard? storedDashboard(String rootId, String path) =>
      _store[(rootId, path)]?.dashboard;

  String? storedHash(String rootId, String path) =>
      _store[(rootId, path)]?.hash;

  bool hasDashboard(String rootId, String path) =>
      _store.containsKey((rootId, path));

  @override
  Future<LoadedDashboard> loadDashboard(String rootId, String path) async {
    loadCalls.add((rootId, path));
    if (loadError case final err?) throw err;
    _validateDashboardPath(path);
    final stored = _store[(rootId, path)];
    if (stored == null) {
      throw DashboardFailure(
        DashboardErrorKind.notFound,
        '$path does not exist',
      );
    }
    return LoadedDashboard(
      dashboard: stored.dashboard,
      hash: stored.hash,
      mtime: stored.mtime,
      readOnly: stored.readOnly,
    );
  }

  @override
  Future<SavedDashboard> saveDashboard({
    required String rootId,
    required String path,
    required Dashboard dashboard,
    String expectedHash = '',
    bool force = false,
  }) async {
    saveCalls.add((
      rootId: rootId,
      path: path,
      dashboard: dashboard,
      expectedHash: expectedHash,
      force: force,
    ));
    if (saveError case final err?) throw err;
    _validateDashboardPath(path);

    final existing = _store[(rootId, path)];
    if (dashboard.formatVersion > DashboardLimits.formatVersion ||
        (existing?.readOnly ?? false)) {
      throw const DashboardFailure(
        DashboardErrorKind.unsupportedVersion,
        'This dashboard format version is newer than core supports and is read-only.',
      );
    }
    _validateDashboard(dashboard);

    if (!force) {
      if (expectedHash.isEmpty && existing != null) {
        throw DashboardFailure(
          DashboardErrorKind.conflict,
          '$path already exists on disk',
          currentHash: existing.hash,
        );
      }
      if (expectedHash.isNotEmpty &&
          (existing == null || existing.hash != expectedHash)) {
        throw DashboardFailure(
          DashboardErrorKind.conflict,
          existing == null
              ? '$path was deleted on disk'
              : '$path changed on disk',
          currentHash: existing?.hash ?? '',
        );
      }
    }

    final hash = 'h-${++_hashSeq}';
    final mtime = DateTime.utc(2026, 12, 1).add(Duration(seconds: ++_clock));
    _store[(rootId, path)] = _StoredDashboard(
      dashboard: dashboard,
      hash: hash,
      mtime: mtime,
      readOnly: false,
    );
    return SavedDashboard(hash: hash, mtime: mtime);
  }

  @override
  Future<pb.ChartData> runTile({
    required String sessionId,
    required String rootId,
    required TileSource source,
    int limitRows = 0,
    int timeoutMs = 0,
    String tileId = '',
    CancellationToken? cancel,
  }) async {
    final call = (
      sessionId: sessionId,
      rootId: rootId,
      source: source,
      limitRows: limitRows,
      timeoutMs: timeoutMs,
      tileId: tileId,
    );
    runCalls.add(call);
    if (cancel?.isCancelled ?? false) throw const OperationCancelled();

    if (holdRun case final gate?) {
      await Future.any<void>([
        gate.future,
        if (cancel != null) cancel.whenCancelled,
      ]);
      if (cancel?.isCancelled ?? false) throw const OperationCancelled();
    }
    if (runDelay case final delay?) {
      await Future.any<void>([
        Future<void>.delayed(delay),
        if (cancel != null) cancel.whenCancelled,
      ]);
      if (cancel?.isCancelled ?? false) throw const OperationCancelled();
    }

    if (errorsByTileId[tileId] case final err?) throw err;
    switch (source.query) {
      case SavedQuerySource(:final path):
        if (errorsBySavedPath[path] case final err?) throw err;
      case InlineQuerySource(:final sql):
        if (errorsBySql[sql] case final err?) throw err;
      case null:
        throw const DashboardFailure(
          DashboardErrorKind.invalid,
          'the tile has no query',
        );
    }
    if (runError case final err?) throw err;

    if (onRunTile case final handler?) {
      final data = await handler(call);
      if (cancel?.isCancelled ?? false) throw const OperationCancelled();
      return data.deepCopy()..freeze();
    }

    final pb.ChartData data;
    if (resultsByTileId[tileId] case final byId?) {
      data = byId;
    } else {
      data = switch (source.query) {
        SavedQuerySource(:final path) =>
          resultsBySavedPath[path] ?? defaultChartData,
        InlineQuerySource(:final sql) => resultsBySql[sql] ?? defaultChartData,
        null => defaultChartData,
      };
    }
    return data.deepCopy()..freeze();
  }

  @override
  Future<List<StarterInfo>> listStarters() async => List.of(starters);

  @override
  Future<CreatedStarter> createFromStarter({
    required String starterId,
    required String connectionId,
    required String rootId,
    String folder = '',
  }) async {
    createStarterCalls.add((
      starterId: starterId,
      connectionId: connectionId,
      rootId: rootId,
      folder: folder,
    ));
    if (createStarterError case final err?) throw err;

    final starter = starters.where((s) => s.id == starterId).firstOrNull;
    if (starter == null) {
      throw const DashboardFailure(
        DashboardErrorKind.notFound,
        'unknown starter',
      );
    }
    if (connectionEngines.isNotEmpty) {
      final engineId = connectionEngines[connectionId];
      if (engineId == null) {
        throw const DashboardFailure(
          DashboardErrorKind.connectionNotFound,
          'the connection does not exist',
        );
      }
      if (!starter.engines.contains(engineId)) {
        throw DashboardFailure(
          DashboardErrorKind.unsupportedEngine,
          'this starter does not work on the connection\'s engine',
          hint: 'Pick a starter made for $engineId.',
        );
      }
    }

    final prefix = folder.isEmpty ? '' : '$folder/';
    var candidate = '$prefix$starterId${DashboardLimits.fileSuffix}';
    var suffix = 2;
    while (_store.containsKey((rootId, candidate))) {
      candidate = '$prefix$starterId-$suffix${DashboardLimits.fileSuffix}';
      suffix++;
    }
    final queryPath = '$prefix$starterId/overview.sql';
    putDashboard(
      rootId,
      candidate,
      Dashboard(
        title: starter.title,
        description: starter.description,
        refreshIntervalSeconds: 30,
        tiles: [
          DashboardTile(
            id: 'overview',
            title: starter.title,
            source: TileSource(
              connection: connectionId,
              query: SavedQuerySource(queryPath),
            ),
            chart: const TableChartSpec(),
            layout: const TileLayout(x: 0, y: 0, w: 6, h: 3),
          ),
        ],
      ),
    );
    return CreatedStarter(dashboardPath: candidate, queryPaths: [queryPath]);
  }
}

void _validateDashboardPath(String path) {
  final base = path.split('/').last;
  if (!path.endsWith(DashboardLimits.fileSuffix) ||
      base == DashboardLimits.fileSuffix) {
    throw const DashboardFailure(
      DashboardErrorKind.invalid,
      'path: a dashboard file name ends in ${DashboardLimits.fileSuffix}',
    );
  }
}

void _validateDashboard(Dashboard d) {
  if (d.tiles.length > DashboardLimits.maxTiles) {
    throw const DashboardFailure(
      DashboardErrorKind.invalid,
      'tiles: at most ${DashboardLimits.maxTiles} tiles',
    );
  }
  final seenIds = <String>{};
  for (var i = 0; i < d.tiles.length; i++) {
    final t = d.tiles[i];
    final p = 'tiles[$i]';
    if (t.id.isEmpty) {
      throw DashboardFailure(DashboardErrorKind.invalid, '$p.id: required');
    }
    if (!seenIds.add(t.id)) {
      throw DashboardFailure(DashboardErrorKind.invalid, '$p.id: duplicate id');
    }
    switch (t.source.query) {
      case SavedQuerySource(:final path):
        if (path.endsWith('.mongo.js')) {
          throw DashboardFailure(
            DashboardErrorKind.unsupportedEngine,
            '$p.source.saved_query.path: a .mongo.js script cannot back a tile',
          );
        }
        if (path.isEmpty ||
            path.startsWith('/') ||
            path.contains('..') ||
            path.contains('\\') ||
            path.contains(':') ||
            !path.endsWith('.sql')) {
          throw DashboardFailure(
            DashboardErrorKind.invalid,
            '$p.source.saved_query.path: must be a relative .sql file',
          );
        }
      case InlineQuerySource(:final sql):
        if (sql.trim().isEmpty) {
          throw DashboardFailure(
            DashboardErrorKind.invalid,
            '$p.source.inline.sql: required',
          );
        }
      case null:
        throw DashboardFailure(
          DashboardErrorKind.invalid,
          '$p.source: needs saved_query or inline',
        );
    }
    if (t.accumulate.maxPoints > DashboardLimits.maxAccumulatePoints) {
      throw DashboardFailure(
        DashboardErrorKind.invalid,
        '$p.accumulate.max_points: at most ${DashboardLimits.maxAccumulatePoints}',
      );
    }
    if (t.chart case KpiChartSpec(:final thresholds)) {
      if (thresholds.length > DashboardLimits.maxThresholds) {
        throw DashboardFailure(
          DashboardErrorKind.invalid,
          '$p.chart.kpi.thresholds: at most ${DashboardLimits.maxThresholds}',
        );
      }
      for (final th in thresholds) {
        if (!th.atLeast.isFinite) {
          throw DashboardFailure(
            DashboardErrorKind.invalid,
            '$p.chart.kpi.thresholds: must be finite',
          );
        }
      }
    }
    if (t.layout.w < DashboardLimits.minTileWidth ||
        t.layout.h < DashboardLimits.minTileHeight ||
        t.layout.x < 0 ||
        t.layout.y < 0 ||
        t.layout.right > DashboardLimits.gridColumns) {
      throw DashboardFailure(
        DashboardErrorKind.invalid,
        '$p.layout: invalid tile bounds',
      );
    }
  }
}
