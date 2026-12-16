import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/app.dart';
import 'package:re_editor/re_editor.dart';
import 'package:queravue/features/command_palette/application/builtin_actions.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/dashboard/application/dashboard_controller.dart';
import 'package:queravue/features/dashboard/data/dashboard_repository.dart';
import 'package:queravue/features/dashboard/data/fake_dashboard_repository.dart';
import 'package:queravue/features/dashboard/data/image_clipboard.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/dashboard/presentation/dashboard_tab_view.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/data/schema_repository.dart';
import 'package:queravue/features/shell/data/shell_repository.dart';
import 'package:queravue/features/workspace/data/workspace_repository.dart';

import '../../support/fake_connections_repository.dart';
import '../../support/fake_query_repository.dart';
import '../../support/fake_task_manager.dart'
    show TaskStatusStub, connectedWith;
import '../../support/providers.dart';
import '../../support/shell_workspace_fakes.dart';

const _salesPath = 'boards/sales.qvdash.json';

const _keyValueEngine = EngineSpec(
  id: 'redis',
  displayName: 'Redis',
  family: 'redis',
  supportsUri: true,
  capabilities: {'connect', 'key_value'},
  fields: [],
);

class _Clipboard implements ImageClipboard {
  final writes = <Uint8List>[];

  @override
  Future<bool> writePng(Uint8List png) async {
    writes.add(png);
    return true;
  }
}

typedef _Env = ({
  ProviderContainer container,
  FakeDashboardRepository dashboards,
  FakeQueryRepository query,
  _Clipboard clipboard,
});

DashboardTile _tile(String id, {String connection = 'c2'}) => DashboardTile(
  id: id,
  title: 'Tile $id',
  source: TileSource(
    connection: connection,
    query: const InlineQuerySource('select 1 as value'),
  ),
  layout: const TileLayout(x: 0, y: 0, w: 6, h: 3),
);

Future<_Env> _pumpApp(
  WidgetTester tester, {
  Set<String> capabilities = const {'query', 'dashboards'},
  List<DashboardTile>? tiles,
  int refreshIntervalSeconds = 0,
}) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dashboards = FakeDashboardRepository()
    ..connectionEngines.addAll({'c2': 'postgres'})
    ..putDashboard(
      'ws',
      _salesPath,
      Dashboard(
        title: 'Sales',
        refreshIntervalSeconds: refreshIntervalSeconds,
        tiles: tiles ?? [_tile('orders')],
      ),
    );
  final query = FakeQueryRepository();
  final clipboard = _Clipboard();
  final connections = FakeConnectionsRepository(
    initial: const [
      ConnectionProfile(id: 'c2', name: 'Pg', engineId: 'postgres'),
      ConnectionProfile(id: 'c3', name: 'Cache', engineId: 'redis'),
    ],
  )..engines = [sqlEngine, _keyValueEngine];
  TaskStatusStub.initial = connectedWith(capabilities);
  final container = ProviderContainer(
    overrides: [
      ...fakeCoreOverrides(connections),
      shellRepositoryProvider.overrideWithValue(FakeShellRepository()),
      workspaceRepositoryProvider.overrideWithValue(
        FakeWorkspaceRepository(
          files: {_salesPath: '{}', 'reports/daily.sql': 'select 1'},
        ),
      ),
      queryRepositoryProvider.overrideWithValue(query),
      schemaRepositoryProvider.overrideWithValue(EmptySchemaRepository()),
      coreStatusProvider.overrideWith(TaskStatusStub.new),
      dashboardRepositoryProvider.overrideWithValue(dashboards),
      imageClipboardProvider.overrideWithValue(clipboard),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: HomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
  container.read(selectedConnectionProvider.notifier).select('c2');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Workspace'));
  await tester.pumpAndSettle();
  return (
    container: container,
    dashboards: dashboards,
    query: query,
    clipboard: clipboard,
  );
}

Future<void> _tapRow(WidgetTester tester, String path) async {
  await tester.tap(find.byKey(Key('ws-row-$path')));
  await tester.pumpAndSettle();
}

Future<EditorTab> _openSales(WidgetTester tester, _Env env) async {
  await _tapRow(tester, 'boards');
  await _tapRow(tester, _salesPath);
  return env.container
      .read(editorTabsProvider)
      .tabs
      .singleWhere((t) => t.isDashboard);
}

List<DashboardTile> _tilesOf(_Env env, String tabId) =>
    env.container.read(dashboardControllerProvider(tabId)).dashboard.tiles;

Future<EditorTab> _queryTabWithResult(WidgetTester tester, _Env env) async {
  final tabs = env.container.read(editorTabsProvider.notifier);
  final tab = tabs.open('c2');
  tab.controller.text = 'select id, label from t';
  env.query.script = [
    const PlanEvent([TextSpanRange(0, 23)]),
    const StartedEvent(0, 'r1'),
    const ColumnsEvent(0, fakeColumns),
    RowsEvent(0, [fakeRow(0), fakeRow(1)]),
    const SummaryEvent(
      statementIndex: 0,
      rowsAffected: 0,
      rowsSpooled: 100000,
      duration: Duration.zero,
      notices: [],
      truncated: false,
      hasRows: true,
    ),
  ];
  await tester.pumpAndSettle();
  unawaited(tabs.run(tab.id, ExecuteMode.all));
  await tester.pumpAndSettle();
  return tab;
}

Future<void> _createDashboardNamed(WidgetTester tester, String name) async {
  expect(find.byKey(const Key('new-dashboard-dialog')), findsOneWidget);
  await tester.enterText(find.byKey(const Key('new-dashboard-name')), name);
  await tester.tap(find.byKey(const Key('new-dashboard-create')));
  await tester.pumpAndSettle();
}

Future<void> _shortcut(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool control = false,
  bool alt = false,
  bool shift = false,
}) async {
  final modifiers = [
    if (control) LogicalKeyboardKey.control,
    if (alt) LogicalKeyboardKey.alt,
    if (shift) LogicalKeyboardKey.shift,
  ];
  for (final m in modifiers) {
    await tester.sendKeyDownEvent(m);
  }
  await tester.sendKeyEvent(key);
  for (final m in modifiers.reversed) {
    await tester.sendKeyUpEvent(m);
  }
  await tester.pumpAndSettle();
}

const _dashboardActionIds = [
  'dashboard.new',
  'dashboard.refresh',
  'dashboard.toggleAutoRefresh',
  'dashboard.undoLayout',
  'dashboard.redoLayout',
  'dashboard.chartResult',
  'dashboard.saveAsTile',
];

void main() {
  testWidgets('without the dashboards capability every entry is hidden', (
    tester,
  ) async {
    final env = await _pumpApp(tester, capabilities: const {'query'});
    expect(find.byKey(const Key('ws-new-dashboard')), findsNothing);
    await _tapRow(tester, 'boards');
    await _tapRow(tester, _salesPath);
    expect(env.container.read(editorTabsProvider).tabs, isEmpty);

    await _queryTabWithResult(tester, env);
    expect(find.byKey(const Key('grid-chart')), findsNothing);
    expect(find.byKey(const Key('save-as-tile-button')), findsNothing);

    final actions = env.container.read(builtinActionsProvider);
    for (final id in _dashboardActionIds) {
      final action = actions.singleWhere((a) => a.id == id);
      expect(action.enabledWhen!(env.container.read), isFalse, reason: id);
    }
  });

  testWidgets('the tree opens a .qvdash.json in a dashboard tab that runs it', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    final tab = await _openSales(tester, env);
    expect(find.byType(DashboardTabView), findsOneWidget);
    expect(find.byKey(const Key('grid-tile-orders')), findsOneWidget);
    expect(env.dashboards.loadCalls, [('ws', _salesPath)]);
    expect(env.dashboards.runCalls.map((c) => c.tileId), ['orders']);

    await _tapRow(tester, _salesPath);
    expect(env.container.read(editorTabsProvider).tabs, hasLength(1));

    env.container.read(editorTabsProvider.notifier).close(tab.id);
    await tester.pumpAndSettle();
    expect(find.byType(DashboardTabView), findsNothing);
  });

  testWidgets('New dashboard from the sidebar writes the file and opens it', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    await tester.tap(find.byKey(const Key('ws-new-dashboard')));
    await tester.pumpAndSettle();
    await _createDashboardNamed(tester, 'ops');

    final save = env.dashboards.saveCalls.single;
    expect(
      (save.rootId, save.path, save.expectedHash),
      ('ws', 'ops.qvdash.json', ''),
    );
    final tab = env.container.read(editorTabsProvider).tabs.single;
    expect((tab.isDashboard, tab.title), (true, 'ops'));
    expect(find.byKey(const Key('dashboard-add-tile')), findsOneWidget);
  });

  testWidgets('New dashboard from a folder menu and the palette shortcut', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    await tester.tap(find.byKey(const Key('ws-menu-boards')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New dashboard…'));
    await tester.pumpAndSettle();
    await _createDashboardNamed(tester, 'weekly');
    expect(env.dashboards.saveCalls.single.path, 'boards/weekly.qvdash.json');

    await _shortcut(tester, LogicalKeyboardKey.keyD, control: true, alt: true);
    expect(find.byKey(const Key('new-dashboard-dialog')), findsOneWidget);
  });

  testWidgets('a starter writes working files and opens its dashboard', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    await tester.tap(find.byKey(const Key('ws-new-dashboard')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-dashboard-starter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PostgreSQL activity').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-dashboard-create')));
    await tester.pumpAndSettle();

    final call = env.dashboards.createStarterCalls.single;
    expect(
      (call.starterId, call.connectionId, call.rootId),
      ('postgres-activity', 'c2', 'ws'),
    );
    expect(
      env.dashboards.hasDashboard('ws', 'postgres-activity.qvdash.json'),
      isTrue,
    );
    final tab = env.container.read(editorTabsProvider).tabs.single;
    expect(tab.title, 'postgres-activity');
    expect(find.byKey(const Key('grid-tile-overview')), findsOneWidget);
    final run = env.dashboards.runCalls.single;
    expect(
      (run.source.query as SavedQuerySource).path,
      'postgres-activity/overview.sql',
    );

    env.container.read(editorTabsProvider.notifier).close(tab.id);
    await tester.pumpAndSettle();
  });

  testWidgets('Chart this result prefills the editor from the spool', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    await _queryTabWithResult(tester, env);
    await tester.tap(find.byKey(const Key('grid-chart')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tile-editor-dialog')), findsOneWidget);
    final sql = tester.widget<TextField>(
      find.byKey(const Key('tile-inline-sql')),
    );
    expect(sql.controller!.text, 'select id, label from t');
    expect(find.byKey(const Key('tile-preview-stats')), findsOneWidget);
    expect(env.query.executed, hasLength(1));

    await tester.tap(find.byKey(const Key('tile-editor-save')));
    await tester.pumpAndSettle();
    await _createDashboardNamed(tester, 'charts');

    final tab = env.container
        .read(editorTabsProvider)
        .tabs
        .singleWhere((t) => t.isDashboard);
    final tile = _tilesOf(env, tab.id).single;
    expect(tile.source.connection, 'c2');
    expect(
      (tile.source.query as InlineQuerySource).sql,
      'select id, label from t',
    );
    expect(tile.chart, isNot(isA<TableChartSpec>()));
    expect(env.query.executed, hasLength(1));
  });

  testWidgets('the save shortcut saves a dashboard a chart was added to', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    await _queryTabWithResult(tester, env);
    await tester.tap(find.byType(CodeEditor).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('grid-chart')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tile-editor-save')));
    await tester.pumpAndSettle();
    await _createDashboardNamed(tester, 'charts');
    final saves = env.dashboards.saveCalls.length;

    await _shortcut(tester, LogicalKeyboardKey.keyS, control: true);

    expect(env.dashboards.saveCalls, hasLength(saves + 1));
  });

  testWidgets('Save as tile from the SQL editor adds to an open dashboard', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    final dashboard = await _openSales(tester, env);
    final query = env.container.read(editorTabsProvider.notifier).open('c2');
    query.controller.text = 'select 42 as answer';
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('save-as-tile-button')));
    await tester.pumpAndSettle();
    final sql = tester.widget<TextField>(
      find.byKey(const Key('tile-inline-sql')),
    );
    expect(sql.controller!.text, 'select 42 as answer');
    await tester.tap(find.byKey(const Key('tile-editor-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('pick-dashboard-${dashboard.id}')));
    await tester.pumpAndSettle();

    final tiles = _tilesOf(env, dashboard.id);
    expect(tiles, hasLength(2));
    expect(
      (tiles.last.source.query as InlineQuerySource).sql,
      'select 42 as answer',
    );
    expect(tiles.last.layout.y, greaterThanOrEqualTo(3));
  });

  testWidgets('Save as tile from the saved-query menu prefills its path', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _tapRow(tester, 'reports');
    await tester.tap(find.byKey(const Key('ws-menu-reports/daily.sql')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save as tile to dashboard…'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tile-editor-dialog')), findsOneWidget);
    expect(find.text('Selected: reports/daily.sql'), findsOneWidget);
  });

  testWidgets('F5 refreshes the dashboard; Shift+F5 toggles auto-refresh', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    final tab = await _openSales(tester, env);
    expect(env.dashboards.runCalls, hasLength(1));

    await _shortcut(tester, LogicalKeyboardKey.f5);
    expect(env.dashboards.runCalls, hasLength(2));

    await _shortcut(tester, LogicalKeyboardKey.f5, shift: true);
    final state = env.container.read(dashboardControllerProvider(tab.id));
    expect(state.dashboard.refreshIntervalSeconds, 30);

    await _shortcut(tester, LogicalKeyboardKey.f5, shift: true);
    expect(
      env.container
          .read(dashboardControllerProvider(tab.id))
          .dashboard
          .refreshIntervalSeconds,
      0,
    );
  });

  testWidgets('layout undo and redo have shortcuts and palette entries', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    final tab = await _openSales(tester, env);
    await tester.tap(find.byKey(const Key('grid-edit-mode-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('grid-tile-orders')));
    await tester.pumpAndSettle();
    await _shortcut(tester, LogicalKeyboardKey.arrowRight);
    expect(_tilesOf(env, tab.id).single.layout.x, 1);

    await _shortcut(tester, LogicalKeyboardKey.keyZ, control: true);
    expect(_tilesOf(env, tab.id).single.layout.x, 0);

    await _shortcut(
      tester,
      LogicalKeyboardKey.keyZ,
      control: true,
      shift: true,
    );
    expect(_tilesOf(env, tab.id).single.layout.x, 1);

    final undo = env.container
        .read(builtinActionsProvider)
        .singleWhere((a) => a.id == 'dashboard.undoLayout');
    expect(undo.enabledWhen!(env.container.read), isTrue);
  });

  testWidgets('removing a tile asks first', (tester) async {
    final env = await _pumpApp(tester);
    final tab = await _openSales(tester, env);
    await tester.tap(find.byKey(const Key('grid-edit-mode-toggle')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('tile-remove-button-orders')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(_tilesOf(env, tab.id), hasLength(1));

    await tester.tap(find.byKey(const Key('tile-remove-button-orders')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dashboard-remove-confirm')));
    await tester.pumpAndSettle();
    expect(_tilesOf(env, tab.id), isEmpty);
  });

  testWidgets('closing a dashboard with unsaved changes asks first', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    final tab = await _openSales(tester, env);
    env.container
        .read(dashboardControllerProvider(tab.id).notifier)
        .setRefreshInterval(60);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(Key('close-${tab.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      env.container.read(editorTabsProvider).tabs.any((t) => t.id == tab.id),
      isTrue,
    );

    await tester.tap(find.byKey(Key('close-${tab.id}')));
    await tester.pumpAndSettle();
    final saves = env.dashboards.saveCalls.length;
    await tester.tap(find.byKey(const Key('dashboard-close-save')));
    await tester.pumpAndSettle();
    expect(env.dashboards.saveCalls, hasLength(saves + 1));
    expect(
      env.container.read(editorTabsProvider).tabs.any((t) => t.id == tab.id),
      isFalse,
    );
  });

  testWidgets('a clean dashboard closes without asking', (tester) async {
    final env = await _pumpApp(tester);
    final tab = await _openSales(tester, env);

    await tester.tap(find.byKey(Key('close-${tab.id}')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-close-discard')), findsNothing);
    expect(
      env.container.read(editorTabsProvider).tabs.any((t) => t.id == tab.id),
      isFalse,
    );
  });

  testWidgets('Copy as PNG puts the tile image on the clipboard', (
    tester,
  ) async {
    final env = await _pumpApp(tester);
    await _openSales(tester, env);
    await tester.tap(find.byKey(const Key('tile-copy-image-button-orders')));
    for (var i = 0; i < 50 && env.clipboard.writes.isEmpty; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pumpAndSettle();
    final png = env.clipboard.writes.single;
    expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
  });

  testWidgets('a tile on an engine without execute says not supported', (
    tester,
  ) async {
    final env = await _pumpApp(
      tester,
      tiles: [_tile('cache', connection: 'c3')],
    );
    await _openSales(tester, env);
    expect(env.dashboards.runCalls, isEmpty);
    expect(find.textContaining('not supported on this engine'), findsOneWidget);
  });

  testWidgets('a hidden dashboard tab runs nothing until shown again', (
    tester,
  ) async {
    final env = await _pumpApp(tester, refreshIntervalSeconds: 5);
    final dashboard = await _openSales(tester, env);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    final shownRuns = env.dashboards.runCalls.length;
    expect(shownRuns, greaterThanOrEqualTo(2));

    final tabs = env.container.read(editorTabsProvider.notifier);
    tabs.open('c2');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    expect(env.dashboards.runCalls, hasLength(shownRuns));

    tabs.select(dashboard.id);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(env.dashboards.runCalls.length, greaterThan(shownRuns));

    tabs.close(dashboard.id);
    await tester.pumpAndSettle();
  });

  testWidgets('switching connections pauses refresh until switched back', (
    tester,
  ) async {
    final env = await _pumpApp(tester, refreshIntervalSeconds: 5);
    final dashboard = await _openSales(tester, env);
    final selected = env.container.read(selectedConnectionProvider.notifier);
    selected.select('c3');
    await tester.pumpAndSettle();
    final hiddenRuns = env.dashboards.runCalls.length;
    await tester.pump(const Duration(seconds: 30));
    expect(env.dashboards.runCalls, hasLength(hiddenRuns));

    selected.select('c2');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(env.dashboards.runCalls.length, greaterThan(hiddenRuns));

    env.container.read(editorTabsProvider.notifier).close(dashboard.id);
    await tester.pumpAndSettle();
  });
}
