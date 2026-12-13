import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/dashboard/application/tile_runner.dart';
import 'package:queravue/features/dashboard/data/dashboard_repository.dart';
import 'package:queravue/features/dashboard/data/fake_dashboard_repository.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/editor/data/query_repository.dart';

import '../../../support/fake_connections_repository.dart';
import '../../../support/fake_query_repository.dart';
import '../../../support/providers.dart';

pb.ChartData _sampleData(int val) => pb.ChartData(
  columns: [q.Column(name: 'n', kind: q.ValueKind.VALUE_KIND_INT)],
  rows: [
    q.Row(values: [q.Value(intValue: Int64(val))]),
  ],
);

void main() {
  late FakeDashboardRepository dashRepo;
  late FakeConnectionsRepository connRepo;
  late FakeQueryRepository queryRepo;
  late ProviderContainer container;
  late TileRunner runner;

  setUp(() async {
    dashRepo = FakeDashboardRepository(defaultChartData: _sampleData(1));
    connRepo =
        FakeConnectionsRepository(
            initial: const [
              ConnectionProfile(
                id: 'c1',
                name: 'Primary PG',
                engineId: 'postgres',
              ),
              ConnectionProfile(
                id: 'c2',
                name: 'Cache Redis',
                engineId: 'redis',
              ),
            ],
          )
          ..engines = [
            const EngineSpec(
              id: 'postgres',
              displayName: 'PostgreSQL',
              fields: [],
              capabilities: {'connect', 'execute'},
            ),
            const EngineSpec(
              id: 'redis',
              displayName: 'Redis',
              fields: [],
              capabilities: {'connect', 'key_value_store'},
            ),
          ];
    queryRepo = FakeQueryRepository();
    container = ProviderContainer(
      overrides: [
        ...fakeCoreOverrides(connRepo),
        dashboardRepositoryProvider.overrideWithValue(dashRepo),
        queryRepositoryProvider.overrideWithValue(queryRepo),
      ],
    );
    addTearDown(container.dispose);
    await container.read(connectionsControllerProvider.future);
    await container.read(enginesProvider.future);
    container.listen(tileRunnerProvider('dash'), (_, _) {});
    runner = container.read(tileRunnerProvider('dash').notifier);
  });

  TileRunnerState state() => container.read(tileRunnerProvider('dash'));

  test('resolves connection by id and name and reuses one session', () async {
    const tById = DashboardTile(
      id: 't1',
      source: TileSource(
        connection: 'c1',
        query: InlineQuerySource('SELECT 1'),
      ),
    );
    const tByName = DashboardTile(
      id: 't2',
      source: TileSource(
        connection: 'Primary PG',
        query: InlineQuerySource('SELECT 2'),
      ),
    );

    await runner.runTile(tile: tById, rootId: 'ws');
    await runner.runTile(tile: tByName, rootId: 'ws');

    expect(queryRepo.openSessions, 1);
    expect(dashRepo.runCalls, hasLength(2));
    expect(state().stateFor('t1').phase, TileRunPhase.ready);
    expect(state().stateFor('t2').phase, TileRunPhase.ready);
  });

  test(
    'missing connection fails with connectionNotFound without RPC',
    () async {
      const tile = DashboardTile(
        id: 't1',
        source: TileSource(
          connection: 'unknown-conn',
          query: InlineQuerySource('SELECT 1'),
        ),
      );

      final res = await runner.runTile(tile: tile, rootId: 'ws');
      expect(res, isNull);
      expect(dashRepo.runCalls, isEmpty);
      expect(state().stateFor('t1').phase, TileRunPhase.failed);
      expect(
        state().stateFor('t1').error?.kind,
        DashboardErrorKind.connectionNotFound,
      );
    },
  );

  test('unsupported engine fails with unsupportedEngine without RPC', () async {
    const tile = DashboardTile(
      id: 't1',
      source: TileSource(connection: 'c2', query: InlineQuerySource('GET k')),
    );

    await runner.runTile(tile: tile, rootId: 'ws');
    expect(dashRepo.runCalls, isEmpty);
    expect(
      state().stateFor('t1').error?.kind,
      DashboardErrorKind.unsupportedEngine,
    );
  });

  test('skips overlapping tick for same tile and marks lateCount', () async {
    final gate = Completer<void>();
    dashRepo.holdRun = gate;
    const tile = DashboardTile(
      id: 't1',
      source: TileSource(
        connection: 'c1',
        query: InlineQuerySource('SELECT 1'),
      ),
    );

    final first = runner.runTile(tile: tile, rootId: 'ws');
    await Future<void>.delayed(Duration.zero);
    expect(state().stateFor('t1').isRunning, isTrue);

    final skipped = await runner.runTile(
      tile: tile,
      rootId: 'ws',
      skipIfRunning: true,
    );
    expect(skipped, isNull);
    expect(state().stateFor('t1').lateCount, 1);
    expect(dashRepo.runCalls, hasLength(1));

    gate.complete();
    await first;
    expect(state().stateFor('t1').phase, TileRunPhase.ready);
  });

  test('runs on same connection execute serially', () async {
    var active = 0;
    var maxActive = 0;
    final firstStarted = Completer<void>();
    final releaseFirst = Completer<void>();

    dashRepo.onRunTile = (call) async {
      active++;
      if (active > maxActive) maxActive = active;
      if (call.tileId == 't1') {
        firstStarted.complete();
        await releaseFirst.future;
      }
      active--;
      return _sampleData(call.tileId == 't1' ? 10 : 20);
    };

    final f1 = runner.runTile(
      tile: const DashboardTile(
        id: 't1',
        source: TileSource(
          connection: 'c1',
          query: InlineQuerySource('SELECT 10'),
        ),
      ),
      rootId: 'ws',
    );
    await firstStarted.future;

    final f2 = runner.runTile(
      tile: const DashboardTile(
        id: 't2',
        source: TileSource(
          connection: 'c1',
          query: InlineQuerySource('SELECT 20'),
        ),
      ),
      rootId: 'ws',
    );
    await Future<void>.delayed(Duration.zero);
    expect(dashRepo.runCalls, hasLength(1));

    releaseFirst.complete();
    await Future.wait([f1, f2]);
    expect(maxActive, 1);
    expect(dashRepo.runCalls, hasLength(2));
  });

  test(
    'failure preserves previous good data and counts consecutive failures',
    () async {
      const tile = DashboardTile(
        id: 't1',
        source: TileSource(
          connection: 'c1',
          query: InlineQuerySource('SELECT 1'),
        ),
      );
      dashRepo.resultsByTileId['t1'] = _sampleData(99);
      await runner.runTile(tile: tile, rootId: 'ws');
      expect(
        state().stateFor('t1').data?.rows.single.values.single.intValue,
        Int64(99),
      );

      dashRepo.errorsByTileId['t1'] = const DashboardFailure(
        DashboardErrorKind.timeout,
        'timed out',
      );
      await runner.runTile(tile: tile, rootId: 'ws');
      final s = state().stateFor('t1');
      expect(s.phase, TileRunPhase.failed);
      expect(s.error?.kind, DashboardErrorKind.timeout);
      expect(s.consecutiveFailures, 1);
      expect(s.data?.rows.single.values.single.intValue, Int64(99));
    },
  );

  test(
    'cancelTile and cancelPreview cancel in-flight calls and keep state clean',
    () async {
      final gate = Completer<void>();
      dashRepo.holdRun = gate;

      final tileFuture = runner.runTile(
        tile: const DashboardTile(
          id: 't1',
          source: TileSource(
            connection: 'c1',
            query: InlineQuerySource('SELECT 1'),
          ),
        ),
        rootId: 'ws',
      );
      await Future<void>.delayed(Duration.zero);
      expect(state().stateFor('t1').isRunning, isTrue);

      runner.cancelTile('t1');
      await tileFuture;
      expect(state().stateFor('t1').phase, TileRunPhase.idle);
      expect(state().stateFor('t1').error, isNull);

      final previewFuture = runner.runPreview(
        source: const TileSource(
          connection: 'c1',
          query: InlineQuerySource('SELECT 1'),
        ),
        rootId: 'ws',
      );
      await Future<void>.delayed(Duration.zero);
      expect(state().preview.isRunning, isTrue);

      runner.cancelPreview();
      await previewFuture;
      expect(state().preview.phase, TileRunPhase.idle);
      expect(state().preview.error, isNull);

      gate.complete();
    },
  );

  test('disposing runner closes acquired sessions', () async {
    await runner.runTile(
      tile: const DashboardTile(
        id: 't1',
        source: TileSource(
          connection: 'c1',
          query: InlineQuerySource('SELECT 1'),
        ),
      ),
      rootId: 'ws',
    );
    expect(queryRepo.openSessions, 1);
    expect(queryRepo.closedSessions, isEmpty);

    container.invalidate(tileRunnerProvider('dash'));
    await Future<void>.delayed(Duration.zero);
    expect(queryRepo.closedSessions, ['session-1']);
  });

  test('retries once when sessionLost occurs', () async {
    var attempts = 0;
    dashRepo.onRunTile = (call) async {
      attempts++;
      if (attempts == 1) {
        throw const DashboardFailure(
          DashboardErrorKind.notFound,
          'session gone',
          sessionLost: true,
        );
      }
      return _sampleData(77);
    };

    final data = await runner.runTile(
      tile: const DashboardTile(
        id: 't1',
        source: TileSource(
          connection: 'c1',
          query: InlineQuerySource('SELECT 77'),
        ),
      ),
      rootId: 'ws',
    );

    expect(attempts, 2);
    expect(queryRepo.openSessions, 2);
    expect(queryRepo.closedSessions, ['session-1']);
    expect(data?.rows.single.values.single.intValue, Int64(77));
  });
}
