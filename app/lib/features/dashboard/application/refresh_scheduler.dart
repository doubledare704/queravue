import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../connections/application/connections_controller.dart';
import '../../connections/domain/cancellation.dart';
import '../../connections/domain/models.dart';
import '../data/dashboard_repository.dart';
import '../domain/accumulate_buffer.dart';
import '../domain/dashboard_models.dart';
import 'tile_runner.dart';

typedef Clock = DateTime Function();
typedef TimerFactory = Timer Function(
  Duration duration,
  void Function() callback,
);
typedef ConnectionResolver = ConnectionProfile? Function(String connectionRef);
typedef EngineSupportCheck = bool Function(ConnectionProfile profile);
typedef TileQueryExecutor = Future<pb.ChartData> Function({
  required String sessionId,
  required String rootId,
  required DashboardTile tile,
  int limitRows,
  int timeoutMs,
  required CancellationToken cancel,
});

DateTime _defaultClock() => DateTime.now().toUtc();

@immutable
class TileRefreshState {
  const TileRefreshState({
    this.phase = TileRunPhase.idle,
    this.data,
    this.error,
    this.previousValue,
    this.accumulatedPoints = const [],
    this.lateCount = 0,
    this.consecutiveFailures = 0,
    this.effectiveIntervalSeconds = 0,
    this.isProduction = false,
    this.lastRunAt,
    this.nextRunAt,
  });

  final TileRunPhase phase;
  final pb.ChartData? data;
  final DashboardFailure? error;
  final double? previousValue;
  final List<double?> accumulatedPoints;
  final int lateCount;
  final int consecutiveFailures;
  final int effectiveIntervalSeconds;
  final bool isProduction;
  final DateTime? lastRunAt;
  final DateTime? nextRunAt;

  bool get isRunning => phase == TileRunPhase.running;
  bool get hasData => data != null;
  bool get hasError => error != null;
  bool get isStale => hasData && hasError;

  TileRefreshState copyWith({
    TileRunPhase? phase,
    pb.ChartData? data,
    bool clearData = false,
    DashboardFailure? error,
    bool clearError = false,
    double? previousValue,
    bool clearPreviousValue = false,
    List<double?>? accumulatedPoints,
    int? lateCount,
    int? consecutiveFailures,
    int? effectiveIntervalSeconds,
    bool? isProduction,
    DateTime? lastRunAt,
    DateTime? nextRunAt,
    bool clearNextRunAt = false,
  }) => TileRefreshState(
    phase: phase ?? this.phase,
    data: clearData ? null : (data ?? this.data),
    error: clearError ? null : (error ?? this.error),
    previousValue: clearPreviousValue
        ? null
        : (previousValue ?? this.previousValue),
    accumulatedPoints: accumulatedPoints ?? this.accumulatedPoints,
    lateCount: lateCount ?? this.lateCount,
    consecutiveFailures: consecutiveFailures ?? this.consecutiveFailures,
    effectiveIntervalSeconds:
        effectiveIntervalSeconds ?? this.effectiveIntervalSeconds,
    isProduction: isProduction ?? this.isProduction,
    lastRunAt: lastRunAt ?? this.lastRunAt,
    nextRunAt: clearNextRunAt ? null : (nextRunAt ?? this.nextRunAt),
  );
}

@immutable
class RefreshSchedulerState {
  RefreshSchedulerState({
    Map<String, TileRefreshState> tiles = const {},
    this.tabVisible = true,
    this.windowFocused = true,
    this.dashboardOpen = true,
    this.hasProductionTiles = false,
    this.minRefreshSeconds = RefreshScheduler.minIntervalSeconds,
    this.activeSessionCount = 0,
  }) : tiles = Map<String, TileRefreshState>.unmodifiable(tiles);

  const RefreshSchedulerState.initial()
    : tiles = const {},
      tabVisible = true,
      windowFocused = true,
      dashboardOpen = true,
      hasProductionTiles = false,
      minRefreshSeconds = RefreshScheduler.minIntervalSeconds,
      activeSessionCount = 0;

  final Map<String, TileRefreshState> tiles;
  final bool tabVisible;
  final bool windowFocused;
  final bool dashboardOpen;
  final bool hasProductionTiles;
  final int minRefreshSeconds;
  final int activeSessionCount;

  bool get isActive => dashboardOpen && tabVisible && windowFocused;

  TileRefreshState stateFor(String tileId) =>
      tiles[tileId] ?? const TileRefreshState();

  RefreshSchedulerState copyWith({
    Map<String, TileRefreshState>? tiles,
    bool? tabVisible,
    bool? windowFocused,
    bool? dashboardOpen,
    bool? hasProductionTiles,
    int? minRefreshSeconds,
    int? activeSessionCount,
  }) => RefreshSchedulerState(
    tiles: tiles ?? this.tiles,
    tabVisible: tabVisible ?? this.tabVisible,
    windowFocused: windowFocused ?? this.windowFocused,
    dashboardOpen: dashboardOpen ?? this.dashboardOpen,
    hasProductionTiles: hasProductionTiles ?? this.hasProductionTiles,
    minRefreshSeconds: minRefreshSeconds ?? this.minRefreshSeconds,
    activeSessionCount: activeSessionCount ?? this.activeSessionCount,
  );
}

class _QueueSlot {
  _QueueSlot(this.done);
  final Future<void> done;
}

class RefreshScheduler extends ChangeNotifier {
  RefreshScheduler({
    required this._executeTile,
    required this._sessionPool,
    required this._resolveConnection,
    EngineSupportCheck? supportsTiles,
    Clock? clock,
    TimerFactory? timerFactory,
  }) : _supportsTiles = supportsTiles ?? _alwaysSupported,
       _clock = clock ?? _defaultClock,
       _timerFactory = timerFactory ?? Timer.new;

  static const int minIntervalSeconds = 5;
  static const int minProductionIntervalSeconds =
      DashboardLimits.minProductionRefreshSeconds;
  static const int productionTimeoutMs = 10000;
  static const Duration maxBackoff = Duration(minutes: 5);
  static const Duration sessionCloseGrace = Duration(seconds: 30);
  static const int maxConcurrentSessions = 4;

  static bool _alwaysSupported(ConnectionProfile _) => true;

  final TileQueryExecutor _executeTile;
  final DashboardSessionPool _sessionPool;
  final ConnectionResolver _resolveConnection;
  final EngineSupportCheck _supportsTiles;
  final Clock _clock;
  final TimerFactory _timerFactory;

  RefreshSchedulerState _state = const RefreshSchedulerState.initial();
  RefreshSchedulerState get state => _state;

  Dashboard _dashboard = const Dashboard.empty();
  String _rootId = '';
  bool _disposed = false;

  final Map<String, Timer> _timers = {};
  final Map<String, CancellationToken> _inFlight = {};
  final Map<String, int> _generations = {};
  final Map<String, _QueueSlot> _connectionQueues = {};
  final Map<String, AccumulateBuffer> _buffers = {};
  final Map<String, double?> _lastKpiValues = {};

  final ListQueue<Completer<void>> _sessionWaiters =
      ListQueue<Completer<void>>();
  int _activeSessionSlots = 0;
  Timer? _closeGraceTimer;

  static int computeEffectiveInterval({
    required int? tileOverrideSeconds,
    required int dashboardIntervalSeconds,
    required bool hasProductionTiles,
  }) {
    final raw = tileOverrideSeconds ?? dashboardIntervalSeconds;
    if (raw <= 0) return 0;
    final floor = hasProductionTiles
        ? minProductionIntervalSeconds
        : minIntervalSeconds;
    return raw < floor ? floor : raw;
  }

  static Duration computeBackoffDelay({
    required int baseIntervalSeconds,
    required int consecutiveFailures,
  }) {
    if (baseIntervalSeconds <= 0) return Duration.zero;
    if (consecutiveFailures <= 0) return Duration(seconds: baseIntervalSeconds);
    final shift = math.min(consecutiveFailures, 10);
    final seconds = baseIntervalSeconds * (1 << shift);
    final capped = math.min(seconds, maxBackoff.inSeconds);
    return Duration(seconds: capped);
  }

  void configure(
    Dashboard dashboard, {
    required String rootId,
    bool runInitial = true,
  }) {
    if (_disposed) return;
    _dashboard = dashboard;
    _rootId = rootId;

    final tileIds = {for (final t in dashboard.tiles) t.id};
    final removedIds = _state.tiles.keys
        .where((id) => !tileIds.contains(id))
        .toList();
    for (final id in removedIds) {
      _cancelTile(id);
      _timers.remove(id)?.cancel();
      _buffers.remove(id);
      _lastKpiValues.remove(id);
    }

    final prodMap = <String, bool>{};
    var anyProduction = false;
    for (final tile in dashboard.tiles) {
      final profile = _resolveConnection(tile.source.connection);
      final isProd = profile?.production ?? false;
      prodMap[tile.id] = isProd;
      if (isProd) anyProduction = true;
    }

    final nextTiles = <String, TileRefreshState>{};
    final newTileIds = <String>[];
    final intervalChangedIds = <String>[];

    for (final tile in dashboard.tiles) {
      final prev = _state.tiles[tile.id];
      final effective = computeEffectiveInterval(
        tileOverrideSeconds: tile.refreshOverrideSeconds,
        dashboardIntervalSeconds: dashboard.refreshIntervalSeconds,
        hasProductionTiles: anyProduction,
      );
      final isProd = prodMap[tile.id] ?? false;

      if (tile.accumulate.enabled) {
        final buf = _buffers[tile.id];
        if (buf == null) {
          _buffers[tile.id] = AccumulateBuffer(
            maxPoints: tile.accumulate.effectiveMaxPoints,
          );
        } else {
          buf.resize(tile.accumulate.effectiveMaxPoints);
        }
      } else {
        _buffers.remove(tile.id);
      }

      if (prev == null) {
        newTileIds.add(tile.id);
      } else if (prev.effectiveIntervalSeconds != effective) {
        intervalChangedIds.add(tile.id);
      }

      nextTiles[tile.id] = (prev ?? const TileRefreshState()).copyWith(
        effectiveIntervalSeconds: effective,
        isProduction: isProd,
      );
    }

    _emit(
      _state.copyWith(
        tiles: nextTiles,
        hasProductionTiles: anyProduction,
        minRefreshSeconds: anyProduction
            ? minProductionIntervalSeconds
            : minIntervalSeconds,
      ),
    );

    if (!_state.isActive) {
      _pauseAll();
      return;
    }

    for (final tile in dashboard.tiles) {
      final effective = nextTiles[tile.id]!.effectiveIntervalSeconds;
      if (effective <= 0) {
        _timers.remove(tile.id)?.cancel();
        _clearNextRunAt(tile.id);
        continue;
      }
      if (newTileIds.contains(tile.id)) {
        if (runInitial) {
          unawaited(_triggerTile(tile, isManual: false));
        } else {
          _scheduleTile(tile.id, Duration(seconds: effective));
        }
      } else if (intervalChangedIds.contains(tile.id) ||
          !_timers.containsKey(tile.id)) {
        _scheduleTile(tile.id, _nextDelayFor(tile.id, effective));
      }
    }

    if (runInitial) {
      for (final id in newTileIds) {
        final tile = _tileById(id);
        if (tile != null && nextTiles[id]!.effectiveIntervalSeconds == 0) {
          unawaited(_triggerTile(tile, isManual: false));
        }
      }
    }
  }

  void reapplyConnections() {
    if (_disposed || _dashboard.tiles.isEmpty) return;
    configure(_dashboard, rootId: _rootId, runInitial: false);
  }

  void setTabVisible(bool visible) {
    if (_disposed || _state.tabVisible == visible) return;
    final wasActive = _state.isActive;
    _emit(_state.copyWith(tabVisible: visible));
    _handleActiveTransition(wasActive);
  }

  void setWindowFocused(bool focused) {
    if (_disposed || _state.windowFocused == focused) return;
    final wasActive = _state.isActive;
    _emit(_state.copyWith(windowFocused: focused));
    _handleActiveTransition(wasActive);
  }

  void close() {
    if (_disposed || !_state.dashboardOpen) return;
    final wasActive = _state.isActive;
    _emit(_state.copyWith(dashboardOpen: false));
    if (wasActive) {
      _pauseAll();
    }
    _startCloseGraceTimer();
  }

  void reopen({bool runDue = true}) {
    if (_disposed) return;
    _cancelCloseGraceTimer();
    if (_state.dashboardOpen) return;
    final wasActive = _state.isActive;
    _emit(_state.copyWith(dashboardOpen: true));
    if (!wasActive && _state.isActive) {
      _resumeAll(runDue: runDue);
    }
  }

  Future<pb.ChartData?> refreshTile(String tileId) {
    if (_disposed || !_state.dashboardOpen) return Future.value(null);
    final tile = _tileById(tileId);
    if (tile == null) return Future.value(null);
    return _triggerTile(tile, isManual: true);
  }

  Future<void> refreshAll() async {
    if (_disposed || !_state.dashboardOpen) return;
    await Future.wait([
      for (final tile in _dashboard.tiles) _triggerTile(tile, isManual: true),
    ]);
  }

  void clearAccumulateBuffer(String tileId) {
    _buffers[tileId]?.clear();
    _lastKpiValues.remove(tileId);
  }

  AccumulateBuffer? bufferFor(String tileId) => _buffers[tileId];

  void _handleActiveTransition(bool wasActive) {
    final nowActive = _state.isActive;
    if (wasActive && !nowActive) {
      _pauseAll();
    } else if (!wasActive && nowActive) {
      _resumeAll(runDue: true);
    }
  }

  void _pauseAll() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();

    for (final tileId in _inFlight.keys.toList()) {
      _cancelTile(tileId);
    }

    for (final id in _state.tiles.keys.toList()) {
      _clearNextRunAt(id);
    }
  }

  void _resumeAll({required bool runDue}) {
    if (!_state.isActive) return;
    final now = _clock();
    for (final tile in _dashboard.tiles) {
      final tileState = _state.stateFor(tile.id);
      final interval = tileState.effectiveIntervalSeconds;
      if (interval <= 0) continue;

      final delay = _nextDelayFor(tile.id, interval);
      final lastRun = tileState.lastRunAt;
      final isDue =
          runDue && (lastRun == null || now.difference(lastRun) >= delay);
      if (isDue) {
        unawaited(_triggerTile(tile, isManual: false));
      } else {
        final remaining = lastRun == null
            ? delay
            : delay - now.difference(lastRun);
        _scheduleTile(
          tile.id,
          remaining.isNegative ? Duration.zero : remaining,
        );
      }
    }
  }

  Duration _nextDelayFor(String tileId, int baseIntervalSeconds) {
    final tileState = _state.stateFor(tileId);
    return computeBackoffDelay(
      baseIntervalSeconds: baseIntervalSeconds,
      consecutiveFailures: tileState.consecutiveFailures,
    );
  }

  void _scheduleTile(String tileId, Duration delay) {
    if (_disposed || !_state.isActive) return;
    _timers.remove(tileId)?.cancel();
    final nextAt = _clock().add(delay);
    _updateTileState(tileId, (s) => s.copyWith(nextRunAt: nextAt));
    _timers[tileId] = _timerFactory(delay, () {
      _timers.remove(tileId);
      if (_disposed || !_state.isActive) return;
      final tile = _tileById(tileId);
      if (tile == null) return;
      unawaited(_triggerTile(tile, isManual: false));
    });
  }

  void _clearNextRunAt(String tileId) {
    final current = _state.tiles[tileId];
    if (current == null || current.nextRunAt == null) return;
    _updateTileState(tileId, (s) => s.copyWith(clearNextRunAt: true));
  }

  Future<pb.ChartData?> _triggerTile(
    DashboardTile tile, {
    required bool isManual,
  }) async {
    if (_disposed) return null;
    if (!isManual && !_state.isActive) return null;

    final tileId = tile.id;
    final current = _state.stateFor(tileId);
    final existing = _inFlight[tileId];
    if (existing != null && !existing.isCancelled) {
      if (!isManual) {
        _updateTileState(tileId, (s) => s.copyWith(lateCount: s.lateCount + 1));
        if (current.effectiveIntervalSeconds > 0) {
          _scheduleTile(
            tileId,
            Duration(seconds: current.effectiveIntervalSeconds),
          );
        }
      }
      return null;
    }

    if (!isManual && current.effectiveIntervalSeconds > 0) {
      _scheduleTile(
        tileId,
        Duration(seconds: current.effectiveIntervalSeconds),
      );
    }

    final gen = (_generations[tileId] ?? 0) + 1;
    _generations[tileId] = gen;
    final token = CancellationToken();
    _inFlight[tileId] = token;

    _updateTileState(tileId, (s) => s.copyWith(phase: TileRunPhase.running));

    try {
      final raw = await _runWithGuards(tile, token);
      if (!_isCurrent(tileId, gen)) return null;
      _inFlight.remove(tileId);

      final now = _clock();
      final result = _applyAccumulateAndKpi(tile, raw, now);

      _updateTileState(
        tileId,
        (s) => s.copyWith(
          phase: TileRunPhase.ready,
          data: result.chartData,
          clearError: true,
          previousValue: result.previousValue,
          clearPreviousValue: result.previousValue == null,
          accumulatedPoints: result.accumulatedPoints,
          consecutiveFailures: 0,
          lastRunAt: now,
        ),
      );

      if (!isManual &&
          _state.isActive &&
          current.effectiveIntervalSeconds > 0 &&
          !_timers.containsKey(tileId)) {
        _scheduleTile(
          tileId,
          Duration(seconds: current.effectiveIntervalSeconds),
        );
      }

      return result.chartData;
    } on OperationCancelled {
      if (!_isCurrent(tileId, gen)) return null;
      _inFlight.remove(tileId);
      _updateTileState(
        tileId,
        (s) => s.copyWith(
          phase: s.hasData ? TileRunPhase.ready : TileRunPhase.idle,
        ),
      );
      return null;
    } catch (e) {
      if (!_isCurrent(tileId, gen)) return null;
      _inFlight.remove(tileId);
      final failure = e is DashboardFailure
          ? e
          : DashboardFailure(DashboardErrorKind.unspecified, '$e');
      final now = _clock();
      final nextFailures = _state.stateFor(tileId).consecutiveFailures + 1;

      _updateTileState(
        tileId,
        (s) => s.copyWith(
          phase: TileRunPhase.failed,
          error: failure,
          consecutiveFailures: nextFailures,
          lastRunAt: now,
        ),
      );

      final interval = _state.stateFor(tileId).effectiveIntervalSeconds;
      if (_state.isActive && interval > 0) {
        final backoff = computeBackoffDelay(
          baseIntervalSeconds: interval,
          consecutiveFailures: nextFailures,
        );
        _scheduleTile(tileId, backoff);
      }
      return null;
    }
  }

  ({
    pb.ChartData chartData,
    double? previousValue,
    List<double?> accumulatedPoints,
  })
  _applyAccumulateAndKpi(DashboardTile tile, pb.ChartData raw, DateTime now) {
    final kpiSpec = tile.chart is KpiChartSpec
        ? tile.chart as KpiChartSpec
        : null;

    if (tile.accumulate.enabled) {
      final buffer = _buffers.putIfAbsent(
        tile.id,
        () => AccumulateBuffer(maxPoints: tile.accumulate.effectiveMaxPoints),
      );
      buffer.append(raw, fallbackTime: now);
      if (kpiSpec != null) {
        return (
          chartData: raw,
          previousValue: buffer.previousValueFor(kpiSpec.valueColumn),
          accumulatedPoints: buffer.sparklineFor(kpiSpec.valueColumn),
        );
      }
      return (
        chartData: buffer.toChartData(),
        previousValue: null,
        accumulatedPoints: const [],
      );
    }

    if (kpiSpec != null && kpiSpec.valueColumn.isNotEmpty) {
      final prev = _lastKpiValues[tile.id];
      final currentVal = _extractSingleValue(raw, kpiSpec.valueColumn);
      if (currentVal != null) {
        _lastKpiValues[tile.id] = currentVal;
      }
      return (chartData: raw, previousValue: prev, accumulatedPoints: const []);
    }

    return (chartData: raw, previousValue: null, accumulatedPoints: const []);
  }

  Future<pb.ChartData> _runWithGuards(
    DashboardTile tile,
    CancellationToken cancel,
  ) async {
    if (cancel.isCancelled) throw const OperationCancelled();
    final profile = _resolveConnection(tile.source.connection);
    if (profile == null) {
      throw DashboardFailure(
        DashboardErrorKind.connectionNotFound,
        'Connection "${tile.source.connection}" was not found.',
        hint: 'Pick an existing connection on this machine.',
      );
    }
    if (!_supportsTiles(profile)) {
      throw const DashboardFailure(
        DashboardErrorKind.unsupportedEngine,
        'Dashboard tiles are not supported on this engine.',
        hint: 'Tiles run SQL queries, or SQL Mode on MongoDB.',
      );
    }

    final timeoutMs = profile.production ? productionTimeoutMs : 0;

    return _enqueueOnConnection(profile.id, cancel, () async {
      await _acquireSessionSlot(cancel);
      try {
        var sessionId = await _acquireSession(profile.id, cancel);
        try {
          return await _executeTile(
            sessionId: sessionId,
            rootId: _rootId,
            tile: tile,
            limitRows: DashboardLimits.maxRows,
            timeoutMs: timeoutMs,
            cancel: cancel,
          );
        } on DashboardFailure catch (e) {
          if (!e.sessionLost || cancel.isCancelled) rethrow;
          await _sessionPool.invalidate(profile.id);
          sessionId = await _acquireSession(profile.id, cancel);
          return await _executeTile(
            sessionId: sessionId,
            rootId: _rootId,
            tile: tile,
            limitRows: DashboardLimits.maxRows,
            timeoutMs: timeoutMs,
            cancel: cancel,
          );
        }
      } finally {
        _releaseSessionSlot();
      }
    });
  }

  Future<String> _acquireSession(
    String connectionId,
    CancellationToken cancel,
  ) async {
    if (cancel.isCancelled) throw const OperationCancelled();
    final sessionId = await Future.any<String>([
      _sessionPool.acquire(connectionId),
      cancel.whenCancelled.then((_) => throw const OperationCancelled()),
    ]);
    if (cancel.isCancelled) throw const OperationCancelled();
    return sessionId;
  }

  Future<T> _enqueueOnConnection<T>(
    String connectionId,
    CancellationToken cancel,
    Future<T> Function() task,
  ) {
    final previous =
        _connectionQueues[connectionId]?.done ?? Future<void>.value();
    final slotDone = Completer<void>();
    final slot = _QueueSlot(slotDone.future);
    _connectionQueues[connectionId] = slot;
    final result = Completer<T>();

    unawaited(
      cancel.whenCancelled.then((_) {
        if (!result.isCompleted) {
          result.completeError(const OperationCancelled());
        }
      }),
    );

    unawaited(
      previous.catchError((_) {}).whenComplete(() async {
        try {
          if (cancel.isCancelled) return;
          final value = await task();
          if (!result.isCompleted) result.complete(value);
        } catch (e, st) {
          if (!result.isCompleted) result.completeError(e, st);
        } finally {
          if (!slotDone.isCompleted) slotDone.complete();
          if (identical(_connectionQueues[connectionId], slot)) {
            _connectionQueues.remove(connectionId);
          }
        }
      }),
    );

    return result.future;
  }

  Future<void> _acquireSessionSlot(CancellationToken cancel) async {
    if (cancel.isCancelled) throw const OperationCancelled();
    if (_activeSessionSlots < maxConcurrentSessions) {
      _activeSessionSlots++;
      _emit(_state.copyWith(activeSessionCount: _activeSessionSlots));
      return;
    }

    final waiter = Completer<void>();
    _sessionWaiters.addLast(waiter);
    unawaited(
      cancel.whenCancelled.then((_) {
        _sessionWaiters.remove(waiter);
        if (!waiter.isCompleted) {
          waiter.completeError(const OperationCancelled());
        }
      }),
    );

    await waiter.future;
    if (cancel.isCancelled) {
      _releaseSessionSlot();
      throw const OperationCancelled();
    }
  }

  void _releaseSessionSlot() {
    while (_sessionWaiters.isNotEmpty) {
      final next = _sessionWaiters.removeFirst();
      if (!next.isCompleted) {
        next.complete();
        return;
      }
    }
    if (_activeSessionSlots > 0) {
      _activeSessionSlots--;
      if (!_disposed) {
        _emit(_state.copyWith(activeSessionCount: _activeSessionSlots));
      }
    }
  }

  void _cancelTile(String tileId) {
    final token = _inFlight.remove(tileId);
    if (token == null) return;
    _generations[tileId] = (_generations[tileId] ?? 0) + 1;
    token.cancel();
    final current = _state.tiles[tileId];
    if (current != null && current.isRunning) {
      _updateTileState(
        tileId,
        (s) => s.copyWith(
          phase: s.hasData ? TileRunPhase.ready : TileRunPhase.idle,
        ),
      );
    }
  }

  void _startCloseGraceTimer() {
    _cancelCloseGraceTimer();
    _closeGraceTimer = _timerFactory(sessionCloseGrace, () {
      _closeGraceTimer = null;
      if (_disposed || _state.dashboardOpen) return;
      _buffers.clear();
      _lastKpiValues.clear();
      unawaited(_sessionPool.dispose());
    });
  }

  void _cancelCloseGraceTimer() {
    _closeGraceTimer?.cancel();
    _closeGraceTimer = null;
  }

  bool _isCurrent(String tileId, int generation) =>
      !_disposed && _generations[tileId] == generation;

  DashboardTile? _tileById(String tileId) {
    for (final t in _dashboard.tiles) {
      if (t.id == tileId) return t;
    }
    return null;
  }

  void _updateTileState(
    String tileId,
    TileRefreshState Function(TileRefreshState current) update,
  ) {
    if (_disposed) return;
    final current = _state.stateFor(tileId);
    final next = update(current);
    _emit(_state.copyWith(tiles: {..._state.tiles, tileId: next}));
  }

  void _emit(RefreshSchedulerState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancelCloseGraceTimer();
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    for (final token in _inFlight.values) {
      token.cancel();
    }
    _inFlight.clear();
    while (_sessionWaiters.isNotEmpty) {
      final w = _sessionWaiters.removeFirst();
      if (!w.isCompleted) w.completeError(const OperationCancelled());
    }
    _buffers.clear();
    _lastKpiValues.clear();
    unawaited(_sessionPool.dispose());
    super.dispose();
  }
}

double? _extractSingleValue(pb.ChartData data, String columnName) {
  if (data.rows.isEmpty) return null;
  int? colIndex;
  for (var i = 0; i < data.columns.length; i++) {
    if (data.columns[i].name == columnName) {
      if (colIndex != null) return null;
      colIndex = i;
    }
  }
  if (colIndex == null || colIndex >= data.rows.first.values.length) {
    return null;
  }
  final v = data.rows.first.values[colIndex];
  if (v.hasNullValue() ||
      !v.hasIntValue() &&
          !v.hasDoubleValue() &&
          !v.hasDecimalValue() &&
          !v.hasTextValue()) {
    return null;
  }
  final val = v.hasIntValue()
      ? v.intValue.toDouble()
      : v.hasDoubleValue()
      ? v.doubleValue
      : v.hasDecimalValue()
      ? double.tryParse(v.decimalValue)
      : double.tryParse(v.textValue);
  return val != null && val.isFinite ? val : null;
}

final refreshSchedulerProvider =
    NotifierProvider.family<
      RefreshSchedulerNotifier,
      RefreshSchedulerState,
      String
    >(RefreshSchedulerNotifier.new);

class RefreshSchedulerNotifier extends Notifier<RefreshSchedulerState> {
  RefreshSchedulerNotifier(this.dashboardId);

  final String dashboardId;
  late RefreshScheduler _scheduler;

  RefreshScheduler get scheduler => _scheduler;

  @override
  RefreshSchedulerState build() {
    final dashRepo = ref.read(dashboardRepositoryProvider);
    final pool = ref.read(dashboardSessionPoolFactoryProvider)();

    _scheduler = RefreshScheduler(
      executeTile:
          ({
            required String sessionId,
            required String rootId,
            required DashboardTile tile,
            int limitRows = 0,
            int timeoutMs = 0,
            required CancellationToken cancel,
          }) => dashRepo.runTile(
            sessionId: sessionId,
            rootId: rootId,
            source: tile.source,
            limitRows: limitRows,
            timeoutMs: timeoutMs,
            tileId: tile.id,
            cancel: cancel,
          ),
      sessionPool: pool,
      resolveConnection: (refStr) {
        final profiles =
            ref.read(connectionsControllerProvider).value ?? const [];
        return resolveConnectionProfile(profiles, refStr);
      },
      supportsTiles: (profile) {
        final engines = ref.read(enginesProvider).value ?? const [];
        return connectionSupportsTiles(profile, engines);
      },
    );

    void onChanged() {
      if (ref.mounted) {
        state = _scheduler.state;
      }
    }

    _scheduler.addListener(onChanged);
    ref.listen(
      connectionsControllerProvider,
      (_, _) => _scheduler.reapplyConnections(),
    );
    ref.onDispose(() {
      _scheduler.removeListener(onChanged);
      _scheduler.dispose();
    });

    return _scheduler.state;
  }
}
