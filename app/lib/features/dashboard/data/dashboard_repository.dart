import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/dashboard.pbgrpc.dart' as pb;
import '../../connections/domain/cancellation.dart';
import '../domain/dashboard_models.dart';

abstract interface class DashboardRepository {
  Future<LoadedDashboard> loadDashboard(String rootId, String path);

  Future<SavedDashboard> saveDashboard({
    required String rootId,
    required String path,
    required Dashboard dashboard,
    String expectedHash = '',
    bool force = false,
  });

  /// Runs one tile query. Cancelling [cancel] cancels the underlying gRPC call.
  Future<pb.ChartData> runTile({
    required String sessionId,
    required String rootId,
    required TileSource source,
    int limitRows = 0,
    int timeoutMs = 0,
    String tileId = '',
    CancellationToken? cancel,
  });

  Future<List<StarterInfo>> listStarters();

  Future<CreatedStarter> createFromStarter({
    required String starterId,
    required String connectionId,
    required String rootId,
    String folder = '',
  });
}

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcDashboardRepository(() => supervisor.connection);
});

class GrpcDashboardRepository implements DashboardRepository {
  GrpcDashboardRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _unaryOptions = CallOptions(
    timeout: const Duration(seconds: 15),
  );

  CoreConnection get _conn {
    final c = _connection();
    if (c == null) {
      throw const DashboardFailure(
        DashboardErrorKind.unspecified,
        'Core is not connected',
        coreUnavailable: true,
      );
    }
    return c;
  }

  @override
  Future<LoadedDashboard> loadDashboard(String rootId, String path) async {
    final resp = await _guard(
      () => _conn.dashboardService.loadDashboard(
        pb.LoadDashboardRequest(rootId: rootId, path: path),
        options: _unaryOptions,
      ),
    );
    if (resp.hasError()) throw _failure(resp.error);
    return LoadedDashboard(
      dashboard: Dashboard.fromProto(resp.dashboard),
      hash: resp.hash,
      mtime: resp.hasMtime()
          ? resp.mtime.toDateTime().toUtc()
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      readOnly: resp.readOnly,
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
    final resp = await _guard(
      () => _conn.dashboardService.saveDashboard(
        pb.SaveDashboardRequest(
          rootId: rootId,
          path: path,
          dashboard: dashboard.toProto(),
          expectedHash: expectedHash,
          force: force,
        ),
        options: _unaryOptions,
      ),
    );
    if (resp.hasError()) throw _failure(resp.error);
    return SavedDashboard(
      hash: resp.hash,
      mtime: resp.hasMtime()
          ? resp.mtime.toDateTime().toUtc()
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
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
    if (cancel?.isCancelled ?? false) throw const OperationCancelled();
    final callTimeoutMs = timeoutMs > 0 ? timeoutMs + 5000 : 35000;
    final call = _conn.dashboardService.runTile(
      pb.RunTileRequest(
        sessionId: sessionId,
        rootId: rootId,
        source: source.toProto(),
        limitRows: limitRows,
        timeoutMs: timeoutMs,
        tileId: tileId,
      ),
      options: CallOptions(timeout: Duration(milliseconds: callTimeoutMs)),
    );
    var completed = false;
    if (cancel != null) {
      unawaited(
        cancel.whenCancelled.then((_) {
          if (!completed) return call.cancel();
        }),
      );
    }
    try {
      final resp = await call;
      if (resp.hasError()) throw _failure(resp.error);
      return resp.data..freeze();
    } on GrpcError catch (e) {
      if (e.code == StatusCode.cancelled && (cancel?.isCancelled ?? false)) {
        throw const OperationCancelled();
      }
      throw _grpcFailure(e, sessionNotFoundMeansLost: true);
    } finally {
      completed = true;
    }
  }

  @override
  Future<List<StarterInfo>> listStarters() async {
    final resp = await _guard(
      () => _conn.dashboardService.listStarters(
        pb.ListStartersRequest(),
        options: _unaryOptions,
      ),
    );
    return [
      for (final s in resp.starters)
        StarterInfo(
          id: s.id,
          title: s.title,
          description: s.description,
          engines: s.engines,
        ),
    ];
  }

  @override
  Future<CreatedStarter> createFromStarter({
    required String starterId,
    required String connectionId,
    required String rootId,
    String folder = '',
  }) async {
    final resp = await _guard(
      () => _conn.dashboardService.createFromStarter(
        pb.CreateFromStarterRequest(
          starterId: starterId,
          connectionId: connectionId,
          rootId: rootId,
          folder: folder,
        ),
        options: _unaryOptions,
      ),
    );
    if (resp.hasError()) throw _failure(resp.error);
    return CreatedStarter(
      dashboardPath: resp.dashboardPath,
      queryPaths: resp.queryPaths,
    );
  }

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on GrpcError catch (e) {
      throw _grpcFailure(e);
    }
  }
}

DashboardFailure _grpcFailure(
  GrpcError e, {
  bool sessionNotFoundMeansLost = false,
}) {
  final msg = e.message?.isNotEmpty == true
      ? e.message!
      : 'Dashboard request failed (${e.codeName})';
  return DashboardFailure(
    switch (e.code) {
      StatusCode.deadlineExceeded => DashboardErrorKind.timeout,
      StatusCode.notFound => DashboardErrorKind.notFound,
      StatusCode.invalidArgument => DashboardErrorKind.invalid,
      _ => DashboardErrorKind.unspecified,
    },
    msg,
    coreUnavailable: e.code == StatusCode.unavailable,
    sessionLost: sessionNotFoundMeansLost && e.code == StatusCode.notFound,
  );
}

DashboardFailure _failure(pb.DashboardError e) => DashboardFailure(
  _errorKind(e.kind),
  e.message,
  hint: e.hint,
  currentHash: e.currentHash,
);

DashboardErrorKind _errorKind(pb.DashboardErrorKind kind) => switch (kind) {
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_READ_ONLY =>
    DashboardErrorKind.notReadOnly,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_TOO_LARGE =>
    DashboardErrorKind.tooLarge,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_CONFLICT =>
    DashboardErrorKind.conflict,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE =>
    DashboardErrorKind.unsupportedEngine,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND =>
    DashboardErrorKind.connectionNotFound,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION =>
    DashboardErrorKind.unsupportedVersion,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_INVALID =>
    DashboardErrorKind.invalid,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_FOUND =>
    DashboardErrorKind.notFound,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_TIMEOUT =>
    DashboardErrorKind.timeout,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_QUERY_FAILED =>
    DashboardErrorKind.queryFailed,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE =>
    DashboardErrorKind.readOnlyUnavailable,
  _ => DashboardErrorKind.unspecified,
};
