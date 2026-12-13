import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pbgrpc.dart'
    as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/connections/domain/cancellation.dart';
import 'package:queravue/features/dashboard/data/dashboard_repository.dart';
import 'package:queravue/features/dashboard/data/fake_dashboard_repository.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';

import '../../../support/fakes.dart';

class _TestDashboardService extends pb.DashboardServiceBase {
  pb.LoadDashboardResponse? nextLoad;
  pb.SaveDashboardResponse? nextSave;
  Completer<void>? holdRunTile;
  pb.RunTileResponse? nextRunTile;
  bool throwNotFoundOnRun = false;
  pb.CreateFromStarterResponse? nextStarter;
  final List<pb.SaveDashboardRequest> saveRequests = [];
  final List<pb.RunTileRequest> runRequests = [];

  @override
  Future<pb.LoadDashboardResponse> loadDashboard(
    ServiceCall call,
    pb.LoadDashboardRequest request,
  ) async => nextLoad ?? pb.LoadDashboardResponse();

  @override
  Future<pb.SaveDashboardResponse> saveDashboard(
    ServiceCall call,
    pb.SaveDashboardRequest request,
  ) async {
    saveRequests.add(request);
    return nextSave ?? pb.SaveDashboardResponse();
  }

  @override
  Future<pb.RunTileResponse> runTile(
    ServiceCall call,
    pb.RunTileRequest request,
  ) async {
    runRequests.add(request);
    if (throwNotFoundOnRun) {
      throw const GrpcError.notFound('unknown session');
    }
    if (holdRunTile case final gate?) {
      await gate.future;
    }
    return nextRunTile ?? pb.RunTileResponse();
  }

  @override
  Future<pb.ListStartersResponse> listStarters(
    ServiceCall call,
    pb.ListStartersRequest request,
  ) async => pb.ListStartersResponse(
    starters: [
      pb.Starter(
        id: 'pg',
        title: 'PostgreSQL',
        description: 'PG overview',
        engines: ['postgres'],
      ),
    ],
  );

  @override
  Future<pb.CreateFromStarterResponse> createFromStarter(
    ServiceCall call,
    pb.CreateFromStarterRequest request,
  ) async => nextStarter ?? pb.CreateFromStarterResponse();
}

class _LoopbackCoreConnection extends FakeCoreConnection {
  _LoopbackCoreConnection(this.channel)
    : dashboardService = pb.DashboardServiceClient(channel),
      super(FakeCoreHandle(1));

  final ClientChannel channel;

  @override
  final pb.DashboardServiceClient dashboardService;

  @override
  Future<void> close() async => channel.terminate();
}

void main() {
  group('GrpcDashboardRepository', () {
    late _TestDashboardService service;
    late GrpcDashboardRepository repo;

    setUp(() async {
      service = _TestDashboardService();
      final server = Server.create(services: [service]);
      await server.serve(address: InternetAddress.loopbackIPv4, port: 0);
      addTearDown(server.shutdown);

      final channel = ClientChannel(
        '127.0.0.1',
        port: server.port!,
        options: const ChannelOptions(
          credentials: ChannelCredentials.insecure(),
        ),
      );
      final conn = _LoopbackCoreConnection(channel);
      addTearDown(conn.close);

      repo = GrpcDashboardRepository(() => conn);
    });

    test(
      'loadDashboard decodes dashboard, hash, mtime, and readOnly',
      () async {
        final now = DateTime.utc(2026, 12, 13, 10, 0);
        service.nextLoad = pb.LoadDashboardResponse(
          dashboard: pb.Dashboard(
            formatVersion: 2,
            title: 'Future dash',
            refresh: pb.RefreshPolicy(intervalSeconds: 30),
            tiles: [
              pb.Tile(
                id: 't1',
                title: 'Throughput',
                source: pb.TileSource(
                  connection: 'pg-main',
                  savedQuery: pb.SavedQueryRef(path: 'queries/qps.sql'),
                ),
                chart: pb.ChartSpec(
                  line: pb.LineChart(
                    xColumn: 'ts',
                    yColumns: ['qps'],
                    area: true,
                  ),
                ),
                accumulate: pb.AccumulatePolicy(enabled: true, maxPoints: 180),
                refreshOverride: pb.RefreshPolicy(intervalSeconds: 5),
                layout: pb.Layout(x: 0, y: 0, w: 6, h: 3),
              ),
            ],
          ),
          hash: 'abc123',
          mtime: ts.Timestamp.fromDateTime(now),
          readOnly: true,
        );

        final loaded = await repo.loadDashboard('ws', 'ops.qvdash.json');
        expect(loaded.hash, 'abc123');
        expect(loaded.mtime, now);
        expect(loaded.readOnly, isTrue);
        expect(loaded.dashboard.formatVersion, 2);
        expect(loaded.dashboard.title, 'Future dash');
        expect(loaded.dashboard.refreshIntervalSeconds, 30);
        final tile = loaded.dashboard.tiles.single;
        expect(tile.id, 't1');
        expect(tile.source.query, const SavedQuerySource('queries/qps.sql'));
        expect(
          tile.chart,
          LineChartSpec(xColumn: 'ts', yColumns: const ['qps'], area: true),
        );
        expect(
          tile.accumulate,
          const AccumulateConfig(enabled: true, maxPoints: 180),
        );
        expect(tile.refreshOverrideSeconds, 5);
      },
    );

    test('saveDashboard maps CONFLICT and preserves currentHash', () async {
      service.nextSave = pb.SaveDashboardResponse(
        error: pb.DashboardError(
          kind: pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_CONFLICT,
          message: 'changed on disk',
          currentHash: 'disk-hash',
        ),
      );

      await expectLater(
        () => repo.saveDashboard(
          rootId: 'ws',
          path: 'ops.qvdash.json',
          dashboard: Dashboard(title: 'Ops'),
          expectedHash: 'old-hash',
        ),
        throwsA(
          isA<DashboardFailure>()
              .having((e) => e.kind, 'kind', DashboardErrorKind.conflict)
              .having((e) => e.currentHash, 'currentHash', 'disk-hash'),
        ),
      );
      expect(service.saveRequests.single.expectedHash, 'old-hash');
    });

    test('runTile returns frozen ChartData and maps in-band errors', () async {
      service.nextRunTile = pb.RunTileResponse(
        data: pb.ChartData(
          columns: [q.Column(name: 'c', kind: q.ValueKind.VALUE_KIND_INT)],
          rows: [
            q.Row(values: [q.Value(intValue: Int64(7))]),
          ],
        ),
      );

      final data = await repo.runTile(
        sessionId: 's1',
        rootId: 'ws',
        source: const TileSource(
          connection: 'c1',
          query: InlineQuerySource('SELECT 7 AS c'),
        ),
        tileId: 't1',
      );
      expect(data.rows.single.values.single.intValue, Int64(7));
      expect(() => data.rows.clear(), throwsUnsupportedError);

      service.nextRunTile = pb.RunTileResponse(
        error: pb.DashboardError(
          kind: pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_READ_ONLY,
          message: 'DELETE is not allowed',
          hint: 'Use SELECT only',
        ),
      );
      await expectLater(
        () => repo.runTile(
          sessionId: 's1',
          rootId: 'ws',
          source: const TileSource(
            connection: 'c1',
            query: InlineQuerySource('DELETE FROM t'),
          ),
        ),
        throwsA(
          isA<DashboardFailure>()
              .having((e) => e.kind, 'kind', DashboardErrorKind.notReadOnly)
              .having((e) => e.hint, 'hint', 'Use SELECT only'),
        ),
      );
    });

    test('runTile cancellation throws OperationCancelled and notFound marks sessionLost', () async {
      final gate = Completer<void>();
      service.holdRunTile = gate;
      final token = CancellationToken();
      final future = repo.runTile(
        sessionId: 's1',
        rootId: 'ws',
        source: const TileSource(
          connection: 'c1',
          query: InlineQuerySource('SELECT 1'),
        ),
        cancel: token,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      token.cancel();
      await expectLater(future, throwsA(isA<OperationCancelled>()));
      gate.complete();

      service.holdRunTile = null;
      service.throwNotFoundOnRun = true;
      await expectLater(
        () => repo.runTile(
          sessionId: 'missing',
          rootId: 'ws',
          source: const TileSource(
            connection: 'c1',
            query: InlineQuerySource('SELECT 1'),
          ),
        ),
        throwsA(
          isA<DashboardFailure>().having(
            (e) => e.sessionLost,
            'sessionLost',
            true,
          ),
        ),
      );
    });

    test('listStarters and createFromStarter map responses', () async {
      final starters = await repo.listStarters();
      expect(starters.single.id, 'pg');

      service.nextStarter = pb.CreateFromStarterResponse(
        dashboardPath: 'pg.qvdash.json',
        queryPaths: ['pg/a.sql'],
      );
      final created = await repo.createFromStarter(
        starterId: 'pg',
        connectionId: 'c1',
        rootId: 'ws',
      );
      expect(created.dashboardPath, 'pg.qvdash.json');
      expect(created.queryPaths, ['pg/a.sql']);
    });
  });

  group('FakeDashboardRepository', () {
    test(
      'enforces conflicts, read-only future versions, and validation',
      () async {
        final repo = FakeDashboardRepository();
        final dash = Dashboard(
          title: 'Ops',
          tiles: [
            const DashboardTile(
              id: 't1',
              title: 'Active',
              source: TileSource(
                connection: 'c1',
                query: InlineQuerySource('SELECT 1'),
              ),
            ),
          ],
        );

        final firstSave = await repo.saveDashboard(
          rootId: 'ws',
          path: 'ops.qvdash.json',
          dashboard: dash,
        );
        expect(firstSave.hash, isNotEmpty);

        // Empty expectedHash over existing file is a CONFLICT.
        await expectLater(
          () => repo.saveDashboard(
            rootId: 'ws',
            path: 'ops.qvdash.json',
            dashboard: dash,
          ),
          throwsA(
            isA<DashboardFailure>()
                .having((e) => e.kind, 'kind', DashboardErrorKind.conflict)
                .having((e) => e.currentHash, 'currentHash', firstSave.hash),
          ),
        );

        // Stale hash is a CONFLICT; force overwrites.
        repo.editExternally(
          'ws',
          'ops.qvdash.json',
          dash.copyWith(title: 'Other'),
        );
        await expectLater(
          () => repo.saveDashboard(
            rootId: 'ws',
            path: 'ops.qvdash.json',
            dashboard: dash.copyWith(title: 'Mine'),
            expectedHash: firstSave.hash,
          ),
          throwsA(
            isA<DashboardFailure>().having(
              (e) => e.isConflict,
              'conflict',
              true,
            ),
          ),
        );

        final forced = await repo.saveDashboard(
          rootId: 'ws',
          path: 'ops.qvdash.json',
          dashboard: dash.copyWith(title: 'Mine'),
          expectedHash: firstSave.hash,
          force: true,
        );
        expect(forced.hash, isNotEmpty);

        // Read-only future version cannot save.
        repo.putDashboard(
          'ws',
          'future.qvdash.json',
          Dashboard(formatVersion: 99, title: 'Future'),
          readOnly: true,
        );
        final loadedFuture = await repo.loadDashboard(
          'ws',
          'future.qvdash.json',
        );
        expect(loadedFuture.readOnly, isTrue);
        await expectLater(
          () => repo.saveDashboard(
            rootId: 'ws',
            path: 'future.qvdash.json',
            dashboard: dash,
            expectedHash: loadedFuture.hash,
            force: true,
          ),
          throwsA(
            isA<DashboardFailure>().having(
              (e) => e.kind,
              'kind',
              DashboardErrorKind.unsupportedVersion,
            ),
          ),
        );

        // Rejects .mongo.js saved query as UNSUPPORTED_ENGINE.
        await expectLater(
          () => repo.saveDashboard(
            rootId: 'ws',
            path: 'bad.qvdash.json',
            dashboard: Dashboard(
              tiles: [
                const DashboardTile(
                  id: 'm1',
                  source: TileSource(
                    connection: 'c1',
                    query: SavedQuerySource('scripts/clean.mongo.js'),
                  ),
                ),
              ],
            ),
          ),
          throwsA(
            isA<DashboardFailure>().having(
              (e) => e.kind,
              'kind',
              DashboardErrorKind.unsupportedEngine,
            ),
          ),
        );
      },
    );
  });
}
