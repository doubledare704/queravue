import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../connections/application/connections_controller.dart';
import '../../connections/domain/cancellation.dart';
import '../../connections/domain/models.dart';
import '../../editor/data/query_repository.dart';
import '../data/dashboard_repository.dart';
import '../domain/dashboard_models.dart';

abstract interface class DashboardSessionPool {
  Future<String> acquire(String connectionId);
  Future<void> invalidate(String connectionId);
  Future<void> dispose();
}

typedef DashboardSessionPoolFactory = DashboardSessionPool Function();

final dashboardSessionPoolFactoryProvider =
    Provider<DashboardSessionPoolFactory>((ref) {
      final repo = ref.read(queryRepositoryProvider);
      return () => QueryDashboardSessionPool(repo);
    });

class _SessionEntry {
  _SessionEntry(this.future);
  final Future<String> future;
}

class _QueueSlot {
  _QueueSlot(this.done);
  final Future<void> done;
}

class QueryDashboardSessionPool implements DashboardSessionPool {
  QueryDashboardSessionPool(this._queryRepo);

  final QueryRepository _queryRepo;
  final Map<String, _SessionEntry> _sessions = {};
  bool _disposed = false;

  @override
  Future<String> acquire(String connectionId) {
    if (_disposed) return Future.error(const OperationCancelled());
    final existing = _sessions[connectionId];
    if (existing != null) return existing.future;

    final entry = _SessionEntry(_open(connectionId));
    _sessions[connectionId] = entry;
    return entry.future;
  }

  Future<String> _open(String connectionId) async {
    try {
      final session = await _queryRepo.openSession(connectionId);
      if (_disposed) {
        unawaited(_closeQuietly(session.id));
        throw const OperationCancelled();
      }
      return session.id;
    } catch (_) {
      _sessions.remove(connectionId);
      rethrow;
    }
  }

  @override
  Future<void> invalidate(String connectionId) async {
    final pending = _sessions.remove(connectionId);
    if (pending == null) return;
    try {
      final sessionId = await pending.future;
      await _closeQuietly(sessionId);
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    final entries = _sessions.values.toList();
    _sessions.clear();
    for (final pending in entries) {
      try {
        final sessionId = await pending.future;
        await _closeQuietly(sessionId);
      } catch (_) {}
    }
  }

  Future<void> _closeQuietly(String sessionId) async {
    try {
      await _queryRepo.closeSession(sessionId);
    } catch (_) {}
  }
}

@immutable
class TileRunnerState {
  TileRunnerState({
    Map<String, TileRunState> tiles = const {},
    this.preview = const TileRunState(),
  }) : tiles = Map<String, TileRunState>.unmodifiable(tiles);

  const TileRunnerState.initial()
    : tiles = const {},
      preview = const TileRunState();

  final Map<String, TileRunState> tiles;
  final TileRunState preview;

  TileRunState stateFor(String tileId) => tiles[tileId] ?? const TileRunState();

  TileRunnerState copyWith({
    Map<String, TileRunState>? tiles,
    TileRunState? preview,
  }) => TileRunnerState(
    tiles: tiles ?? this.tiles,
    preview: preview ?? this.preview,
  );
}

final tileRunnerProvider =
    NotifierProvider.family<TileRunner, TileRunnerState, String>(
      TileRunner.new,
    );

class TileRunner extends Notifier<TileRunnerState> {
  TileRunner(this.dashboardId);

  final String dashboardId;
  late DashboardSessionPool _pool;
  final Map<String, CancellationToken> _inFlight = {};
  final Map<String, int> _generations = {};
  final Map<String, _QueueSlot> _connectionQueues = {};
  CancellationToken? _previewToken;
  int _previewGeneration = 0;

  DashboardRepository get _repo => ref.read(dashboardRepositoryProvider);

  @override
  TileRunnerState build() {
    _pool = ref.read(dashboardSessionPoolFactoryProvider)();
    ref.onDispose(() {
      cancelAll();
      unawaited(_pool.dispose());
    });
    return const TileRunnerState.initial();
  }

  Future<pb.ChartData?> runTile({
    required DashboardTile tile,
    required String rootId,
    int limitRows = 0,
    int timeoutMs = 0,
    bool skipIfRunning = true,
  }) async {
    final tileId = tile.id;
    if (tileId.isEmpty) return null;

    final existingToken = _inFlight[tileId];
    if (existingToken != null && !existingToken.isCancelled) {
      if (skipIfRunning) {
        final prev = state.stateFor(tileId);
        _setTileState(tileId, prev.copyWith(lateCount: prev.lateCount + 1));
        return null;
      }
      existingToken.cancel();
    }

    final gen = (_generations[tileId] ?? 0) + 1;
    _generations[tileId] = gen;
    final token = CancellationToken();
    _inFlight[tileId] = token;

    final initial = state.stateFor(tileId);
    _setTileState(
      tileId,
      initial.copyWith(phase: TileRunPhase.running, clearError: true),
    );

    try {
      final data = await _executeSource(
        source: tile.source,
        rootId: rootId,
        tileId: tileId,
        limitRows: limitRows,
        timeoutMs: timeoutMs,
        cancel: token,
      );
      if (!_isCurrentTile(tileId, gen)) return null;
      _inFlight.remove(tileId);
      final current = state.stateFor(tileId);
      _setTileState(
        tileId,
        current.copyWith(
          phase: TileRunPhase.ready,
          data: data,
          clearError: true,
          consecutiveFailures: 0,
          lastRunAt: DateTime.now().toUtc(),
        ),
      );
      return data;
    } on OperationCancelled {
      if (!_isCurrentTile(tileId, gen)) return null;
      _inFlight.remove(tileId);
      final current = state.stateFor(tileId);
      _setTileState(
        tileId,
        current.copyWith(
          phase: current.hasData ? TileRunPhase.ready : TileRunPhase.idle,
        ),
      );
      return null;
    } catch (e) {
      if (!_isCurrentTile(tileId, gen)) return null;
      _inFlight.remove(tileId);
      final failure = _asFailure(e);
      final current = state.stateFor(tileId);
      _setTileState(
        tileId,
        current.copyWith(
          phase: TileRunPhase.failed,
          error: failure,
          consecutiveFailures: current.consecutiveFailures + 1,
          lastRunAt: DateTime.now().toUtc(),
        ),
      );
      return null;
    }
  }

  Future<pb.ChartData?> runPreview({
    required TileSource source,
    required String rootId,
    String tileId = 'preview',
    int limitRows = 0,
    int timeoutMs = 0,
  }) async {
    _previewToken?.cancel();
    final gen = ++_previewGeneration;
    final token = CancellationToken();
    _previewToken = token;

    state = state.copyWith(
      preview: state.preview.copyWith(
        phase: TileRunPhase.running,
        clearError: true,
      ),
    );

    try {
      final data = await _executeSource(
        source: source,
        rootId: rootId,
        tileId: tileId,
        limitRows: limitRows,
        timeoutMs: timeoutMs,
        cancel: token,
      );
      if (!_isCurrentPreview(gen)) return null;
      _previewToken = null;
      state = state.copyWith(
        preview: TileRunState(
          phase: TileRunPhase.ready,
          data: data,
          lastRunAt: DateTime.now().toUtc(),
        ),
      );
      return data;
    } on OperationCancelled {
      if (!_isCurrentPreview(gen)) return null;
      _previewToken = null;
      final prev = state.preview;
      state = state.copyWith(
        preview: prev.copyWith(
          phase: prev.hasData ? TileRunPhase.ready : TileRunPhase.idle,
        ),
      );
      return null;
    } catch (e) {
      if (!_isCurrentPreview(gen)) return null;
      _previewToken = null;
      final failure = _asFailure(e);
      state = state.copyWith(
        preview: state.preview.copyWith(
          phase: TileRunPhase.failed,
          error: failure,
          consecutiveFailures: state.preview.consecutiveFailures + 1,
          lastRunAt: DateTime.now().toUtc(),
        ),
      );
      return null;
    }
  }

  void cancelTile(String tileId) {
    final token = _inFlight.remove(tileId);
    if (token == null) return;
    _generations[tileId] = (_generations[tileId] ?? 0) + 1;
    token.cancel();
    if (!ref.mounted) return;
    final current = state.tiles[tileId];
    if (current != null && current.isRunning) {
      _setTileState(
        tileId,
        current.copyWith(
          phase: current.hasData ? TileRunPhase.ready : TileRunPhase.idle,
        ),
      );
    }
  }

  void clearTile(String tileId) {
    cancelTile(tileId);
    if (!ref.mounted || !state.tiles.containsKey(tileId)) return;
    state = state.copyWith(tiles: {...state.tiles}..remove(tileId));
  }

  void cancelPreview() {
    final token = _previewToken;
    if (token == null) return;
    _previewToken = null;
    _previewGeneration++;
    token.cancel();
    if (!ref.mounted) return;
    final prev = state.preview;
    if (prev.isRunning) {
      state = state.copyWith(
        preview: prev.copyWith(
          phase: prev.hasData ? TileRunPhase.ready : TileRunPhase.idle,
        ),
      );
    }
  }

  void clearPreview() {
    cancelPreview();
    if (!ref.mounted) return;
    state = state.copyWith(preview: const TileRunState());
  }

  void cancelAll() {
    for (final tileId in _inFlight.keys.toList()) {
      cancelTile(tileId);
    }
    cancelPreview();
  }

  bool _isCurrentTile(String tileId, int generation) =>
      ref.mounted && _generations[tileId] == generation;

  bool _isCurrentPreview(int generation) =>
      ref.mounted && _previewGeneration == generation;

  void _setTileState(String tileId, TileRunState next) {
    if (!ref.mounted) return;
    state = state.copyWith(tiles: {...state.tiles, tileId: next});
  }

  Future<pb.ChartData> _executeSource({
    required TileSource source,
    required String rootId,
    required String tileId,
    required int limitRows,
    required int timeoutMs,
    required CancellationToken cancel,
  }) async {
    _validateSource(source);
    final profiles = await _loadConnections();
    if (cancel.isCancelled) throw const OperationCancelled();
    final profile = resolveConnectionProfile(profiles, source.connection);
    if (profile == null) {
      throw DashboardFailure(
        DashboardErrorKind.connectionNotFound,
        'Connection "${source.connection}" was not found.',
        hint: 'Pick an existing connection on this machine.',
      );
    }
    final engines = await _loadEngines();
    if (cancel.isCancelled) throw const OperationCancelled();
    if (!connectionSupportsTiles(profile, engines)) {
      throw const DashboardFailure(
        DashboardErrorKind.unsupportedEngine,
        'Dashboard tiles are not supported on this engine.',
        hint: 'Tiles run SQL queries, or SQL Mode on MongoDB.',
      );
    }

    return _enqueueOnConnection(profile.id, cancel, () async {
      var sessionId = await _acquireSession(profile.id, cancel);
      try {
        return await _repo.runTile(
          sessionId: sessionId,
          rootId: rootId,
          source: source,
          limitRows: limitRows,
          timeoutMs: timeoutMs,
          tileId: tileId,
          cancel: cancel,
        );
      } on DashboardFailure catch (e) {
        if (!e.sessionLost || cancel.isCancelled) rethrow;
        await _pool.invalidate(profile.id);
        sessionId = await _acquireSession(profile.id, cancel);
        return _repo.runTile(
          sessionId: sessionId,
          rootId: rootId,
          source: source,
          limitRows: limitRows,
          timeoutMs: timeoutMs,
          tileId: tileId,
          cancel: cancel,
        );
      }
    });
  }

  Future<String> _acquireSession(
    String connectionId,
    CancellationToken cancel,
  ) async {
    if (cancel.isCancelled) throw const OperationCancelled();
    final sessionId = await Future.any<String>([
      _pool.acquire(connectionId),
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

  Future<List<ConnectionProfile>> _loadConnections() async {
    final current = ref.read(connectionsControllerProvider);
    if (current.hasValue) return current.value!;
    try {
      return await ref.read(connectionsControllerProvider.future);
    } catch (_) {
      return const [];
    }
  }

  Future<List<EngineSpec>> _loadEngines() async {
    final current = ref.read(enginesProvider);
    if (current.hasValue) return current.value!;
    try {
      return await ref.read(enginesProvider.future);
    } catch (_) {
      return const [];
    }
  }
}

void _validateSource(TileSource source) {
  if (source.connection.trim().isEmpty) {
    throw const DashboardFailure(
      DashboardErrorKind.invalid,
      'Select a connection for this tile.',
    );
  }
  switch (source.query) {
    case SavedQuerySource(:final path):
      if (path.trim().isEmpty) {
        throw const DashboardFailure(
          DashboardErrorKind.invalid,
          'Select a saved .sql query for this tile.',
        );
      }
      if (!path.endsWith('.sql')) {
        throw const DashboardFailure(
          DashboardErrorKind.unsupportedEngine,
          'Only .sql saved queries can back a dashboard tile.',
        );
      }
    case InlineQuerySource(:final sql):
      if (sql.trim().isEmpty) {
        throw const DashboardFailure(
          DashboardErrorKind.invalid,
          'Enter a SQL query to run.',
        );
      }
    case null:
      throw const DashboardFailure(
        DashboardErrorKind.invalid,
        'Choose a saved query or enter inline SQL.',
      );
  }
}

DashboardFailure _asFailure(Object error) => error is DashboardFailure
    ? error
    : DashboardFailure(DashboardErrorKind.unspecified, '$error');
