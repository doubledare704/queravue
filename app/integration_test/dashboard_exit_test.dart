// Iteration 17 exit test: make test-e2e-dashboard (real app, real core,
// docker PostgreSQL). See docs/dashboards.md and docs/plans/iteration-17.md.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_providers.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/cancellation.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/dashboard/application/dashboard_controller.dart';
import 'package:queravue/features/dashboard/application/dashboard_tab_opener.dart';
import 'package:queravue/features/dashboard/application/refresh_scheduler.dart';
import 'package:queravue/features/dashboard/data/dashboard_repository.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/dashboard/presentation/charts/chart_values.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/application/layout_persistence.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/workspace/application/tab_files.dart';
import 'package:queravue/features/workspace/data/workspace_repository.dart';
import 'package:queravue/features/workspace/domain/workspace_models.dart';

String _env(String k, String d) => Platform.environment[k] ?? d;

const _table = 'qv_dash_orders';
const _base = 'e2e dash pg';
const _interval = Duration(seconds: 5);
const _dashPath = 'dash-e2e/orders.qvdash.json';

const _savedQueries = {
  'orders-kpi': 'select count(*) as orders from $_table',
  'revenue-line':
      'select created_at as at, sum(amount) over (order by created_at) as revenue from $_table order by created_at',
  'region-bar':
      'select region, sum(amount) as amount from $_table group by region order by region',
  'region-pie':
      'select region, count(*) as orders from $_table group by region order by region',
  'region-table':
      'select region, count(*) as orders, sum(amount) as amount from $_table group by region order by region',
};

final _charts = <String, TileChartSpec>{
  'orders-kpi': KpiChartSpec(valueColumn: 'orders', showDelta: true),
  'revenue-line': LineChartSpec(xColumn: 'at', yColumns: ['revenue']),
  'region-bar': BarChartSpec(
    categoryColumn: 'region',
    valueColumns: ['amount'],
  ),
  'region-pie': const PieChartSpec(
    labelColumn: 'region',
    valueColumn: 'orders',
  ),
  'region-table': TableChartSpec.withColumns(['region', 'orders', 'amount']),
};

/// Counts the app's `RunTile` calls per tile and the most that ran at once.
class _CountingRepository implements DashboardRepository {
  _CountingRepository(this.inner);

  final DashboardRepository inner;
  final runsByTile = <String, List<DateTime>>{};
  final _inFlight = <String, int>{};
  var maxInFlightPerTile = 0;

  int get runs => runsByTile.values.fold(0, (sum, r) => sum + r.length);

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
    (runsByTile[tileId] ??= []).add(DateTime.now());
    final running = _inFlight[tileId] = (_inFlight[tileId] ?? 0) + 1;
    if (running > maxInFlightPerTile) maxInFlightPerTile = running;
    try {
      return await inner.runTile(
        sessionId: sessionId,
        rootId: rootId,
        source: source,
        limitRows: limitRows,
        timeoutMs: timeoutMs,
        tileId: tileId,
        cancel: cancel,
      );
    } finally {
      _inFlight[tileId] = _inFlight[tileId]! - 1;
    }
  }

  @override
  Future<LoadedDashboard> loadDashboard(String rootId, String path) =>
      inner.loadDashboard(rootId, path);

  @override
  Future<SavedDashboard> saveDashboard({
    required String rootId,
    required String path,
    required Dashboard dashboard,
    String expectedHash = '',
    bool force = false,
  }) => inner.saveDashboard(
    rootId: rootId,
    path: path,
    dashboard: dashboard,
    expectedHash: expectedHash,
    force: force,
  );

  @override
  Future<List<StarterInfo>> listStarters() => inner.listStarters();

  @override
  Future<CreatedStarter> createFromStarter({
    required String starterId,
    required String connectionId,
    required String rootId,
    String folder = '',
  }) => inner.createFromStarter(
    starterId: starterId,
    connectionId: connectionId,
    rootId: rootId,
    folder: folder,
  );
}

class _App {
  _App(this.container, this.counting) {
    // Refresh pauses while the window is not frontmost (covered by the
    // scheduler's unit tests); a test window behind other apps must still
    // refresh, so the focus flag is held on.
    _focus = Timer.periodic(const Duration(milliseconds: 200), (_) {
      for (final tab in openDashboardTabs(container.read)) {
        container
            .read(refreshSchedulerProvider(tab.id).notifier)
            .scheduler
            .setWindowFocused(true);
      }
    });
  }

  final ProviderContainer container;
  final _CountingRepository counting;
  late final Timer _focus;

  void dispose() {
    _focus.cancel();
    container.dispose();
  }
}

Future<void> _pumpFor(WidgetTester tester, Duration d) async {
  final end = DateTime.now().add(d);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<Duration> _pumpUntil(
  WidgetTester tester,
  String what,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final start = DateTime.now();
  while (DateTime.now().difference(start) < timeout) {
    await tester.pump(const Duration(milliseconds: 100));
    if (done()) return DateTime.now().difference(start);
  }
  fail('timed out after ${timeout.inSeconds} s waiting for $what');
}

Future<_App> _startApp(WidgetTester tester) async {
  late _CountingRepository counting;
  final container = ProviderContainer(
    overrides: [
      dashboardRepositoryProvider.overrideWith((ref) {
        final supervisor = ref.watch(coreSupervisorProvider);
        return counting = _CountingRepository(
          GrpcDashboardRepository(() => supervisor.connection),
        );
      }),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const QueravueApp()),
  );
  await _pumpUntil(
    tester,
    'core connected',
    () => container.read(coreStatusProvider) is CoreConnected,
    timeout: const Duration(seconds: 60),
  );
  await tester.runAsync(
    () => container.read(connectionsControllerProvider.future),
  );
  container.read(dashboardRepositoryProvider);
  return _App(container, counting);
}

Future<void> _stopApp(WidgetTester tester, _App app) async {
  await tester.pumpWidget(const SizedBox());
  app.dispose();
  await _pumpFor(tester, const Duration(seconds: 1));
}

Future<bool> _reachable(String host, int port) async {
  try {
    (await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 2),
    )).destroy();
    return true;
  } on Object {
    return false;
  }
}

RefreshSchedulerState _refresh(_App app, String tabId) =>
    app.container.read(refreshSchedulerProvider(tabId));

/// The tile's screen-reader summary (title, latest, min, max), without the
/// edit-mode handle labels.
String _summary(WidgetTester tester, String tileId) => find
    .descendant(
      of: find.byKey(Key('grid-tile-$tileId')),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.label ?? '').isNotEmpty,
      ),
    )
    .evaluate()
    .map((e) => (e.widget as Semantics).properties.label!)
    .where((label) => label.contains('latest'))
    .join(' | ');

bool _allHaveData(_App app, String tabId, Iterable<String> tileIds) =>
    tileIds.every((id) {
      final s = _refresh(app, tabId).stateFor(id);
      return s.hasData && !s.isRunning;
    });

DashboardTile _tile(
  String id,
  TileChartSpec chart,
  TileQuery query,
  TileLayout layout, {
  String connection = _base,
}) => DashboardTile(
  id: id,
  title: id,
  source: TileSource(connection: connection, query: query),
  chart: chart,
  layout: layout,
);

Opened _opened(OpenOutcome? outcome) => switch (outcome) {
  final Opened o => o,
  final OpenFailed f => fail('open failed: ${f.message}'),
  _ => fail('open returned $outcome'),
};

bool _anyDialog() =>
    find.byType(Dialog).evaluate().isNotEmpty ||
    find.byType(AlertDialog).evaluate().isNotEmpty;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'five-tile dashboard: refresh, restart, production guard, refresh rules',
    timeout: const Timeout(Duration(minutes: 8)),
    (tester) async {
      final host = _env('PG_HOST', '127.0.0.1');
      final port = _env('PG_PORT', '5432');
      if (!(await tester.runAsync(() => _reachable(host, int.parse(port))))!) {
        markTestSkipped('PostgreSQL is not reachable at $host:$port');
        return;
      }
      final workspaceDir = Platform.environment['QUERAVUE_WORKSPACE'];
      expect(
        workspaceDir,
        isNotNull,
        reason: 'run through `make test-e2e-dashboard`',
      );
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var app = await _startApp(tester);
      final connections = app.container.read(connectionsRepositoryProvider);
      Future<ConnectionProfile> create(
        String name, {
        bool production = false,
      }) async => (await tester.runAsync(
        () => connections.create(
          ConnectionProfile(
            name: name,
            engineId: 'postgres',
            production: production,
            params: {
              'host': host,
              'port': port,
              'database': _env('PG_DB', 'queravue'),
              'user': _env('PG_USER', 'queravue'),
              'sslmode': 'disable',
            },
          ),
          password: _env('PG_PASSWORD', 'queravue'),
        ),
      ))!;
      final base = await create(_base);
      final side = await create('e2e dash side');
      final prod = await create('e2e dash prod', production: true);
      addTearDown(() async {
        for (final c in [base, side, prod]) {
          try {
            await connections.delete(c.id);
          } on Object catch (_) {}
        }
      });
      await tester.runAsync(
        () =>
            app.container.read(connectionsControllerProvider.notifier).reload(),
      );
      app.container.read(selectedConnectionProvider.notifier).select(base.id);
      await tester.pump();

      Future<String> sideSession(_App app) async => (await tester.runAsync(
        () => app.container
            .read(connectionSessionProvider(side.id).notifier)
            .connect(),
      ))!.id;
      var sideId = await sideSession(app);

      Future<void> exec(String sql) async {
        final events = await tester.runAsync(
          () => app.container
              .read(queryRepositoryProvider)
              .execute(ExecuteRequest(sessionId: sideId, text: sql))
              .toList(),
        );
        expect(
          events!.whereType<ErrorEvent>().firstOrNull,
          isNull,
          reason: sql,
        );
      }

      Future<double> scalar(String sql) async {
        final data = (await tester.runAsync(
          () => app.counting.inner.runTile(
            sessionId: sideId,
            rootId: '',
            source: TileSource(
              connection: side.name,
              query: InlineQuerySource(sql),
            ),
          ),
        ))!;
        return chartNumber(chartCellAt(data.rows.single, 0))!;
      }

      await exec('drop table if exists $_table');
      await exec(
        'create table $_table (id serial primary key, region text not null, '
        'amount int not null, created_at timestamptz not null)',
      );
      Future<void> insertOrders(int from, int count) => exec(
        'insert into $_table (region, amount, created_at) '
        "select (array['north','south','east'])[1 + g % 3], 10 + g, "
        "timestamptz '2026-12-01 00:00:00+00' + g * interval '1 hour' "
        'from generate_series($from, ${from + count - 1}) g',
      );
      await insertOrders(1, 12);
      addTearDown(() async {
        try {
          await app.container
              .read(queryRepositoryProvider)
              .execute(
                ExecuteRequest(
                  sessionId: sideId,
                  text: 'drop table if exists $_table',
                ),
              )
              .toList();
        } on Object catch (_) {}
      });

      final root = (await tester.runAsync(
        () => app.container.read(workspaceRepositoryProvider).roots(),
      ))!.first;
      expect(root.path, workspaceDir);
      Directory('$workspaceDir/dash-e2e').createSync(recursive: true);
      for (final e in _savedQueries.entries) {
        File('$workspaceDir/dash-e2e/${e.key}.sql').writeAsStringSync(
          '-- title: ${e.key}\n-- connection: $_base\n\n${e.value}\n',
        );
      }

      // ---- build and save the dashboard ----
      final created = await tester.runAsync(
        () => createEmptyDashboard(
          app.container.read,
          rootId: root.id,
          path: _dashPath,
        ),
      );
      expect(created, isA<Opened>());
      final tabId = _opened(created).tabId;
      final controller = app.container.read(
        dashboardControllerProvider(tabId).notifier,
      );
      final layouts = {
        'orders-kpi': const TileLayout(x: 0, y: 0, w: 3, h: 2),
        'revenue-line': const TileLayout(x: 3, y: 0, w: 9, h: 3),
        'region-bar': const TileLayout(x: 0, y: 3, w: 4, h: 3),
        'region-pie': const TileLayout(x: 4, y: 3, w: 4, h: 3),
        'region-table': const TileLayout(x: 8, y: 3, w: 4, h: 3),
      };
      for (final id in _savedQueries.keys) {
        expect(
          controller.addTile(
            _tile(
              id,
              _charts[id]!,
              SavedQuerySource('dash-e2e/$id.sql'),
              layouts[id]!,
            ),
          ),
          isNotNull,
        );
      }
      await tester.pump();
      await tester.tap(find.byKey(const Key('dashboard-refresh-interval')));
      await _pumpFor(tester, const Duration(milliseconds: 500));
      await tester.tap(find.text('5 s').last);
      await _pumpFor(tester, const Duration(milliseconds: 500));
      expect(
        app.container
            .read(dashboardControllerProvider(tabId))
            .dashboard
            .refreshIntervalSeconds,
        5,
      );
      await tester.tap(find.byKey(const Key('dashboard-save')));
      await _pumpUntil(
        tester,
        'dashboard saved',
        () => !app.container.read(dashboardControllerProvider(tabId)).isDirty,
      );
      final file = File('$workspaceDir/$_dashPath');
      expect(file.existsSync(), isTrue);

      final tileIds = _savedQueries.keys.toList();
      await _pumpUntil(
        tester,
        'every tile drew',
        () => _allHaveData(app, tabId, tileIds),
      );
      for (final id in tileIds) {
        expect(_refresh(app, tabId).stateFor(id).error, isNull, reason: id);
      }

      // ---- side insert shows on every tile within two intervals ----
      final before = {for (final id in tileIds) id: _summary(tester, id)};
      for (final e in before.entries) {
        expect(e.value, isNotEmpty, reason: '${e.key} has a text summary');
      }
      await insertOrders(13, 6);
      final shownAfter = await _pumpUntil(
        tester,
        'every tile shows the inserted rows',
        () => tileIds.every((id) => _summary(tester, id) != before[id]),
        timeout: _interval * 2,
      );
      debugPrint(
        'DASH e2e: inserted rows on every tile after ${shownAfter.inMilliseconds} ms',
      );
      expect(_summary(tester, 'orders-kpi'), contains('latest 18'));
      expect(app.counting.maxInFlightPerTile, 1);

      // ---- hidden tab: zero queries; visible again: refresh resumes ----
      final queryTab = app.container
          .read(editorTabsProvider.notifier)
          .open(base.id);
      await _pumpFor(tester, const Duration(milliseconds: 500));
      final hiddenRuns = app.counting.runs;
      await _pumpFor(tester, _interval * 2 + const Duration(seconds: 2));
      expect(
        app.counting.runs,
        hiddenRuns,
        reason: 'no tile runs while hidden',
      );
      app.container.read(editorTabsProvider.notifier).close(queryTab.id);
      app.container.read(editorTabsProvider.notifier).select(tabId);
      await _pumpUntil(
        tester,
        'refresh resumes when shown',
        () => app.counting.runs > hiddenRuns,
        timeout: _interval * 2,
      );

      // ---- failing tile backs off, others keep their pace ----
      final checks = _opened(
        await tester.runAsync(
          () => createEmptyDashboard(
            app.container.read,
            rootId: root.id,
            path: 'dash-e2e/checks.qvdash.json',
          ),
        ),
      );
      final checksCtl = app.container.read(
        dashboardControllerProvider(checks.tabId).notifier,
      )..setRefreshInterval(5);
      final failingAt = DateTime.now();
      checksCtl
        ..addTile(
          _tile(
            'failing',
            KpiChartSpec(valueColumn: 'v'),
            const InlineQuerySource('select 1/0 as v'),
            const TileLayout(x: 0, y: 0, w: 4, h: 2),
          ),
        )
        ..addTile(
          _tile(
            'healthy',
            KpiChartSpec(valueColumn: 'n'),
            const InlineQuerySource('select count(*) as n from $_table'),
            const TileLayout(x: 4, y: 0, w: 4, h: 2),
          ),
        );
      await _pumpUntil(
        tester,
        'failing tile failed twice',
        () =>
            _refresh(
              app,
              checks.tabId,
            ).stateFor('failing').consecutiveFailures >=
            2,
        timeout: const Duration(seconds: 25),
      );
      final failing = _refresh(app, checks.tabId).stateFor('failing');
      expect(failing.error?.kind, DashboardErrorKind.queryFailed);
      final failRuns = app.counting.runsByTile['failing']!
          .where((t) => t.isAfter(failingAt))
          .toList();
      final firstGap = failRuns[1].difference(failRuns[0]);
      expect(firstGap.inMilliseconds, inInclusiveRange(9000, 12000));
      expect(
        failing.nextRunAt!.difference(failing.lastRunAt!).inSeconds,
        inInclusiveRange(19, 21),
        reason: 'second failure doubles the delay again',
      );
      final healthyRuns = app.counting.runsByTile['healthy']!
          .where((t) => t.isAfter(failingAt))
          .length;
      expect(healthyRuns, greaterThanOrEqualTo(3));
      debugPrint(
        'DASH e2e: failing tile gaps ${firstGap.inMilliseconds} ms then '
        '${failing.nextRunAt!.difference(failing.lastRunAt!).inSeconds} s; '
        'healthy ran $healthyRuns times meanwhile',
      );

      // ---- closing cancels in flight, then zero queries ----
      checksCtl.removeTile('failing');
      checksCtl.addTile(
        _tile(
          'slow',
          KpiChartSpec(valueColumn: 's'),
          const InlineQuerySource('select pg_sleep(30)::text as s'),
          const TileLayout(x: 0, y: 0, w: 4, h: 2),
        ),
      );
      const sleeping =
          "select count(*) from pg_stat_activity where state = 'active' "
          "and query like '%pg_sleep(30)%' and pid <> pg_backend_pid()";
      final slowDeadline = DateTime.now().add(const Duration(seconds: 15));
      while (await scalar(sleeping) < 1) {
        if (DateTime.now().isAfter(slowDeadline)) fail('slow tile never ran');
        await _pumpFor(tester, const Duration(milliseconds: 300));
      }
      app.container.read(editorTabsProvider.notifier).close(checks.tabId);
      final closedAt = DateTime.now();
      while (await scalar(sleeping) > 0) {
        if (DateTime.now().difference(closedAt) > const Duration(seconds: 5)) {
          fail('the slow statement still runs 5 s after close');
        }
        await _pumpFor(tester, const Duration(milliseconds: 200));
      }
      debugPrint(
        'DASH e2e: statement gone ${DateTime.now().difference(closedAt).inMilliseconds} ms after close',
      );
      app.container.read(editorTabsProvider.notifier).select(tabId);
      await _pumpFor(tester, const Duration(seconds: 1));
      final checksRunsBefore =
          (app.counting.runsByTile['healthy']?.length ?? 0) +
          (app.counting.runsByTile['slow']?.length ?? 0);
      await _pumpFor(tester, _interval + const Duration(seconds: 1));
      expect(
        (app.counting.runsByTile['healthy']?.length ?? 0) +
            (app.counting.runsByTile['slow']?.length ?? 0),
        checksRunsBefore,
        reason: 'a closed dashboard runs nothing',
      );

      // ---- production: a write is refused, reads run without a prompt ----
      final rowsBefore = await scalar('select count(*) from $_table');
      final prodTab = _opened(
        await tester.runAsync(
          () => createEmptyDashboard(
            app.container.read,
            rootId: root.id,
            path: 'dash-e2e/production.qvdash.json',
          ),
        ),
      );
      app.container.read(dashboardControllerProvider(prodTab.tabId).notifier)
        ..setRefreshInterval(5)
        ..addTile(
          _tile(
            'prod-delete',
            TableChartSpec.withColumns(const []),
            const InlineQuerySource('delete from $_table'),
            const TileLayout(x: 0, y: 0, w: 4, h: 2),
            connection: prod.name,
          ),
        )
        ..addTile(
          _tile(
            'prod-count',
            KpiChartSpec(valueColumn: 'n'),
            const InlineQuerySource('select count(*) as n from $_table'),
            const TileLayout(x: 4, y: 0, w: 4, h: 2),
            connection: prod.name,
          ),
        );
      await _pumpUntil(tester, 'production tiles ran', () {
        final r = _refresh(app, prodTab.tabId);
        return r.stateFor('prod-delete').hasError &&
            r.stateFor('prod-count').hasData;
      });
      final prodState = _refresh(app, prodTab.tabId);
      expect(
        prodState.stateFor('prod-delete').error?.kind,
        DashboardErrorKind.notReadOnly,
      );
      expect(prodState.stateFor('prod-count').error, isNull);
      expect(prodState.hasProductionTiles, isTrue);
      expect(prodState.stateFor('prod-count').effectiveIntervalSeconds, 15);
      expect(_anyDialog(), isFalse, reason: 'reads never prompt');
      expect(await scalar('select count(*) from $_table'), rowsBefore);
      app.container.read(editorTabsProvider.notifier).close(prodTab.tabId);

      // ---- restart: same layout, same data, file untouched ----
      app.container.read(editorTabsProvider.notifier).select(tabId);
      await _pumpUntil(
        tester,
        'main dashboard settled',
        () => _allHaveData(app, tabId, tileIds),
      );
      final savedTiles = app.container
          .read(dashboardControllerProvider(tabId))
          .dashboard
          .tiles;
      final savedRows = {
        for (final id in tileIds)
          id: _refresh(app, tabId).stateFor(id).data!.rows.toList(),
      };
      final savedSummaries = {
        for (final id in tileIds) id: _summary(tester, id),
      };
      final bytes = file.readAsBytesSync();
      final mtime = file.lastModifiedSync();
      await tester.runAsync(
        app.container.read(layoutPersistenceProvider).flush,
      );
      await _stopApp(tester, app);

      app = await _startApp(tester);
      addTearDown(app.dispose);
      sideId = await sideSession(app);
      app.container.read(selectedConnectionProvider.notifier).select(base.id);
      await _pumpUntil(
        tester,
        'dashboard tab restored',
        () => openDashboardTabs(app.container.read).any(
          (t) =>
              app.container.read(dashboardControllerProvider(t.id)).path ==
              _dashPath,
        ),
      );
      final restored = openDashboardTabs(app.container.read).single.id;
      final opened = await tester.runAsync(
        () => app.container
            .read(fileOpenerProvider)
            .open(FilePath(root.id, _dashPath)),
      );
      final reopened = _opened(opened).tabId;
      expect(reopened, restored, reason: 'opening shows the restored tab');
      await _pumpUntil(
        tester,
        'reopened tiles drew',
        () => _allHaveData(app, reopened, tileIds),
      );
      final state = app.container.read(dashboardControllerProvider(reopened));
      expect(state.dashboard.tiles, savedTiles, reason: 'same layout');
      expect(state.dashboard.refreshIntervalSeconds, 5);
      expect(state.isDirty, isFalse);
      for (final id in tileIds) {
        expect(
          _refresh(app, reopened).stateFor(id).data!.rows,
          savedRows[id],
          reason: '$id has the same data',
        );
        if (id != 'orders-kpi') {
          expect(_summary(tester, id), savedSummaries[id], reason: id);
        }
      }
      await _pumpFor(tester, _interval + const Duration(seconds: 1));
      expect(listEquals(file.readAsBytesSync(), bytes), isTrue);
      expect(file.lastModifiedSync(), mtime, reason: 'opening never rewrites');
      expect(app.counting.maxInFlightPerTile, 1);
      app.container.read(editorTabsProvider.notifier).close(reopened);
      await _pumpFor(tester, const Duration(milliseconds: 500));
    },
  );
}
