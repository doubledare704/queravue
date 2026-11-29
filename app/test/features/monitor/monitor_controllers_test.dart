import 'dart:async';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/monitor/application/activity_controller.dart';
import 'package:queravue/features/monitor/application/metrics_controller.dart';
import 'package:queravue/features/monitor/application/slow_queries_controller.dart';
import 'package:queravue/features/monitor/application/topology_controller.dart';
import 'package:queravue/features/monitor/data/monitor_repository.dart';
import 'package:queravue/features/monitor/domain/monitor_models.dart';
import 'package:queravue/features/monitor/presentation/sparkline_painter.dart';

import '../../support/fake_connections_repository.dart';
import '../../support/fake_monitor_repository.dart';
import '../../support/fake_query_repository.dart';
import '../../support/providers.dart';

const _descriptors = [
  MetricDescriptor(
    key: 'connections.active',
    label: 'Active connections',
    unit: MetricUnit.count,
    kind: MetricKind.gauge,
    group: MetricGroup.connections,
  ),
  MetricDescriptor(
    key: 'throughput.queries_per_sec',
    label: 'Queries / sec',
    unit: MetricUnit.perSecond,
    kind: MetricKind.counter,
    group: MetricGroup.throughput,
  ),
  MetricDescriptor(
    key: 'replication.lag_seconds',
    label: 'Replication lag',
    unit: MetricUnit.seconds,
    kind: MetricKind.gauge,
    group: MetricGroup.replication,
  ),
];

Future<ProviderContainer> _makeConnectedContainer(
  FakeMonitorRepository monitorRepo, {
  Set<String> capabilities = const {'monitor', 'slow_queries', 'topology'},
}) async {
  final queryRepo = FakeQueryRepository()..capabilities = capabilities;
  final connectionsRepo = FakeConnectionsRepository();
  final container = ProviderContainer(
    overrides: [
      ...fakeCoreOverrides(connectionsRepo),
      queryRepositoryProvider.overrideWithValue(queryRepo),
      monitorRepositoryProvider.overrideWithValue(monitorRepo),
    ],
  );
  addTearDown(container.dispose);
  await container.read(connectionSessionProvider('conn-1').notifier).connect();
  return container;
}

Future<void> _pumpMicrotasks() => Future<void>.delayed(Duration.zero);

void main() {
  test('metrics controller loads backfill, appends live samples, keeps visible window and unset gaps', () async {
    final baseMs = DateTime.utc(2026, 11, 29, 12, 0).millisecondsSinceEpoch;
    final monitorRepo = FakeMonitorRepository(
      descriptors: _descriptors,
      backfillSamples: [
        MetricSample(
          unixMs: baseMs - const Duration(minutes: 20).inMilliseconds,
          values: const {'connections.active': 3},
        ),
        MetricSample(
          unixMs: baseMs - const Duration(minutes: 10).inMilliseconds,
          values: const {
            'connections.active': 5,
            'throughput.queries_per_sec': 10,
          },
        ),
        MetricSample(
          unixMs: baseMs,
          values: const {
            'connections.active': 7,
            'throughput.queries_per_sec': null,
          },
        ),
      ],
    );
    final container = await _makeConnectedContainer(monitorRepo);
    const key = (tabId: 'tab-1', connectionId: 'conn-1');
    final sub = container.listen(metricsControllerProvider(key), (_, _) {});
    await _pumpMicrotasks();

    var state = container.read(metricsControllerProvider(key));
    expect(monitorRepo.activeWatches, 1);
    expect(state.samples, hasLength(2), reason: '20m sample trimmed to 15m');
    expect(state.latestValueFor('connections.active'), 7);
    expect(state.latestValueFor('throughput.queries_per_sec'), isNull);

    monitorRepo.emitWatchEvent(
      WatchSampleEvent(
        MetricSample(
          unixMs: baseMs + 2000,
          values: const {
            'connections.active': 9,
            'throughput.queries_per_sec': 42,
          },
        ),
      ),
    );
    await _pumpMicrotasks();
    state = container.read(metricsControllerProvider(key));
    expect(state.samples, hasLength(3));
    expect(state.latestValueFor('connections.active'), 9);
    expect(state.latestValueFor('throughput.queries_per_sec'), 42);

    // Narrow window to 1 minute drops the 10-minute-old sample immediately.
    container
        .read(metricsControllerProvider(key).notifier)
        .setWindow(const Duration(minutes: 1));
    state = container.read(metricsControllerProvider(key));
    expect(state.window, const Duration(minutes: 1));
    expect(state.samples, hasLength(2));

    // Sparkline splits segments around unset (null) values instead of plotting 0.
    final segments = computeSparklineSegments(
      [
        (unixMs: baseMs - 6000, value: 10),
        (unixMs: baseMs - 4000, value: 20),
        (unixMs: baseMs - 2000, value: null),
        (unixMs: baseMs, value: 30),
      ],
      const Size(120, 40),
      unit: MetricUnit.perSecond,
      windowStartMs: baseMs - 6000,
      windowEndMs: baseMs,
    );
    expect(segments, hasLength(2));
    expect(segments[0], hasLength(2));
    expect(segments[1], hasLength(1));

    // Closing the tab (disposing the autoDispose provider) cancels WatchMetrics.
    sub.close();
    await _pumpMicrotasks();
    expect(monitorRepo.activeWatches, 0);
    expect(monitorRepo.cancelledWatches, 1);
  });

  test('metrics controller attaches in-band PERMISSION/UNAVAILABLE errors to affected groups and stops on connection drop', () async {
    final baseMs = DateTime.utc(2026, 11, 29, 12, 0).millisecondsSinceEpoch;
    final monitorRepo = FakeMonitorRepository(
      descriptors: _descriptors,
      backfillSamples: [
        MetricSample(
          unixMs: baseMs,
          values: const {
            'connections.active': 4,
            'throughput.queries_per_sec': 120,
            // replication.lag_seconds unset
          },
        ),
      ],
    );
    final container = await _makeConnectedContainer(monitorRepo);
    const key = (tabId: 'tab-err', connectionId: 'conn-1');
    final sub = container.listen(metricsControllerProvider(key), (_, _) {});
    addTearDown(sub.close);
    await _pumpMicrotasks();

    monitorRepo.emitWatchEvent(
      const WatchErrorEvent(
        MonitorError(
          kind: MonitorErrorKind.permission,
          message: 'Missing pg_read_all_stats',
          hint: 'GRANT pg_read_all_stats TO queravue;',
        ),
      ),
    );
    await _pumpMicrotasks();

    var state = container.read(metricsControllerProvider(key));
    expect(state.globalError, isNull);
    expect(state.groupErrors.keys, [MetricGroup.replication]);
    expect(
      state.groupErrors[MetricGroup.replication]?.hint,
      'GRANT pg_read_all_stats TO queravue;',
    );

    // Disconnecting the session cancels the WatchMetrics stream.
    await container
        .read(connectionSessionProvider('conn-1').notifier)
        .disconnect();
    await _pumpMicrotasks();
    expect(monitorRepo.activeWatches, 0);
    expect(monitorRepo.cancelledWatches, 1);
    state = container.read(metricsControllerProvider(key));
    expect(state.waitingForSession, isTrue);
    expect(state.streaming, isFalse);
  });

  testWidgets(
    'activity controller polls every 2s while visible, toggles idle, and passes confirmed on cancel/terminate',
    (tester) async {
      final monitorRepo = FakeMonitorRepository(
        activities: const [
          ActivityEntry(
            id: '101',
            user: 'app',
            database: 'orders',
            state: 'active',
            query: 'SELECT * FROM orders',
            durationMs: 1200,
            cancellable: true,
          ),
          ActivityEntry(
            id: '102',
            user: 'app',
            database: 'orders',
            state: 'idle',
            query: '',
            durationMs: 50,
            cancellable: true,
          ),
        ],
      );
      final queryRepo = FakeQueryRepository()..capabilities = const {'monitor'};
      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(FakeConnectionsRepository()),
          queryRepositoryProvider.overrideWithValue(queryRepo),
          monitorRepositoryProvider.overrideWithValue(monitorRepo),
        ],
      );

      await container
          .read(connectionSessionProvider('conn-1').notifier)
          .connect();
      await tester.pump();

      const key = (tabId: 'tab-act', connectionId: 'conn-1');
      final sub = container.listen(activityControllerProvider(key), (_, _) {});
      await tester.pump();
      expect(monitorRepo.listActivityCalls, isEmpty);

      final notifier = container.read(activityControllerProvider(key).notifier);
      notifier.setVisible(true);
      await tester.pump();
      expect(monitorRepo.listActivityCalls, hasLength(1));
      expect(
        container
            .read(activityControllerProvider(key))
            .activities
            .map((a) => a.id),
        ['101'],
      );

      await tester.pump(const Duration(seconds: 2));
      expect(monitorRepo.listActivityCalls, hasLength(2));

      await notifier.setIncludeIdle(true);
      await tester.pump();
      expect(monitorRepo.listActivityCalls.last.includeIdle, isTrue);
      expect(
        container
            .read(activityControllerProvider(key))
            .activities
            .map((a) => a.id),
        ['101', '102'],
      );

      // Unconfirmed call reports CONFIRMATION_REQUIRED and leaves activities intact.
      final unconfirmedErr = await notifier.cancelActivity(
        '101',
        terminate: false,
        confirmed: false,
      );
      expect(unconfirmedErr?.needsConfirmation, isTrue);
      expect(monitorRepo.cancelCalls.last.confirmed, isFalse);

      // Confirmed terminate removes the activity and refreshes.
      final confirmedErr = await notifier.cancelActivity(
        '101',
        terminate: true,
        confirmed: true,
      );
      expect(confirmedErr, isNull);
      expect(monitorRepo.cancelCalls.last, (
        sessionId: 'session-1',
        activityId: '101',
        terminate: true,
        confirmed: true,
      ));
      expect(
        container
            .read(activityControllerProvider(key))
            .activities
            .map((a) => a.id),
        ['102'],
      );

      // Hiding stops polling.
      final callsBeforeHide = monitorRepo.listActivityCalls.length;
      notifier.setVisible(false);
      await tester.pump(const Duration(seconds: 6));
      expect(monitorRepo.listActivityCalls.length, callsBeforeHide);

      sub.close();
      container.dispose();
      await tester.pump();
    },
  );

  test('slow queries controller loads sources and queries and forwards sort and limit', () async {
    final monitorRepo = FakeMonitorRepository(
      slowQuerySources: const [
        SlowQuerySource(
          kind: SlowQuerySourceKind.statementSummary,
          name: 'pg_stat_statements',
          available: true,
        ),
      ],
      slowQueries: const [
        SlowQueryEntry(
          fingerprint: 'a',
          text: 'SELECT * FROM a',
          calls: 5,
          totalMs: 500,
          meanMs: 100,
        ),
        SlowQueryEntry(
          fingerprint: 'b',
          text: 'SELECT * FROM b',
          calls: 200,
          totalMs: 400,
          meanMs: 2,
        ),
      ],
    );
    final container = await _makeConnectedContainer(monitorRepo);
    const key = (tabId: 'tab-sq', connectionId: 'conn-1');
    final sub = container.listen(slowQueriesControllerProvider(key), (_, _) {});
    addTearDown(sub.close);
    await _pumpMicrotasks();

    var state = container.read(slowQueriesControllerProvider(key));
    expect(state.sources, hasLength(1));
    expect(state.queries.map((q) => q.fingerprint), ['a', 'b']);

    await container
        .read(slowQueriesControllerProvider(key).notifier)
        .setSort(SlowQuerySort.calls);
    state = container.read(slowQueriesControllerProvider(key));
    expect(state.sort, SlowQuerySort.calls);
    expect(state.queries.map((q) => q.fingerprint), ['b', 'a']);

    await container
        .read(slowQueriesControllerProvider(key).notifier)
        .setLimit(25);
    expect(monitorRepo.slowQueryCalls.last.limit, 25);
  });

  testWidgets(
    'topology controller polls every 5s while visible and highlights changed primary',
    (tester) async {
      const rsBefore = TopologyModel(
        kind: TopologyKind.replicaSet,
        currentMemberId: 'm2',
        readPreference: 'secondaryPreferred',
        groups: [
          TopologyGroup(
            name: 'rs0',
            kind: TopologyGroupKind.replicaSet,
            members: [
              TopologyMember(
                id: 'm1',
                address: 'mongo-1:27017',
                role: TopologyRole.primary,
                state: 'PRIMARY',
              ),
              TopologyMember(
                id: 'm2',
                address: 'mongo-2:27017',
                role: TopologyRole.secondary,
                state: 'SECONDARY',
                lagSeconds: 0.4,
                isCurrent: true,
              ),
            ],
          ),
        ],
      );
      const rsAfterStepDown = TopologyModel(
        kind: TopologyKind.replicaSet,
        currentMemberId: 'm2',
        readPreference: 'secondaryPreferred',
        groups: [
          TopologyGroup(
            name: 'rs0',
            kind: TopologyGroupKind.replicaSet,
            members: [
              TopologyMember(
                id: 'm1',
                address: 'mongo-1:27017',
                role: TopologyRole.secondary,
                state: 'SECONDARY',
                lagSeconds: 0.2,
              ),
              TopologyMember(
                id: 'm2',
                address: 'mongo-2:27017',
                role: TopologyRole.primary,
                state: 'PRIMARY',
                isCurrent: true,
              ),
            ],
          ),
        ],
      );

      final monitorRepo = FakeMonitorRepository()
        ..topologyQueue.addAll([rsBefore, rsAfterStepDown]);
      final queryRepo = FakeQueryRepository()
        ..capabilities = const {'topology'};
      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(FakeConnectionsRepository()),
          queryRepositoryProvider.overrideWithValue(queryRepo),
          monitorRepositoryProvider.overrideWithValue(monitorRepo),
        ],
      );

      await container
          .read(connectionSessionProvider('conn-1').notifier)
          .connect();
      await tester.pump();

      const key = (tabId: 'tab-topo', connectionId: 'conn-1');
      final sub = container.listen(topologyControllerProvider(key), (_, _) {});
      await tester.pump();
      expect(monitorRepo.topologyCalls, isEmpty);

      final notifier = container.read(topologyControllerProvider(key).notifier);
      notifier.setVisible(true);
      await tester.pump();
      expect(monitorRepo.topologyCalls, hasLength(1));
      expect(
        container.read(topologyControllerProvider(key)).changedPrimaryMemberIds,
        isEmpty,
      );

      await tester.pump(const Duration(seconds: 5));
      expect(monitorRepo.topologyCalls, hasLength(2));
      expect(
        container.read(topologyControllerProvider(key)).changedPrimaryMemberIds,
        {'m2'},
      );

      notifier.acknowledgePrimaryChange();
      expect(
        container.read(topologyControllerProvider(key)).changedPrimaryMemberIds,
        isEmpty,
      );

      notifier.setVisible(false);
      await tester.pump(const Duration(seconds: 15));
      expect(monitorRepo.topologyCalls, hasLength(2));

      sub.close();
      container.dispose();
      await tester.pump();
    },
  );

  test('metrics controller restores retained 15m samples when widening from 1m back to 15m', () async {
    final baseMs = DateTime.utc(2026, 11, 29, 12, 0).millisecondsSinceEpoch;
    final monitorRepo = FakeMonitorRepository(
      descriptors: _descriptors,
      backfillSamples: [
        MetricSample(
          unixMs: baseMs - const Duration(minutes: 20).inMilliseconds,
          values: const {'connections.active': 1},
        ),
        MetricSample(
          unixMs: baseMs - const Duration(minutes: 10).inMilliseconds,
          values: const {'connections.active': 5},
        ),
        MetricSample(
          unixMs: baseMs - const Duration(minutes: 3).inMilliseconds,
          values: const {'connections.active': 6},
        ),
        MetricSample(unixMs: baseMs, values: const {'connections.active': 7}),
      ],
    );
    final container = await _makeConnectedContainer(monitorRepo);
    const key = (tabId: 'tab-widen', connectionId: 'conn-1');
    final sub = container.listen(metricsControllerProvider(key), (_, _) {});
    addTearDown(sub.close);
    await _pumpMicrotasks();

    final notifier = container.read(metricsControllerProvider(key).notifier);
    expect(
      container.read(metricsControllerProvider(key)).samples,
      hasLength(3),
    );

    notifier.setWindow(const Duration(minutes: 1));
    expect(
      container.read(metricsControllerProvider(key)).samples,
      hasLength(1),
    );

    notifier.setWindow(const Duration(minutes: 5));
    expect(
      container.read(metricsControllerProvider(key)).samples,
      hasLength(2),
    );

    notifier.setWindow(const Duration(minutes: 15));
    final restored = container.read(metricsControllerProvider(key)).samples;
    expect(restored, hasLength(3));
    expect(restored.first.values['connections.active'], 5);
  });

  test(
    'slow queries controller ignores stale responses arriving out of order',
    () async {
      final slowTotalGate = Completer<MonitorResult<List<SlowQueryEntry>>>();
      final fastCallsGate = Completer<MonitorResult<List<SlowQueryEntry>>>();
      var callIndex = 0;

      final monitorRepo = FakeMonitorRepository(
        slowQuerySources: const [],
        onListSlowQueries: (call) {
          callIndex++;
          if (callIndex == 1) return slowTotalGate.future;
          return fastCallsGate.future;
        },
      );
      final container = await _makeConnectedContainer(monitorRepo);
      const key = (tabId: 'tab-stale', connectionId: 'conn-1');
      final sub = container.listen(
        slowQueriesControllerProvider(key),
        (_, _) {},
      );
      addTearDown(sub.close);
      await _pumpMicrotasks();

      final notifier = container.read(
        slowQueriesControllerProvider(key).notifier,
      );
      final sortFuture = notifier.setSort(SlowQuerySort.calls);

      fastCallsGate.complete(
        const MonitorResult.ok([
          SlowQueryEntry(
            fingerprint: 'calls-winner',
            text: 'SELECT 1',
            calls: 999,
          ),
        ]),
      );
      await sortFuture;
      expect(
        container
            .read(slowQueriesControllerProvider(key))
            .queries
            .map((q) => q.fingerprint),
        ['calls-winner'],
      );

      // Late arrival of the initial totalTime response must be discarded.
      slowTotalGate.complete(
        const MonitorResult.ok([
          SlowQueryEntry(
            fingerprint: 'stale-total',
            text: 'SELECT 2',
            totalMs: 5000,
          ),
        ]),
      );
      await _pumpMicrotasks();

      final state = container.read(slowQueriesControllerProvider(key));
      expect(state.sort, SlowQuerySort.calls);
      expect(state.queries.map((q) => q.fingerprint), ['calls-winner']);
      expect(state.loading, isFalse);
    },
  );

  testWidgets(
    'activity controller preserves partial rows with permission warning and hides unsupported cancel action',
    (tester) async {
      final monitorRepo = FakeMonitorRepository(
        activities: const [
          ActivityEntry(
            id: '55',
            user: 'app',
            state: 'active',
            query: '<insufficient privilege>',
            cancellable: true,
          ),
        ],
        activityError: const MonitorError(
          kind: MonitorErrorKind.permission,
          message: 'Grant pg_read_all_stats',
          hint: 'GRANT pg_read_all_stats TO monitor;',
        ),
        returnPartialActivities: true,
      );
      final queryRepo = FakeQueryRepository()..capabilities = const {'monitor'};
      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(FakeConnectionsRepository()),
          queryRepositoryProvider.overrideWithValue(queryRepo),
          monitorRepositoryProvider.overrideWithValue(monitorRepo),
        ],
      );

      await container
          .read(connectionSessionProvider('conn-1').notifier)
          .connect();
      await tester.pump();

      const key = (tabId: 'tab-partial', connectionId: 'conn-1');
      final sub = container.listen(activityControllerProvider(key), (_, _) {});
      final notifier = container.read(activityControllerProvider(key).notifier);
      notifier.setVisible(true);
      await tester.pump();

      var state = container.read(activityControllerProvider(key));
      expect(state.activities.map((a) => a.id), ['55']);
      expect(state.error?.kind, MonitorErrorKind.permission);

      monitorRepo.cancelError = const MonitorError(
        kind: MonitorErrorKind.unsupported,
        message: 'SQL Server requires session termination',
      );
      await notifier.cancelActivity('55', terminate: false, confirmed: true);
      state = container.read(activityControllerProvider(key));
      expect(state.cancelSupported, isFalse);
      expect(state.terminateSupported, isTrue);
      expect(state.actionError?.kind, MonitorErrorKind.unsupported);

      sub.close();
      container.dispose();
      await tester.pump();
    },
  );
}
