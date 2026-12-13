import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/connections/domain/cancellation.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/dashboard/application/refresh_scheduler.dart';
import 'package:queravue/features/dashboard/application/tile_runner.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';

class _ScheduledTimer implements Timer {
  _ScheduledTimer(this.fireAt, this.callback, this.onCancel);

  final DateTime fireAt;
  final void Function() callback;
  final void Function(_ScheduledTimer) onCancel;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() {
    if (!_active) return;
    _active = false;
    onCancel(this);
  }

  void fire() {
    if (!_active) return;
    _active = false;
    callback();
  }
}

class _FakeClock {
  _FakeClock([DateTime? initial])
    : _now = (initial ?? DateTime.utc(2026, 12, 13, 12, 0, 0));

  DateTime _now;
  final List<_ScheduledTimer> _timers = [];

  DateTime now() => _now;

  Timer createTimer(Duration duration, void Function() callback) {
    final fireAt = _now.add(duration);
    late final _ScheduledTimer timer;
    timer = _ScheduledTimer(fireAt, callback, _timers.remove);
    _timers.add(timer);
    return timer;
  }

  Future<void> advance(Duration duration) async {
    final target = _now.add(duration);
    await _flush();
    while (true) {
      _ScheduledTimer? earliest;
      for (final t in _timers) {
        if (t.isActive && !t.fireAt.isAfter(target)) {
          if (earliest == null || t.fireAt.isBefore(earliest.fireAt)) {
            earliest = t;
          }
        }
      }
      if (earliest == null) break;
      _now = earliest.fireAt;
      _timers.remove(earliest);
      earliest.fire();
      await _flush();
    }
    _now = target;
    await _flush();
  }

  Future<void> _flush() async {
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

class _FakeSessionPool implements DashboardSessionPool {
  int openCount = 0;
  int invalidateCount = 0;
  int disposeCount = 0;
  final Map<String, String> _sessions = {};

  @override
  Future<String> acquire(String connectionId) async {
    return _sessions.putIfAbsent(connectionId, () {
      openCount++;
      return 'sess-$connectionId-$openCount';
    });
  }

  @override
  Future<void> invalidate(String connectionId) async {
    invalidateCount++;
    _sessions.remove(connectionId);
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
    _sessions.clear();
  }
}

pb.ChartData _sampleData(double val, DateTime at) => pb.ChartData(
  columns: [q.Column(name: 'v', kind: q.ValueKind.VALUE_KIND_FLOAT)],
  rows: [
    q.Row(values: [q.Value(doubleValue: val)]),
  ],
  executedAt: ts.Timestamp.fromDateTime(at.toUtc()),
);

DashboardTile _tile(
  String id, {
  String conn = 'c1',
  int? refreshOverrideSeconds,
  AccumulateConfig accumulate = const AccumulateConfig(),
  TileChartSpec chart = const TableChartSpec(),
}) => DashboardTile(
  id: id,
  title: 'Tile $id',
  source: TileSource(
    connection: conn,
    query: const InlineQuerySource('SELECT 1'),
  ),
  chart: chart,
  accumulate: accumulate,
  refreshOverrideSeconds: refreshOverrideSeconds,
);

void main() {
  late _FakeClock clock;
  late _FakeSessionPool pool;
  late List<ConnectionProfile> profiles;

  setUp(() {
    clock = _FakeClock();
    pool = _FakeSessionPool();
    profiles = [
      const ConnectionProfile(id: 'c1', name: 'Dev PG', engineId: 'postgres'),
      const ConnectionProfile(id: 'c2', name: 'Dev MySQL', engineId: 'mysql'),
      const ConnectionProfile(
        id: 'prod',
        name: 'Prod PG',
        engineId: 'postgres',
        production: true,
      ),
    ];
  });

  RefreshScheduler buildScheduler(TileQueryExecutor executeTile) =>
      RefreshScheduler(
        executeTile: executeTile,
        sessionPool: pool,
        resolveConnection: (ref) => resolveConnectionProfile(profiles, ref),
        clock: clock.now,
        timerFactory: clock.createTimer,
      );

  test(
    'respects dashboard default interval, per-tile override, and off',
    () async {
      final runs = <String, int>{};
      final scheduler = buildScheduler(({
        required String sessionId,
        required String rootId,
        required DashboardTile tile,
        int limitRows = 0,
        int timeoutMs = 0,
        required CancellationToken cancel,
      }) async {
        runs[tile.id] = (runs[tile.id] ?? 0) + 1;
        return _sampleData(runs[tile.id]!.toDouble(), clock.now());
      });
      addTearDown(scheduler.dispose);

      scheduler.configure(
        Dashboard(
          refreshIntervalSeconds: 5,
          tiles: [
            _tile('default_5s'),
            _tile('override_10s', refreshOverrideSeconds: 10),
            _tile('override_off', refreshOverrideSeconds: 0),
            _tile('floor_2s', refreshOverrideSeconds: 2),
          ],
        ),
        rootId: 'ws',
      );
      await clock.advance(Duration.zero);

      expect(runs, {
        'default_5s': 1,
        'override_10s': 1,
        'override_off': 1,
        'floor_2s': 1,
      });
      expect(scheduler.state.stateFor('floor_2s').effectiveIntervalSeconds, 5);
      expect(
        scheduler.state.stateFor('override_off').effectiveIntervalSeconds,
        0,
      );

      await clock.advance(const Duration(seconds: 5));
      expect(runs['default_5s'], 2);
      expect(runs['floor_2s'], 2);
      expect(runs['override_10s'], 1);
      expect(runs['override_off'], 1);

      await clock.advance(const Duration(seconds: 5));
      expect(runs['default_5s'], 3);
      expect(runs['floor_2s'], 3);
      expect(runs['override_10s'], 2);
      expect(runs['override_off'], 1);

      await scheduler.refreshTile('override_off');
      expect(runs['override_off'], 2);
    },
  );

  test('zero queries when hidden, unfocused, or closed, and cancels in-flight', () async {
    var totalCalls = 0;
    var cancelledCount = 0;
    final pendingCompleters = <Completer<pb.ChartData>>[];

    final scheduler = buildScheduler(({
      required String sessionId,
      required String rootId,
      required DashboardTile tile,
      int limitRows = 0,
      int timeoutMs = 0,
      required CancellationToken cancel,
    }) {
      totalCalls++;
      final c = Completer<pb.ChartData>();
      pendingCompleters.add(c);
      unawaited(
        cancel.whenCancelled.then((_) {
          cancelledCount++;
          if (!c.isCompleted) c.completeError(const OperationCancelled());
        }),
      );
      return c.future;
    });
    addTearDown(scheduler.dispose);

    // Start hidden: zero queries even after configure and advancing time.
    scheduler.setTabVisible(false);
    scheduler.configure(
      Dashboard(refreshIntervalSeconds: 5, tiles: [_tile('t1')]),
      rootId: 'ws',
    );
    await clock.advance(const Duration(seconds: 30));
    expect(totalCalls, 0);

    // Become visible -> starts 1st run (kept pending).
    scheduler.setTabVisible(true);
    await clock.advance(Duration.zero);
    expect(totalCalls, 1);
    expect(scheduler.state.stateFor('t1').isRunning, isTrue);

    // Blur window -> cancels in-flight run, sends zero queries while unfocused.
    scheduler.setWindowFocused(false);
    await clock.advance(Duration.zero);
    expect(cancelledCount, 1);
    expect(scheduler.state.stateFor('t1').isRunning, isFalse);

    await clock.advance(const Duration(seconds: 30));
    expect(totalCalls, 1);

    // Focus window -> resumes and runs again.
    scheduler.setWindowFocused(true);
    await clock.advance(Duration.zero);
    expect(totalCalls, 2);

    // Close dashboard -> cancels in-flight run and stops all ticks.
    scheduler.close();
    await clock.advance(Duration.zero);
    expect(cancelledCount, 2);

    await clock.advance(const Duration(seconds: 20));
    expect(totalCalls, 2);
  });

  test(
    'skips tick and increments lateCount when previous run is still in flight',
    () async {
      var calls = 0;
      Completer<pb.ChartData>? activeRun;

      final scheduler = buildScheduler(({
        required String sessionId,
        required String rootId,
        required DashboardTile tile,
        int limitRows = 0,
        int timeoutMs = 0,
        required CancellationToken cancel,
      }) {
        calls++;
        activeRun = Completer<pb.ChartData>();
        return activeRun!.future;
      });
      addTearDown(scheduler.dispose);

      scheduler.configure(
        Dashboard(refreshIntervalSeconds: 5, tiles: [_tile('t1')]),
        rootId: 'ws',
      );
      await clock.advance(Duration.zero);
      expect(calls, 1);
      expect(scheduler.state.stateFor('t1').lateCount, 0);

      // At 5s and 10s, t1 is still running -> skip & increment lateCount.
      await clock.advance(const Duration(seconds: 5));
      expect(calls, 1);
      expect(scheduler.state.stateFor('t1').lateCount, 1);

      await clock.advance(const Duration(seconds: 5));
      expect(calls, 1);
      expect(scheduler.state.stateFor('t1').lateCount, 2);

      // Complete the slow run at t=12s -> next tick at t=15s runs normally.
      await clock.advance(const Duration(seconds: 2));
      activeRun!.complete(_sampleData(99, clock.now()));
      await clock.advance(Duration.zero);
      expect(scheduler.state.stateFor('t1').phase, TileRunPhase.ready);

      await clock.advance(const Duration(seconds: 3));
      expect(calls, 2);
    },
  );

  test('serializes per connection and caps concurrent sessions at 4', () async {
    for (var i = 3; i <= 6; i++) {
      profiles.add(
        ConnectionProfile(id: 'c$i', name: 'Conn $i', engineId: 'postgres'),
      );
    }

    final activeByConn = <String, int>{};
    var maxActiveOnC1 = 0;
    var activeTotal = 0;
    var maxActiveTotal = 0;
    final completers = <String, Completer<pb.ChartData>>{};

    final scheduler = buildScheduler(({
      required String sessionId,
      required String rootId,
      required DashboardTile tile,
      int limitRows = 0,
      int timeoutMs = 0,
      required CancellationToken cancel,
    }) {
      final conn = tile.source.connection;
      activeByConn[conn] = (activeByConn[conn] ?? 0) + 1;
      if (conn == 'c1' && activeByConn[conn]! > maxActiveOnC1) {
        maxActiveOnC1 = activeByConn[conn]!;
      }
      activeTotal++;
      if (activeTotal > maxActiveTotal) maxActiveTotal = activeTotal;

      final c = Completer<pb.ChartData>();
      completers[tile.id] = c;
      return c.future.whenComplete(() {
        activeByConn[conn] = activeByConn[conn]! - 1;
        activeTotal--;
      });
    });
    addTearDown(scheduler.dispose);

    scheduler.configure(
      Dashboard(
        refreshIntervalSeconds: 0,
        tiles: [
          _tile('t1a', conn: 'c1'),
          _tile('t1b', conn: 'c1'),
          _tile('t2', conn: 'c2'),
          _tile('t3', conn: 'c3'),
          _tile('t4', conn: 'c4'),
          _tile('t5', conn: 'c5'),
          _tile('t6', conn: 'c6'),
        ],
      ),
      rootId: 'ws',
    );
    await clock.advance(Duration.zero);

    // c1, c2, c3, c4 are active (4 concurrent sessions); t1b serialized behind t1a; t5 & t6 queued.
    expect(activeTotal, 4);
    expect(maxActiveTotal, 4);
    expect(maxActiveOnC1, 1);
    expect(completers.keys.toSet(), {'t1a', 't2', 't3', 't4'});

    // Complete t2 -> t5 starts.
    completers['t2']!.complete(_sampleData(2, clock.now()));
    await clock.advance(Duration.zero);
    expect(completers.containsKey('t5'), isTrue);
    expect(activeTotal, 4);
    expect(maxActiveTotal, 4);

    // Complete t1a -> t6 (FIFO waiter) starts; t1b is still queued.
    completers['t1a']!.complete(_sampleData(1, clock.now()));
    await clock.advance(Duration.zero);
    expect(completers.containsKey('t6'), isTrue);
    expect(maxActiveOnC1, 1);
    expect(activeTotal, 4);
    expect(maxActiveTotal, 4);

    // Complete t3 -> t1b (on c1) starts.
    completers['t3']!.complete(_sampleData(3, clock.now()));
    await clock.advance(Duration.zero);
    expect(completers.containsKey('t1b'), isTrue);
    expect(maxActiveOnC1, 1);
    expect(activeTotal, 4);
    expect(maxActiveTotal, 4);

    // Complete remaining.
    for (final key in ['t4', 't5', 't6', 't1b']) {
      completers[key]!.complete(_sampleData(1, clock.now()));
    }
    await clock.advance(Duration.zero);
    expect(activeTotal, 0);
  });

  test(
    '2x exponential backoff up to 5 min keeping last good data and recovers',
    () async {
      var shouldFail = false;
      final runTimes = <DateTime>[];

      final scheduler = buildScheduler(({
        required String sessionId,
        required String rootId,
        required DashboardTile tile,
        int limitRows = 0,
        int timeoutMs = 0,
        required CancellationToken cancel,
      }) async {
        runTimes.add(clock.now());
        if (shouldFail) {
          throw const DashboardFailure(DashboardErrorKind.queryFailed, 'boom');
        }
        return _sampleData(42, clock.now());
      });
      addTearDown(scheduler.dispose);

      scheduler.configure(
        Dashboard(refreshIntervalSeconds: 5, tiles: [_tile('t1')]),
        rootId: 'ws',
      );
      await clock.advance(Duration.zero);
      expect(scheduler.state.stateFor('t1').hasData, isTrue);
      expect(
        scheduler.state
            .stateFor('t1')
            .data!
            .rows
            .first
            .values
            .first
            .doubleValue,
        42,
      );

      // Start failing: backoff 10s, 20s, 40s, 80s, 160s, 300s, 300s
      shouldFail = true;
      await clock.advance(const Duration(seconds: 5)); // failure 1 at t=5s
      expect(scheduler.state.stateFor('t1').consecutiveFailures, 1);
      expect(scheduler.state.stateFor('t1').isStale, isTrue);
      expect(
        scheduler.state
            .stateFor('t1')
            .data!
            .rows
            .first
            .values
            .first
            .doubleValue,
        42,
      );

      final expectedDelays = [10, 20, 40, 80, 160, 300, 300];
      for (var i = 0; i < expectedDelays.length; i++) {
        final delay = expectedDelays[i];
        final countBefore = runTimes.length;
        await clock.advance(Duration(seconds: delay - 1));
        expect(
          runTimes.length,
          countBefore,
          reason: 'should not fire before ${delay}s',
        );
        await clock.advance(const Duration(seconds: 1));
        expect(
          runTimes.length,
          countBefore + 1,
          reason: 'should fire at ${delay}s',
        );
        expect(scheduler.state.stateFor('t1').consecutiveFailures, i + 2);
      }

      // Recover on next tick after 300s
      shouldFail = false;
      await clock.advance(const Duration(seconds: 300));
      expect(scheduler.state.stateFor('t1').consecutiveFailures, 0);
      expect(scheduler.state.stateFor('t1').isStale, isFalse);
      expect(scheduler.state.stateFor('t1').error, isNull);

      // Back to normal 5s interval
      final countAfterRecovery = runTimes.length;
      await clock.advance(const Duration(seconds: 5));
      expect(runTimes.length, countAfterRecovery + 1);
    },
  );

  test(
    'enforces 15s floor and 10s timeout on production connections',
    () async {
      final timeouts = <String, int>{};
      var runs = 0;

      final scheduler = buildScheduler(({
        required String sessionId,
        required String rootId,
        required DashboardTile tile,
        int limitRows = 0,
        int timeoutMs = 0,
        required CancellationToken cancel,
      }) async {
        runs++;
        timeouts[tile.id] = timeoutMs;
        return _sampleData(1, clock.now());
      });
      addTearDown(scheduler.dispose);

      scheduler.configure(
        Dashboard(
          refreshIntervalSeconds: 5,
          tiles: [
            _tile('p1', conn: 'prod'),
            _tile('d1', conn: 'c1'),
          ],
        ),
        rootId: 'ws',
      );
      await clock.advance(Duration.zero);

      expect(scheduler.state.hasProductionTiles, isTrue);
      expect(scheduler.state.minRefreshSeconds, 15);
      expect(scheduler.state.stateFor('p1').isProduction, isTrue);
      expect(scheduler.state.stateFor('p1').effectiveIntervalSeconds, 15);
      expect(scheduler.state.stateFor('d1').isProduction, isFalse);
      expect(scheduler.state.stateFor('d1').effectiveIntervalSeconds, 15);
      expect(timeouts['p1'], RefreshScheduler.productionTimeoutMs);
      expect(timeouts['d1'], 0);
      expect(runs, 2);

      // At 10s, still no second run because of 15s production floor.
      await clock.advance(const Duration(seconds: 10));
      expect(runs, 2);

      // At 15s, second run happens for both tiles.
      await clock.advance(const Duration(seconds: 5));
      expect(runs, 4);
    },
  );

  test('a production flag set while open applies the floor at once', () async {
    var runs = 0;
    final scheduler = buildScheduler(({
      required String sessionId,
      required String rootId,
      required DashboardTile tile,
      int limitRows = 0,
      int timeoutMs = 0,
      required CancellationToken cancel,
    }) async {
      runs++;
      return _sampleData(1, clock.now());
    });
    addTearDown(scheduler.dispose);

    scheduler.configure(
      Dashboard(refreshIntervalSeconds: 5, tiles: [_tile('t1')]),
      rootId: 'ws',
    );
    await clock.advance(Duration.zero);
    expect(scheduler.state.hasProductionTiles, isFalse);

    profiles[0] = const ConnectionProfile(
      id: 'c1',
      name: 'Dev PG',
      engineId: 'postgres',
      production: true,
    );
    scheduler.reapplyConnections();

    expect(scheduler.state.hasProductionTiles, isTrue);
    expect(scheduler.state.minRefreshSeconds, 15);
    expect(scheduler.state.stateFor('t1').effectiveIntervalSeconds, 15);
    expect(runs, 1);
    await clock.advance(const Duration(seconds: 10));
    expect(runs, 1);
    await clock.advance(const Duration(seconds: 5));
    expect(runs, 2);
  });

  test(
    'reuses sessions with 30s close grace and cancels grace on reopen',
    () async {
      final scheduler = buildScheduler(
        ({
          required String sessionId,
          required String rootId,
          required DashboardTile tile,
          int limitRows = 0,
          int timeoutMs = 0,
          required CancellationToken cancel,
        }) async => _sampleData(1, clock.now()),
      );
      addTearDown(scheduler.dispose);

      scheduler.configure(
        Dashboard(
          refreshIntervalSeconds: 5,
          tiles: [
            _tile(
              't1',
              conn: 'c1',
              accumulate: const AccumulateConfig(enabled: true, maxPoints: 10),
              chart: LineChartSpec(
                xColumn: 'executed_at',
                yColumns: const ['v'],
              ),
            ),
            _tile('t2', conn: 'c1'),
          ],
        ),
        rootId: 'ws',
      );
      await clock.advance(Duration.zero);
      expect(pool.openCount, 1);
      expect(scheduler.bufferFor('t1')?.length, 1);

      // Close and reopen within 20s -> session NOT disposed, grace cancelled.
      scheduler.close();
      await clock.advance(const Duration(seconds: 20));
      expect(pool.disposeCount, 0);

      scheduler.reopen();
      await clock.advance(Duration.zero);
      expect(pool.openCount, 1);

      // Close and wait full 30s -> session disposed, accumulate buffer cleared.
      scheduler.close();
      await clock.advance(const Duration(seconds: 29));
      expect(pool.disposeCount, 0);
      await clock.advance(const Duration(seconds: 1));
      expect(pool.disposeCount, 1);
      expect(scheduler.bufferFor('t1'), isNull);
    },
  );

  test(
    'accumulates KPI previousValue and sparkline across refreshes',
    () async {
      var value = 10.0;
      final scheduler = buildScheduler(({
        required String sessionId,
        required String rootId,
        required DashboardTile tile,
        int limitRows = 0,
        int timeoutMs = 0,
        required CancellationToken cancel,
      }) async {
        final res = _sampleData(value, clock.now());
        value += 5;
        return res;
      });
      addTearDown(scheduler.dispose);

      scheduler.configure(
        Dashboard(
          refreshIntervalSeconds: 5,
          tiles: [
            _tile(
              'kpi1',
              accumulate: const AccumulateConfig(enabled: true, maxPoints: 5),
              chart: KpiChartSpec(
                valueColumn: 'v',
                showDelta: true,
                showSparkline: true,
              ),
            ),
          ],
        ),
        rootId: 'ws',
      );
      await clock.advance(Duration.zero);
      expect(scheduler.state.stateFor('kpi1').previousValue, isNull);
      expect(scheduler.state.stateFor('kpi1').accumulatedPoints, [10.0]);

      await clock.advance(const Duration(seconds: 5));
      expect(scheduler.state.stateFor('kpi1').previousValue, 10.0);
      expect(scheduler.state.stateFor('kpi1').accumulatedPoints, [10.0, 15.0]);

      await clock.advance(const Duration(seconds: 5));
      expect(scheduler.state.stateFor('kpi1').previousValue, 15.0);
      expect(scheduler.state.stateFor('kpi1').accumulatedPoints, [
        10.0,
        15.0,
        20.0,
      ]);
    },
  );
}
