import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/monitor/application/metrics_controller.dart';
import 'package:queravue/features/monitor/application/slow_queries_controller.dart';
import 'package:queravue/features/monitor/application/topology_controller.dart';
import 'package:queravue/features/monitor/domain/monitor_models.dart';
import 'package:queravue/features/monitor/presentation/dashboard_view.dart';
import 'package:queravue/features/monitor/presentation/slow_queries_view.dart';
import 'package:queravue/features/monitor/presentation/topology_view.dart';

import '../../support/builder_golden_comparator.dart';

Widget _surface(Widget child, {double width = 960, double height = 640}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: Scaffold(
        body: RepaintBoundary(
          key: const Key('monitor-golden'),
          child: SizedBox(width: width, height: height, child: child),
        ),
      ),
    );

void _size(WidgetTester tester, {double width = 960, double height = 640}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _expectGolden(WidgetTester tester, String name) => expectLater(
  find.byKey(const Key('monitor-golden')),
  matchesGoldenFile('goldens/$name.png'),
);

void main() {
  testWidgets('dashboard tiles, sparklines and group error banner', (
    tester,
  ) async {
    useBuilderGoldenComparator();
    _size(tester, width: 960, height: 1020);

    final baseMs = DateTime.utc(2026, 11, 29, 12, 0).millisecondsSinceEpoch;
    final samples = <MetricSample>[
      for (var i = 0; i <= 25; i++)
        MetricSample(
          unixMs: baseMs + i * 12000,
          values: {
            'connections.active': 8 + (i % 5) * 2.0,
            'connections.open': 24 + (i % 3) * 3.0,
            'throughput.queries_per_sec': i >= 10 && i <= 12
                ? null
                : 180.0 + i * 18.0,
            'cache.hit_ratio': 0.94 + (i % 4) * 0.012,
            'memory.used_bytes': 420 * 1024 * 1024 + i * 8 * 1024 * 1024.0,
          },
        ),
    ];

    final state = MetricsState(
      streaming: true,
      window: const Duration(minutes: 5),
      descriptors: const [
        MetricDescriptor(
          key: 'connections.active',
          label: 'Active connections',
          unit: MetricUnit.count,
          kind: MetricKind.gauge,
          group: MetricGroup.connections,
        ),
        MetricDescriptor(
          key: 'connections.open',
          label: 'Open connections',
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
          key: 'cache.hit_ratio',
          label: 'Buffer cache hit ratio',
          unit: MetricUnit.percent,
          kind: MetricKind.gauge,
          group: MetricGroup.cache,
        ),
        MetricDescriptor(
          key: 'memory.used_bytes',
          label: 'Resident memory',
          unit: MetricUnit.bytes,
          kind: MetricKind.gauge,
          group: MetricGroup.memory,
        ),
        MetricDescriptor(
          key: 'replication.lag_seconds',
          label: 'Replica replay lag',
          unit: MetricUnit.seconds,
          kind: MetricKind.gauge,
          group: MetricGroup.replication,
        ),
      ],
      samples: samples,
      groupErrors: const {
        MetricGroup.replication: MonitorError(
          kind: MonitorErrorKind.permission,
          message: 'Replication stats require pg_read_all_stats.',
          hint: 'GRANT pg_read_all_stats TO queravue;',
        ),
      },
    );

    await tester.pumpWidget(
      _surface(
        height: 1020,
        MonitorDashboardView(
          state: state,
          onWindowChanged: (_) {},
          onRetry: () {},
        ),
      ),
    );
    await _expectGolden(tester, 'dashboard_tiles_sparklines');
  });

  testWidgets('slow queries table with source banners', (tester) async {
    useBuilderGoldenComparator();
    _size(tester, width: 960, height: 620);

    const state = SlowQueriesState(
      sort: SlowQuerySort.totalTime,
      limit: 50,
      sources: [
        SlowQuerySource(
          kind: SlowQuerySourceKind.statementSummary,
          name: 'pg_stat_statements',
          available: false,
          reason: MonitorError(
            kind: MonitorErrorKind.unavailable,
            message: 'Extension pg_stat_statements is not installed.',
            hint: 'CREATE EXTENSION IF NOT EXISTS pg_stat_statements;',
          ),
        ),
        SlowQuerySource(
          kind: SlowQuerySourceKind.running,
          name: 'pg_stat_activity',
          available: true,
        ),
      ],
      queries: [
        SlowQueryEntry(
          fingerprint: 'q1',
          text: r'SELECT * FROM ledger WHERE account_id = $1 ORDER BY ts DESC',
          sample: 'SELECT * FROM ledger WHERE account_id = 42 ORDER BY ts DESC',
          calls: 1840,
          totalMs: 18420,
          meanMs: 10.0,
          maxMs: 245,
          rows: 92000,
          database: 'billing',
          source: SlowQuerySourceKind.statementSummary,
        ),
        SlowQueryEntry(
          fingerprint: 'q2',
          text: 'SELECT o.id, c.email FROM orders o JOIN customers c ON c.id = o.customer_id',
          calls: 310,
          totalMs: 6820,
          meanMs: 22.0,
          maxMs: 410,
          rows: 15500,
          database: 'shop',
          source: SlowQuerySourceKind.running,
        ),
      ],
    );

    await tester.pumpWidget(
      _surface(
        height: 620,
        SlowQueriesView(
          state: state,
          isProduction: false,
          canOpenSqlEditor: true,
          onSortChanged: (_) {},
          onLimitChanged: (_) {},
          onRefresh: () {},
          onExplain: (_) {},
          onOpenEnableCommand: (_) {},
        ),
      ),
    );
    await _expectGolden(tester, 'slow_queries_table_banners');
  });

  testWidgets('topology replica set with primary change', (tester) async {
    useBuilderGoldenComparator();
    _size(tester, width: 960, height: 600);

    const state = TopologyState(
      changedPrimaryMemberIds: {'rs0-2'},
      topology: TopologyModel(
        kind: TopologyKind.replicaSet,
        currentMemberId: 'rs0-3',
        readPreference: 'secondaryPreferred',
        groups: [
          TopologyGroup(
            name: 'rs0',
            kind: TopologyGroupKind.replicaSet,
            members: [
              TopologyMember(
                id: 'rs0-1',
                address: 'mongo-1.local:27017',
                role: TopologyRole.secondary,
                state: 'SECONDARY',
                healthy: true,
                lagSeconds: 0.3,
                syncSource: 'mongo-2.local:27017',
                priority: 1,
                votes: 1,
                version: '8.0.4',
                uptimeSeconds: 86400 * 3 + 7200,
              ),
              TopologyMember(
                id: 'rs0-2',
                address: 'mongo-2.local:27017',
                role: TopologyRole.primary,
                state: 'PRIMARY',
                healthy: true,
                lagSeconds: 0,
                priority: 2,
                votes: 1,
                version: '8.0.4',
                uptimeSeconds: 86400 * 3 + 7200,
              ),
              TopologyMember(
                id: 'rs0-3',
                address: 'mongo-3.local:27017',
                role: TopologyRole.hidden,
                state: 'SECONDARY',
                healthy: true,
                lagSeconds: 5.2,
                syncSource: 'mongo-2.local:27017',
                priority: 0,
                votes: 0,
                version: '8.0.4',
                uptimeSeconds: 86400 * 2,
                isCurrent: true,
              ),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      _surface(
        height: 600,
        TopologyView(
          state: state,
          onRefresh: () {},
          onAcknowledgePrimaryChange: () {},
        ),
      ),
    );
    await _expectGolden(tester, 'topology_replica_set');
  });

  testWidgets('topology sharded cluster', (tester) async {
    useBuilderGoldenComparator();
    _size(tester, width: 960, height: 760);

    const state = TopologyState(
      topology: TopologyModel(
        kind: TopologyKind.sharded,
        currentMemberId: 'mongos-1',
        readPreference: 'primaryPreferred',
        details: [
          MonitorStat(key: 'balancer', label: 'Balancer', value: 'enabled'),
        ],
        groups: [
          TopologyGroup(
            name: 'mongos',
            kind: TopologyGroupKind.routers,
            members: [
              TopologyMember(
                id: 'mongos-1',
                address: 'mongos-1.local:27017',
                role: TopologyRole.router,
                state: 'UP',
                healthy: true,
                version: '8.0.4',
                isCurrent: true,
              ),
            ],
          ),
          TopologyGroup(
            name: 'cfg',
            kind: TopologyGroupKind.config,
            members: [
              TopologyMember(
                id: 'cfg-1',
                address: 'cfg-1.local:27019',
                role: TopologyRole.config,
                state: 'PRIMARY',
                healthy: true,
                lagSeconds: 0,
              ),
            ],
          ),
          TopologyGroup(
            name: 'shard-a',
            kind: TopologyGroupKind.shard,
            details: [MonitorStat(key: 'chunks', label: 'Chunks', value: '64')],
            members: [
              TopologyMember(
                id: 'shard-a-1',
                address: 'shard-a-1.local:27018',
                role: TopologyRole.primary,
                state: 'PRIMARY',
                healthy: true,
                lagSeconds: 0,
              ),
            ],
          ),
          TopologyGroup(
            name: 'shard-b',
            kind: TopologyGroupKind.shard,
            details: [MonitorStat(key: 'chunks', label: 'Chunks', value: '62')],
            members: [
              TopologyMember(
                id: 'shard-b-1',
                address: 'shard-b-1.local:27018',
                role: TopologyRole.primary,
                state: 'PRIMARY',
                healthy: true,
                lagSeconds: 0,
              ),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      _surface(
        height: 760,
        TopologyView(
          state: state,
          onRefresh: () {},
          onAcknowledgePrimaryChange: () {},
        ),
      ),
    );
    await _expectGolden(tester, 'topology_sharded');
  });
}
