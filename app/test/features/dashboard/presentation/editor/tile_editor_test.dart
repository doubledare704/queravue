import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/dashboard/data/dashboard_repository.dart';
import 'package:queravue/features/dashboard/data/fake_dashboard_repository.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/dashboard/presentation/charts/dashboard_chart.dart';
import 'package:queravue/features/dashboard/presentation/editor/tile_editor.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/workspace/data/workspace_repository.dart';

import '../../../../support/fake_connections_repository.dart';
import '../../../../support/fake_query_repository.dart';
import '../../../../support/providers.dart';
import '../../../../support/shell_workspace_fakes.dart';

pb.ChartData _tsLineData() => pb.ChartData(
  columns: [
    q.Column(name: 'ts', kind: q.ValueKind.VALUE_KIND_TIMESTAMPTZ),
    q.Column(name: 'cpu', kind: q.ValueKind.VALUE_KIND_FLOAT),
  ],
  rows: [
    q.Row(
      values: [
        q.Value(
          timestampValue: ts.Timestamp.fromDateTime(
            DateTime.utc(2026, 12, 1, 10, 0),
          ),
        ),
        q.Value(doubleValue: 22.5),
      ],
    ),
    q.Row(
      values: [
        q.Value(
          timestampValue: ts.Timestamp.fromDateTime(
            DateTime.utc(2026, 12, 1, 10, 5),
          ),
        ),
        q.Value(doubleValue: 41.0),
      ],
    ),
  ],
  elapsedMs: 12,
);

pb.ChartData _duplicateColumnsData() => pb.ChartData(
  columns: [
    q.Column(name: 'id', kind: q.ValueKind.VALUE_KIND_INT),
    q.Column(name: 'id', kind: q.ValueKind.VALUE_KIND_INT),
    q.Column(name: 'status', kind: q.ValueKind.VALUE_KIND_TEXT),
    q.Column(name: 'total', kind: q.ValueKind.VALUE_KIND_INT),
  ],
  rows: [
    q.Row(
      values: [
        q.Value(intValue: Int64(1)),
        q.Value(intValue: Int64(2)),
        q.Value(textValue: 'ok'),
        q.Value(intValue: Int64(10)),
      ],
    ),
  ],
);

pb.ChartData _kpiData() => pb.ChartData(
  columns: [q.Column(name: 'active', kind: q.ValueKind.VALUE_KIND_INT)],
  rows: [
    q.Row(values: [q.Value(intValue: Int64(42))]),
  ],
);

Future<
  ({
    ProviderContainer container,
    FakeDashboardRepository dashRepo,
    FakeWorkspaceRepository workspaceRepo,
    List<DashboardTile> saved,
  })
>
_pumpEditor(
  WidgetTester tester, {
  DashboardTile? initialTile,
  String defaultConnection = '',
  Map<String, String> files = const {},
  bool production = false,
  pb.ChartData? defaultChartData,
}) async {
  tester.view.physicalSize = const Size(1200, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final dashRepo = FakeDashboardRepository(defaultChartData: defaultChartData);
  final workspaceRepo = FakeWorkspaceRepository(files: files);
  final connRepo = FakeConnectionsRepository(
    initial: [
      ConnectionProfile(
        id: 'c-pg',
        name: 'Pg',
        engineId: 'postgres',
        production: production,
      ),
      const ConnectionProfile(
        id: 'c-mongo',
        name: 'Mongo',
        engineId: 'mongodb',
      ),
    ],
  )..engines = [sqlEngine, shellEngine];
  final queryRepo = FakeQueryRepository();

  final container = ProviderContainer(
    overrides: [
      ...fakeCoreOverrides(connRepo),
      dashboardRepositoryProvider.overrideWithValue(dashRepo),
      workspaceRepositoryProvider.overrideWithValue(workspaceRepo),
      queryRepositoryProvider.overrideWithValue(queryRepo),
    ],
  );
  addTearDown(container.dispose);

  await container.read(connectionsControllerProvider.future);
  await container.read(enginesProvider.future);

  final saved = <DashboardTile>[];
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: TileEditor(
            rootId: 'ws',
            initialTile: initialTile,
            defaultConnection: defaultConnection,
            onSave: saved.add,
            onCancel: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (
    container: container,
    dashRepo: dashRepo,
    workspaceRepo: workspaceRepo,
    saved: saved,
  );
}

void main() {
  testWidgets(
    'saved-query tree picker shows .sql only, searches nested files, and fills metadata',
    (tester) async {
      final env = await _pumpEditor(
        tester,
        files: {
          'ops/active.sql':
              '-- title: Active Users\n-- connection: Pg\nSELECT 1',
          'jobs/clean.mongo.js': '// connection: Mongo\ndb.t.deleteMany({})',
          'ops/main.qvdash.json': '{"format_version":1}',
          'notes.txt': 'hello',
        },
      );

      // Non-.sql files are excluded.
      expect(find.byKey(const Key('tile-query-row-jobs')), findsOneWidget);
      expect(find.byKey(const Key('tile-query-row-notes.txt')), findsNothing);
      expect(
        find.byKey(const Key('tile-query-row-ops/main.qvdash.json')),
        findsNothing,
      );

      // Expanding folder shows ops/active.sql, not ops/main.qvdash.json.
      await tester.tap(find.byKey(const Key('tile-query-row-ops')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('tile-query-row-ops/active.sql')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('tile-query-row-ops/main.qvdash.json')),
        findsNothing,
      );

      // Expanding jobs does not expose .mongo.js.
      await tester.tap(find.byKey(const Key('tile-query-row-jobs')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('tile-query-row-jobs/clean.mongo.js')),
        findsNothing,
      );

      // Search finds nested .sql file.
      await tester.enterText(
        find.byKey(const Key('tile-saved-query-search')),
        'active',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('tile-query-row-ops/active.sql')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('tile-query-row-ops/active.sql')));
      await tester.pumpAndSettle();

      expect(find.text('Selected: ops/active.sql'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tile-editor-save')));
      await tester.pump();
      expect(env.saved, hasLength(1));
      expect(env.saved.single.title, 'Active Users');
      expect(env.saved.single.source.connection, 'c-pg');
      expect(
        env.saved.single.source.query,
        const SavedQuerySource('ops/active.sql'),
      );
    },
  );

  testWidgets(
    'inline SQL preview renders DashboardChart, supports cancel, and displays errors',
    (tester) async {
      final env = await _pumpEditor(
        tester,
        defaultConnection: 'c-pg',
        defaultChartData: _tsLineData(),
      );

      await tester.tap(find.text('Inline SQL'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('tile-inline-sql')),
        'SELECT ts, cpu FROM metrics',
      );
      await tester.pump();

      // Hold preview so we can test Cancel.
      final gate = Completer<void>();
      env.dashRepo.holdRun = gate;
      await tester.tap(find.byKey(const Key('tile-preview-run')));
      await tester.pump();

      expect(find.byKey(const Key('tile-preview-cancel')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tile-preview-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tile-preview-run')), findsOneWidget);
      gate.complete();
      env.dashRepo.holdRun = null;

      // Run preview to completion -> auto-suggests Line and renders DashboardChart.
      await tester.tap(find.byKey(const Key('tile-preview-run')));
      await tester.pumpAndSettle();

      expect(find.byType(DashboardChart), findsOneWidget);
      expect(find.byKey(const Key('tile-chart-suggestion')), findsOneWidget);
      expect(find.textContaining('Suggested: Line'), findsOneWidget);

      // Switch to KPI -> shows clean preview summary without touching charts/.
      await tester.tap(find.text('KPI'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tile-preview-summary')), findsOneWidget);
      expect(find.byKey(const Key('tile-apply-suggestion')), findsOneWidget);

      // Apply suggestion switches back to Line.
      await tester.tap(find.byKey(const Key('tile-apply-suggestion')));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardChart), findsOneWidget);

      // Error from core displays message + hint.
      env.dashRepo.runError = const DashboardFailure(
        DashboardErrorKind.notReadOnly,
        'DELETE is refused',
        hint: 'Use SELECT',
      );
      await tester.tap(find.byKey(const Key('tile-preview-run')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tile-preview-error')), findsOneWidget);
      expect(find.text('DELETE is refused'), findsOneWidget);
      expect(find.text('Use SELECT'), findsOneWidget);
    },
  );

  testWidgets(
    'missing connection reference warns and keeps reference on save',
    (tester) async {
      final env = await _pumpEditor(
        tester,
        initialTile: const DashboardTile(
          id: 't1',
          title: 'Remote Tile',
          source: TileSource(
            connection: 'laptop-only-pg',
            query: SavedQuerySource('ops/q.sql'),
          ),
          chart: TableChartSpec(),
        ),
      );

      expect(find.byKey(const Key('tile-connection-missing')), findsOneWidget);
      expect(
        find.textContaining('Connection not found: "laptop-only-pg"'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('tile-editor-save')));
      await tester.pump();
      expect(env.saved, hasLength(1));
      expect(env.saved.single.source.connection, 'laptop-only-pg');
    },
  );

  testWidgets('production connection displays production badge', (
    tester,
  ) async {
    await _pumpEditor(tester, defaultConnection: 'c-pg', production: true);

    expect(find.byKey(const Key('tile-connection-production')), findsOneWidget);
  });

  testWidgets(
    'duplicate column labels are disabled in mapping with ADR 0037 §12 hint',
    (tester) async {
      final env = await _pumpEditor(
        tester,
        defaultConnection: 'c-pg',
        defaultChartData: _duplicateColumnsData(),
      );

      await tester.tap(find.text('Inline SQL'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('tile-inline-sql')),
        'SELECT a.id, b.id, status, total FROM a JOIN b',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('tile-preview-run')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('tile-duplicate-columns-hint')),
        findsOneWidget,
      );
      expect(find.textContaining('`id` appears 2 times'), findsOneWidget);
      expect(find.textContaining('b.id AS b_id'), findsOneWidget);

      // Switch to Bar to inspect FilterChips (including disabled duplicate chip).
      await tester.tap(find.text('Bar'));
      await tester.pumpAndSettle();
      final dupChip = tester.widget<FilterChip>(
        find.byKey(const Key('tile-col-chip-dup-0')),
      );
      expect(dupChip.onSelected, isNull);

      // Open category dropdown and verify duplicate 'id' item is disabled.
      await tester.tap(find.byKey(const Key('tile-bar-category-column')));
      await tester.pumpAndSettle();
      final dupMenuItem = tester.widget<DropdownMenuItem<String>>(
        find
            .byWidgetPredicate(
              (w) =>
                  w is DropdownMenuItem<String> &&
                  (w.value?.startsWith('__dup__:') ?? false),
            )
            .first,
      );
      expect(dupMenuItem.enabled, isFalse);

      // Dismiss dropdown menu and save valid Bar tile.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tile-editor-save')));
      await tester.pump();
      expect(env.saved, hasLength(1));
    },
  );

  testWidgets(
    'saved tile mapping a duplicate column shows mapping error and blocks save',
    (tester) async {
      await _pumpEditor(
        tester,
        initialTile: DashboardTile(
          id: 't1',
          title: 'Broken',
          source: const TileSource(
            connection: 'c-pg',
            query: InlineQuerySource('SELECT a.id, b.id FROM a JOIN b'),
          ),
          chart: LineChartSpec(xColumn: 'id', yColumns: const ['total']),
        ),
        defaultChartData: _duplicateColumnsData(),
      );

      await tester.tap(find.byKey(const Key('tile-preview-run')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tile-mapping-errors')), findsOneWidget);
      expect(find.byKey(const Key('tile-editor-blocker')), findsOneWidget);
      final saveButton = tester.widget<FilledButton>(
        find.byKey(const Key('tile-editor-save')),
      );
      expect(saveButton.onPressed, isNull);
    },
  );

  testWidgets('accumulate stays off for a preview with more than one row', (
    tester,
  ) async {
    await _pumpEditor(
      tester,
      defaultConnection: 'c-pg',
      defaultChartData: _tsLineData(),
      initialTile: const DashboardTile(
        id: '',
        source: TileSource(
          connection: 'c-pg',
          query: InlineQuerySource('select ts, v from t'),
        ),
      ),
    );
    expect(find.text('New tile'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tile-preview-run')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('tile-accumulate-toggle')));
    final toggle = tester.widget<SwitchListTile>(
      find.byKey(const Key('tile-accumulate-toggle')),
    );
    expect(toggle.onChanged, isNull);
  });

  testWidgets('per-chart options and accumulate toggle persist on save', (
    tester,
  ) async {
    final env = await _pumpEditor(
      tester,
      defaultConnection: 'c-pg',
      defaultChartData: _kpiData(),
    );

    await tester.enterText(
      find.byKey(const Key('tile-editor-title')),
      'Active Conns',
    );
    await tester.tap(find.text('Inline SQL'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('tile-inline-sql')),
      'SELECT count(*) AS active FROM pg_stat_activity',
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('tile-preview-run')));
    await tester.pumpAndSettle();

    // Auto-suggested KPI.
    await tester.ensureVisible(find.byKey(const Key('tile-kpi-unit')));
    await tester.enterText(find.byKey(const Key('tile-kpi-unit')), 'conns');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('tile-kpi-delta')));
    await tester.tap(find.byKey(const Key('tile-kpi-delta')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('tile-kpi-sparkline')));
    await tester.tap(find.byKey(const Key('tile-kpi-sparkline')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('tile-kpi-add-threshold')));
    await tester.tap(find.byKey(const Key('tile-kpi-add-threshold')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('tile-kpi-threshold-value-0')),
    );
    await tester.enterText(
      find.byKey(const Key('tile-kpi-threshold-value-0')),
      '50',
    );
    await tester.pump();

    // Enable accumulate and check session-only note.
    await tester.ensureVisible(find.byKey(const Key('tile-accumulate-toggle')));
    expect(find.byKey(const Key('tile-accumulate-note')), findsOneWidget);
    expect(
      find.textContaining('kept in memory for this session only'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tile-accumulate-toggle')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('tile-accumulate-max-points')),
    );
    await tester.enterText(
      find.byKey(const Key('tile-accumulate-max-points')),
      '240',
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('tile-editor-save')));
    await tester.pump();

    expect(env.saved, hasLength(1));
    final savedTile = env.saved.single;
    expect(savedTile.title, 'Active Conns');
    expect(
      savedTile.accumulate,
      const AccumulateConfig(enabled: true, maxPoints: 240),
    );
    final kpi = savedTile.chart as KpiChartSpec;
    expect(kpi.valueColumn, 'active');
    expect(kpi.unit, 'conns');
    expect(kpi.showDelta, isTrue);
    expect(kpi.showSparkline, isTrue);
    expect(kpi.thresholds, [
      const KpiThreshold(atLeast: 50, tone: ThresholdTone.warning),
    ]);
  });

  testWidgets(
    'line, bar, pie, and table options and summaries update cleanly',
    (tester) async {
      final env = await _pumpEditor(
        tester,
        defaultConnection: 'c-pg',
        defaultChartData: _tsLineData(),
      );

      await tester.tap(find.text('Inline SQL'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('tile-inline-sql')),
        'SELECT ts, cpu FROM metrics',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('tile-preview-run')));
      await tester.pumpAndSettle();

      // Line area toggle.
      await tester.ensureVisible(find.byKey(const Key('tile-line-area')));
      await tester.tap(find.byKey(const Key('tile-line-area')));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardChart), findsOneWidget);

      // Bar horizontal + stacked.
      await tester.ensureVisible(find.byKey(const Key('tile-chart-type')));
      await tester.tap(find.text('Bar'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('tile-bar-orientation')));
      await tester.tap(find.text('Horizontal'));
      await tester.pump();
      await tester.tap(find.text('Stacked'));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardChart), findsOneWidget);

      // Pie donut toggle & summary.
      await tester.ensureVisible(find.byKey(const Key('tile-chart-type')));
      await tester.tap(find.text('Pie'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('tile-pie-donut')));
      await tester.tap(find.byKey(const Key('tile-pie-donut')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tile-preview-summary')), findsOneWidget);

      // Save pie with donut enabled.
      await tester.tap(find.byKey(const Key('tile-editor-save')));
      await tester.pump();
      expect(env.saved, hasLength(1));
      final pie = env.saved.single.chart as PieChartSpec;
      expect(pie.donut, isTrue);
    },
  );
}
