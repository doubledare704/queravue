import 'dart:async';
import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/keyvalue.pb.dart';
import 'package:queravue/features/command_palette/application/palette_items.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/connections/presentation/connection_sidebar.dart';
import 'package:queravue/features/editor/application/editor_layout_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/presentation/workspace.dart';
import 'package:queravue/features/keyvalue/application/key_value_actions.dart';
import 'package:queravue/features/keyvalue/data/key_value_repository.dart';
import 'package:queravue/features/keyvalue/presentation/key_cli.dart';
import 'package:queravue/features/keyvalue/presentation/key_value_workspace.dart';
import 'package:queravue/features/monitor/application/activity_controller.dart';
import 'package:queravue/features/monitor/application/metrics_controller.dart';
import 'package:queravue/features/monitor/application/slow_queries_controller.dart';
import 'package:queravue/features/monitor/application/topology_controller.dart';
import 'package:queravue/features/monitor/data/monitor_repository.dart';
import 'package:queravue/features/monitor/domain/monitor_models.dart';
import 'package:queravue/features/monitor/presentation/activity_view.dart';
import 'package:queravue/features/monitor/presentation/dashboard_view.dart';
import 'package:queravue/features/monitor/presentation/monitor_tab_view.dart';
import 'package:queravue/features/monitor/presentation/slow_queries_view.dart';
import 'package:queravue/features/monitor/presentation/topology_view.dart';
import 'package:queravue/features/explain/data/explain_repository.dart';
import 'package:queravue/features/schema/data/schema_repository.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/shared/panes/pane_sizes.dart';

import '../../support/fake_connections_repository.dart';
import '../../support/fake_monitor_repository.dart';
import '../../support/fake_query_repository.dart';
import '../../support/providers.dart';
import '../explain/fake_explain_repository.dart';

class _FakeKvRepo extends KeyValueRepository {
  _FakeKvRepo() : super(() => throw StateError('unused'));

  @override
  Future<ListKvDatabasesResponse> databases(String session) async =>
      ListKvDatabasesResponse(
        databases: [KvDatabase(index: 0, keyCount: Int64(1))],
      );

  @override
  Stream<ScanKeysResponse> scan(ScanKeysRequest request) => Stream.value(
    ScanKeysResponse(
      keys: [KeySummary(key: utf8.encode('session:1'))],
      scanned: Int64(1),
      done: true,
    ),
  );
}

class _EmptySchemaRepository implements SchemaRepository {
  @override
  Future<List<String>> listDatabases(
    String sessionId, {
    bool refresh = false,
  }) async => const [];

  @override
  Future<List<String>> listSchemas(
    String sessionId, {
    String? database,
    bool refresh = false,
  }) async => const [];

  @override
  Future<List<SchemaObject>> listObjects(
    String sessionId, {
    String? database,
    required String schema,
    bool refresh = false,
  }) async => const [];

  @override
  Future<TableDetails> getTableDetails(
    String sessionId,
    TableRef tableRef, {
    bool refresh = false,
  }) => throw UnimplementedError();

  @override
  Future<void> refreshSchema(String sessionId, [TableRef? tableRef]) async {}
}

const _monitoredEngine = EngineSpec(
  id: 'db-engine',
  displayName: 'Monitored DB',
  capabilities: {'connect', 'execute', 'monitor', 'slow_queries', 'topology'},
  fields: [],
);

const _nonMonitoredEngine = EngineSpec(
  id: 'plain-engine',
  displayName: 'Plain DB',
  capabilities: {'connect', 'execute'},
  fields: [],
);

const _profile = ConnectionProfile(
  id: 'c1',
  name: 'Primary Cluster',
  engineId: 'db-engine',
);

const _prodProfile = ConnectionProfile(
  id: 'c-prod',
  name: 'Prod Cluster',
  engineId: 'db-engine',
  production: true,
);

const _plainProfile = ConnectionProfile(
  id: 'c-plain',
  name: 'Local File',
  engineId: 'plain-engine',
);

void main() {
  testWidgets('gates tabs on monitor, slow_queries and topology capabilities', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final cases =
        <({Set<String> caps, List<String> present, List<String> absent})>[
          (
            caps: const {'connect', 'execute', 'monitor'},
            present: ['monitor-section-dashboard', 'monitor-section-activity'],
            absent: ['monitor-section-slowQueries', 'monitor-section-topology'],
          ),
          (
            caps: const {'connect', 'execute', 'slow_queries'},
            present: ['monitor-section-slowQueries'],
            absent: [
              'monitor-section-dashboard',
              'monitor-section-activity',
              'monitor-section-topology',
            ],
          ),
          (
            caps: const {'connect', 'execute', 'topology'},
            present: ['monitor-section-topology'],
            absent: [
              'monitor-section-dashboard',
              'monitor-section-activity',
              'monitor-section-slowQueries',
            ],
          ),
        ];

    for (final c in cases) {
      final monitorRepo = FakeMonitorRepository(
        descriptors: const [
          MetricDescriptor(
            key: 'connections.active',
            label: 'Active connections',
            unit: MetricUnit.count,
            kind: MetricKind.gauge,
            group: MetricGroup.connections,
          ),
        ],
      );
      final queryRepo = FakeQueryRepository()..capabilities = c.caps;
      final connRepo = FakeConnectionsRepository(initial: [_profile])
        ..engines = [
          EngineSpec(
            id: 'db-engine',
            displayName: 'DB',
            capabilities: c.caps,
            fields: const [],
          ),
        ];

      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(connRepo),
          queryRepositoryProvider.overrideWithValue(queryRepo),
          monitorRepositoryProvider.overrideWithValue(monitorRepo),
        ],
      );
      addTearDown(container.dispose);
      await container.read(connectionSessionProvider('c1').notifier).connect();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: MonitorTabView(
                tab: EditorTab(
                  id: 'm1',
                  connectionId: 'c1',
                  title: 'Monitor',
                  kind: TabKind.monitor,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      for (final key in c.present) {
        expect(find.byKey(Key(key)), findsOneWidget);
      }
      for (final key in c.absent) {
        expect(find.byKey(Key(key)), findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'sidebar context menu opens Monitor tab only when capable, and closing tab cancels WatchMetrics stream',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final monitorRepo = FakeMonitorRepository(
        descriptors: const [
          MetricDescriptor(
            key: 'connections.active',
            label: 'Active connections',
            unit: MetricUnit.count,
            kind: MetricKind.gauge,
            group: MetricGroup.connections,
          ),
        ],
      );
      final queryRepo = FakeQueryRepository()
        ..capabilities = const {'connect', 'execute', 'monitor'};
      final connRepo = FakeConnectionsRepository(
        initial: [_profile, _plainProfile],
      )..engines = [_monitoredEngine, _nonMonitoredEngine];

      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(connRepo),
          queryRepositoryProvider.overrideWithValue(queryRepo),
          monitorRepositoryProvider.overrideWithValue(monitorRepo),
          schemaRepositoryProvider.overrideWithValue(_EmptySchemaRepository()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: Row(
                children: [
                  SizedBox(width: 260, child: ConnectionSidebar()),
                  Expanded(child: Workspace()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Plain engine does not show "Monitor server".
      await tester.tap(find.byKey(const Key('connection-menu-c-plain')));
      await tester.pumpAndSettle();
      expect(find.text('Monitor server'), findsNothing);
      await tester.tapAt(const Offset(500, 500));
      await tester.pumpAndSettle();

      // Monitored engine shows "Monitor server" and opens Monitor tab + starts stream.
      await tester.tap(find.byKey(const Key('connection-menu-c1')));
      await tester.pumpAndSettle();
      expect(find.text('Monitor server'), findsOneWidget);
      await tester.tap(find.text('Monitor server'));
      await tester.pumpAndSettle();

      final tabs = container.read(editorTabsProvider).tabsFor('c1');
      expect(tabs.map((t) => t.kind), [TabKind.monitor]);
      expect(monitorRepo.activeWatches, 1);

      // Closing the tab cancels the WatchMetrics stream.
      await tester.tap(find.byKey(Key('close-${tabs.single.id}')));
      await tester.pumpAndSettle();
      expect(container.read(editorTabsProvider).tabsFor('c1'), isEmpty);
      expect(monitorRepo.activeWatches, 0);
      expect(monitorRepo.cancelledWatches, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('command palette action opens Monitor tab', (tester) async {
    final monitorRepo = FakeMonitorRepository();
    final queryRepo = FakeQueryRepository()
      ..capabilities = const {'connect', 'execute', 'monitor'};
    final connRepo = FakeConnectionsRepository(initial: [_profile])
      ..engines = [_monitoredEngine];

    final container = ProviderContainer(
      overrides: [
        ...fakeCoreOverrides(connRepo),
        queryRepositoryProvider.overrideWithValue(queryRepo),
        monitorRepositoryProvider.overrideWithValue(monitorRepo),
      ],
    );
    addTearDown(container.dispose);
    container.read(selectedConnectionProvider.notifier).select('c1');
    await container.read(connectionsControllerProvider.future);
    await container.read(enginesProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: TextButton(
                onPressed: () {
                  final items = ref.read(paletteItemsProvider);
                  final open = items.firstWhere((i) => i.id == 'monitor.open');
                  unawaited(open.run(context, ref));
                },
                child: const Text('run-palette-action'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('run-palette-action'));
    await tester.pumpAndSettle();

    final tabs = container.read(editorTabsProvider).tabsFor('c1');
    expect(tabs.single.kind, TabKind.monitor);
  });

  testWidgets(
    'dashboard formats metric units, renders unset dash, and displays group error banner hint',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 750));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = MetricsState(
        streaming: true,
        descriptors: const [
          MetricDescriptor(
            key: 'connections.active',
            label: 'Active connections',
            unit: MetricUnit.count,
            kind: MetricKind.gauge,
            group: MetricGroup.connections,
          ),
          MetricDescriptor(
            key: 'throughput.ops_per_sec',
            label: 'Ops / sec',
            unit: MetricUnit.perSecond,
            kind: MetricKind.counter,
            group: MetricGroup.throughput,
          ),
          MetricDescriptor(
            key: 'cache.hit_ratio',
            label: 'Cache hit ratio',
            unit: MetricUnit.percent,
            kind: MetricKind.gauge,
            group: MetricGroup.cache,
          ),
          MetricDescriptor(
            key: 'memory.used_bytes',
            label: 'Memory used',
            unit: MetricUnit.bytes,
            kind: MetricKind.gauge,
            group: MetricGroup.memory,
          ),
          MetricDescriptor(
            key: 'replication.lag_seconds',
            label: 'Replication lag',
            unit: MetricUnit.seconds,
            kind: MetricKind.gauge,
            group: MetricGroup.replication,
          ),
        ],
        samples: [
          MetricSample(
            unixMs: 1000,
            values: const {
              'connections.active': 18,
              'throughput.ops_per_sec': 1250,
              'cache.hit_ratio': 0.985,
              'memory.used_bytes': 268435456,
            },
          ),
        ],
        groupErrors: const {
          MetricGroup.replication: MonitorError(
            kind: MonitorErrorKind.permission,
            message: 'Missing replication stats permission',
            hint: 'GRANT pg_read_all_stats TO monitor_user;',
          ),
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MonitorDashboardView(
              state: state,
              onWindowChanged: (_) {},
              onRetry: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('18'), findsOneWidget);
      expect(find.text('1.3k/s'), findsOneWidget);
      expect(find.text('98.5%'), findsOneWidget);
      expect(find.text('256.0 MB'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(
        find.byKey(const Key('monitor-group-error-replication')),
        findsOneWidget,
      );
      expect(
        find.text('GRANT pg_read_all_stats TO monitor_user;'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'activity table confirms before cancel and terminate and passes confirmed=true',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final calls = <({String id, bool terminate, bool confirmed})>[];
      var includeIdle = false;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: ActivityView(
                state: ActivityState(
                  includeIdle: includeIdle,
                  activities: const [
                    ActivityEntry(
                      id: '4242',
                      user: 'app',
                      database: 'shop',
                      state: 'active',
                      durationMs: 2500,
                      query: 'SELECT count(*) FROM orders',
                      cancellable: true,
                    ),
                  ],
                ),
                onToggleIncludeIdle: (v) => setState(() => includeIdle = v),
                onRefresh: () {},
                onDismissActionError: () {},
                onCancelActivity:
                    (id, {required terminate, required confirmed}) async {
                      calls.add((
                        id: id,
                        terminate: terminate,
                        confirmed: confirmed,
                      ));
                      return null;
                    },
              ),
            ),
          ),
        ),
      );

      // Tapping Cancel then "Keep running" does not call callback.
      await tester.tap(find.byKey(const Key('activity-cancel-4242')));
      await tester.pumpAndSettle();
      expect(find.text('Cancel query 4242?'), findsOneWidget);
      await tester.tap(find.text('Keep running'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);

      // Confirming Cancel passes terminate: false, confirmed: true.
      await tester.tap(find.byKey(const Key('activity-cancel-4242')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cancel-activity')));
      await tester.pumpAndSettle();
      expect(calls.last, (id: '4242', terminate: false, confirmed: true));

      // Confirming Terminate passes terminate: true, confirmed: true.
      await tester.tap(find.byKey(const Key('activity-terminate-4242')));
      await tester.pumpAndSettle();
      expect(find.text('Terminate session 4242?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-cancel-activity')));
      await tester.pumpAndSettle();
      expect(calls.last, (id: '4242', terminate: true, confirmed: true));
    },
  );

  testWidgets(
    'slow queries shows enable command only when not production and Explain opens editor through callback',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const sources = [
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
      ];
      const queries = [
        SlowQueryEntry(
          fingerprint: 'fp1',
          text: r'SELECT * FROM orders WHERE status = $1',
          sample: "SELECT * FROM orders WHERE status = 'pending'",
          calls: 120,
          totalMs: 4200,
          meanMs: 35,
          maxMs: 410,
          rows: 12000,
          database: 'shop',
          source: SlowQuerySourceKind.statementSummary,
        ),
      ];

      // Non-production shows enable command block.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SlowQueriesView(
              state: const SlowQueriesState(sources: sources, queries: queries),
              isProduction: false,
              canOpenSqlEditor: true,
              onSortChanged: (_) {},
              onLimitChanged: (_) {},
              onRefresh: () {},
              onExplain: (_) {},
              onOpenEnableCommand: (_) {},
            ),
          ),
        ),
      );
      expect(
        find.byKey(const Key('slow-query-enable-command-pg_stat_statements')),
        findsOneWidget,
      );
      expect(
        find.text('CREATE EXTENSION IF NOT EXISTS pg_stat_statements;'),
        findsOneWidget,
      );

      // Production connection keeps hint text but hides the enable command block.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SlowQueriesView(
              state: const SlowQueriesState(sources: sources, queries: queries),
              isProduction: true,
              canOpenSqlEditor: true,
              onSortChanged: (_) {},
              onLimitChanged: (_) {},
              onRefresh: () {},
              onExplain: (_) {},
            ),
          ),
        ),
      );
      expect(
        find.byKey(const Key('slow-query-enable-command-pg_stat_statements')),
        findsNothing,
      );
      expect(find.text('Production connection'), findsOneWidget);
      expect(
        find.text('CREATE EXTENSION IF NOT EXISTS pg_stat_statements;'),
        findsOneWidget,
      );

      // Explain inside MonitorTabView opens a Query tab populated with the statement via explainSlowQueryProvider.
      final monitorRepo = FakeMonitorRepository(
        slowQuerySources: sources,
        slowQueries: queries,
      );
      final queryRepo = FakeQueryRepository()
        ..capabilities = const {'connect', 'execute', 'slow_queries'};
      final connRepo = FakeConnectionsRepository(initial: [_prodProfile])
        ..engines = [_monitoredEngine];

      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(connRepo),
          queryRepositoryProvider.overrideWithValue(queryRepo),
          monitorRepositoryProvider.overrideWithValue(monitorRepo),
          schemaRepositoryProvider.overrideWithValue(_EmptySchemaRepository()),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(connectionSessionProvider('c-prod').notifier)
          .connect();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: MonitorTabView(
                tab: EditorTab(
                  id: 'm-prod',
                  connectionId: 'c-prod',
                  title: 'Monitor',
                  kind: TabKind.monitor,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('slow-query-explain-0')));
      await tester.pumpAndSettle();

      final queryTab = container
          .read(editorTabsProvider)
          .tabsFor('c-prod')
          .where((t) => t.isQuery)
          .single;
      expect(
        queryTab.controller.text,
        "SELECT * FROM orders WHERE status = 'pending'",
      );
    },
  );

  testWidgets(
    'Explain on a slow-query row opens a plan tab when the connection can explain',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final explainRepo = FakeExplainRepository();
      final connRepo = FakeConnectionsRepository(initial: [_prodProfile])
        ..engines = [_monitoredEngine];
      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(connRepo),
          queryRepositoryProvider.overrideWithValue(
            FakeQueryRepository()
              ..capabilities = const {
                'connect',
                'execute',
                'slow_queries',
                'explain',
              },
          ),
          monitorRepositoryProvider.overrideWithValue(
            FakeMonitorRepository(
              slowQuerySources: const [
                SlowQuerySource(
                  kind: SlowQuerySourceKind.statementSummary,
                  name: 'pg_stat_statements',
                  available: true,
                ),
              ],
              slowQueries: const [
                SlowQueryEntry(
                  fingerprint: 'fp1',
                  text: r'SELECT * FROM orders WHERE status = $1',
                  sample: "SELECT * FROM orders WHERE status = 'pending'",
                  database: 'shop',
                  source: SlowQuerySourceKind.statementSummary,
                ),
              ],
            ),
          ),
          explainRepositoryProvider.overrideWithValue(explainRepo),
          schemaRepositoryProvider.overrideWithValue(_EmptySchemaRepository()),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(connectionSessionProvider('c-prod').notifier)
          .connect();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: MonitorTabView(
                tab: EditorTab(
                  id: 'm-prod',
                  connectionId: 'c-prod',
                  title: 'Monitor',
                  kind: TabKind.monitor,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('slow-query-explain-0')));
      await tester.pumpAndSettle();

      final tabs = container.read(editorTabsProvider).tabsFor('c-prod');
      expect(tabs.where((t) => t.isPlan), hasLength(1));
      expect(tabs.where((t) => t.isQuery), isEmpty);
      expect(
        explainRepo.requests.single.target.sql.text,
        "SELECT * FROM orders WHERE status = 'pending'",
      );
      expect(explainRepo.requests.single.target.sql.database, 'shop');
    },
  );

  testWidgets(
    'topology view displays read preference, current member, lag and primary change',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TopologyView(
              state: const TopologyState(
                changedPrimaryMemberIds: {'m2'},
                topology: TopologyModel(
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
                          lagSeconds: 1.5,
                        ),
                        TopologyMember(
                          id: 'm2',
                          address: 'mongo-2:27017',
                          role: TopologyRole.primary,
                          state: 'PRIMARY',
                          lagSeconds: 0,
                          isCurrent: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              onRefresh: () {},
              onAcknowledgePrimaryChange: () {},
            ),
          ),
        ),
      );

      expect(find.text('Read preference: secondaryPreferred'), findsOneWidget);
      expect(find.byKey(const Key('topology-current-m2')), findsOneWidget);
      expect(
        find.byKey(const Key('topology-primary-changed-m2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('topology-primary-changed-banner')),
        findsOneWidget,
      );
      expect(find.text('Lag: 1.5 s'), findsOneWidget);
    },
  );

  testWidgets(
    'Redis connection keeps KeyValueWorkspace reachable with Monitor open and preserves WatchMetrics',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const kvProfile = ConnectionProfile(
        id: 'kv1',
        name: 'Local Redis',
        engineId: 'kv-engine',
      );
      const kvEngine = EngineSpec(
        id: 'kv-engine',
        displayName: 'KV',
        capabilities: {'connect', 'key_value_store', 'monitor', 'topology'},
        fields: [],
      );
      final monitorRepo = FakeMonitorRepository(
        descriptors: const [
          MetricDescriptor(
            key: 'connections.active',
            label: 'Active connections',
            unit: MetricUnit.count,
            kind: MetricKind.gauge,
            group: MetricGroup.connections,
          ),
        ],
      );
      final queryRepo = FakeQueryRepository()
        ..capabilities = const {
          'connect',
          'key_value_store',
          'monitor',
          'topology',
        };
      final connRepo = FakeConnectionsRepository(initial: [kvProfile])
        ..engines = [kvEngine];

      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(connRepo),
          queryRepositoryProvider.overrideWithValue(queryRepo),
          monitorRepositoryProvider.overrideWithValue(monitorRepo),
          keyValueRepositoryProvider.overrideWithValue(_FakeKvRepo()),
        ],
      );
      container.read(selectedConnectionProvider.notifier).select('kv1');
      final session = await container
          .read(connectionSessionProvider('kv1').notifier)
          .connect();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: Workspace())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('session'), findsOneWidget);

      final tab = container
          .read(editorTabsProvider.notifier)
          .openMonitor('kv1');
      await tester.pumpAndSettle();
      expect(monitorRepo.activeWatches, 1);
      expect(find.byKey(const Key('kv-workspace-tab')), findsOneWidget);

      // Switch back to Keys & CLI via tab bar; watch remains active.
      await tester.tap(find.byKey(const Key('kv-workspace-tab')));
      await tester.pumpAndSettle();
      expect(find.text('session'), findsOneWidget);
      expect(monitorRepo.activeWatches, 1);

      // Switch back to Monitor tab, then dispatch a KeyValue action.
      await tester.tap(find.byKey(Key('tab-${tab.id}')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('monitor-section-dashboard')),
        findsOneWidget,
      );

      container
          .read(keyValueActionProvider(session!.id).notifier)
          .dispatch(KeyValueAction.cli);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('kv-workspace-tab')), findsOneWidget);

      // Closing Monitor tab stops watch and returns to plain KeyValueWorkspace.
      await tester.tap(find.byKey(Key('close-${tab.id}')));
      await tester.pumpAndSettle();
      expect(monitorRepo.activeWatches, 0);
      expect(monitorRepo.cancelledWatches, 1);
      expect(find.byKey(const Key('kv-workspace-tab')), findsNothing);
      expect(find.byType(KeyValueWorkspace), findsOneWidget);
      expect(find.byType(KeyCli), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'switching selected connection keeps WatchMetrics alive until Monitor tab closes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const secondProfile = ConnectionProfile(
        id: 'c2',
        name: 'Secondary DB',
        engineId: 'db-engine',
      );
      final monitorRepo = FakeMonitorRepository(
        descriptors: const [
          MetricDescriptor(
            key: 'connections.active',
            label: 'Active connections',
            unit: MetricUnit.count,
            kind: MetricKind.gauge,
            group: MetricGroup.connections,
          ),
        ],
      );
      final queryRepo = FakeQueryRepository()
        ..capabilities = const {'connect', 'execute', 'monitor', 'topology'};
      final connRepo = FakeConnectionsRepository(
        initial: [_profile, secondProfile],
      )..engines = [_monitoredEngine];

      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(connRepo),
          queryRepositoryProvider.overrideWithValue(queryRepo),
          monitorRepositoryProvider.overrideWithValue(monitorRepo),
        ],
      );
      await container.read(connectionSessionProvider('c1').notifier).connect();
      await container.read(connectionSessionProvider('c2').notifier).connect();
      container.read(selectedConnectionProvider.notifier).select('c1');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: Workspace())),
        ),
      );
      await tester.pumpAndSettle();

      final tab = container.read(editorTabsProvider.notifier).openMonitor('c1');
      await tester.pumpAndSettle();
      expect(monitorRepo.activeWatches, 1);

      // Switch to c2: WatchMetrics for c1 stays open.
      container.read(selectedConnectionProvider.notifier).select('c2');
      await tester.pumpAndSettle();
      expect(monitorRepo.activeWatches, 1);
      expect(monitorRepo.cancelledWatches, 0);

      // Switch back to c1 and close tab: WatchMetrics cancels.
      container.read(selectedConnectionProvider.notifier).select('c1');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('close-${tab.id}')));
      await tester.pumpAndSettle();
      expect(monitorRepo.activeWatches, 0);
      expect(monitorRepo.cancelledWatches, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ActivityView and SlowQueriesView render without overflow in a 420px split pane',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 520));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActivityView(
              state: const ActivityState(
                cancelSupported: false,
                activities: [
                  ActivityEntry(
                    id: '99',
                    user: 'app',
                    database: 'shop',
                    state: 'active',
                    durationMs: 320,
                    query: 'SELECT * FROM orders',
                    cancellable: true,
                  ),
                ],
              ),
              onToggleIncludeIdle: (_) {},
              onRefresh: () {},
              onCancelActivity: (
                _, {
                required terminate,
                required confirmed,
              }) async => null,
              onDismissActionError: () {},
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('activity-cancel-99')), findsNothing);
      expect(find.byKey(const Key('activity-terminate-99')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SlowQueriesView(
              state: const SlowQueriesState(
                sources: [
                  SlowQuerySource(
                    kind: SlowQuerySourceKind.statementSummary,
                    name: 'pg_stat_statements',
                    available: false,
                    reason: MonitorError(
                      kind: MonitorErrorKind.unavailable,
                      message: 'Extension pg_stat_statements is not installed.',
                      hint:
                          'CREATE EXTENSION IF NOT EXISTS pg_stat_statements;',
                    ),
                  ),
                ],
                queries: [
                  SlowQueryEntry(
                    fingerprint: 'fp1',
                    text: 'SELECT * FROM orders',
                    calls: 12,
                    totalMs: 420,
                    meanMs: 35,
                  ),
                ],
              ),
              isProduction: false,
              canOpenSqlEditor: true,
              onSortChanged: (_) {},
              onLimitChanged: (_) {},
              onRefresh: () {},
              onExplain: (_) {},
              onOpenEnableCommand: (_) {},
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('slow-query-explain-0')), findsOneWidget);
    },
  );

  testWidgets(
    'hidden maximized editor group pauses Activity and Topology polling until restored',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1800, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final monitorRepo = FakeMonitorRepository(
        descriptors: const [
          MetricDescriptor(
            key: 'connections.active',
            label: 'Active connections',
            unit: MetricUnit.count,
            kind: MetricKind.gauge,
            group: MetricGroup.connections,
          ),
        ],
      );
      final queryRepo = FakeQueryRepository()
        ..capabilities = const {'connect', 'execute', 'monitor', 'topology'};
      final connRepo = FakeConnectionsRepository(initial: [_profile])
        ..engines = [_monitoredEngine];

      final container = ProviderContainer(
        overrides: [
          ...fakeCoreOverrides(connRepo),
          queryRepositoryProvider.overrideWithValue(queryRepo),
          monitorRepositoryProvider.overrideWithValue(monitorRepo),
        ],
      );
      await container.read(connectionSessionProvider('c1').notifier).connect();
      container.read(selectedConnectionProvider.notifier).select('c1');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: Workspace())),
        ),
      );
      await tester.pumpAndSettle();

      container.read(editorTabsProvider.notifier).openMonitor('c1');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('monitor-section-activity')));
      await tester.pumpAndSettle();
      final callsVisible = monitorRepo.listActivityCalls.length;
      expect(callsVisible, greaterThanOrEqualTo(1));

      // Open a designer tab, split it into group 1, and maximize group 1 so Monitor is offstage.
      container
          .read(editorTabsProvider.notifier)
          .openDesigner(
            'c1',
            const TableRef(schema: 'public', table: 't'),
            newTable: true,
          );
      await tester.pumpAndSettle();
      container
          .read(editorLayoutProvider.notifier)
          .split('c1', Axis.horizontal);
      await tester.pumpAndSettle();
      container.read(paneSizesProvider.notifier).toggleEditorMaximized();
      await tester.pumpAndSettle();

      final callsBeforeHidden = monitorRepo.listActivityCalls.length;
      await tester.pump(const Duration(seconds: 6));
      expect(monitorRepo.listActivityCalls.length, callsBeforeHidden);

      // Restore split groups: Monitor becomes visible and Activity resumes polling.
      container.read(paneSizesProvider.notifier).toggleEditorMaximized();
      await tester.pumpAndSettle();
      expect(
        monitorRepo.listActivityCalls.length,
        greaterThan(callsBeforeHidden),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pumpAndSettle();
    },
  );
}
