import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:re_editor/re_editor.dart';

import '../../assistant/application/assistant_panel_controller.dart';
import '../../compare/application/compare_controller.dart';
import '../../compare/application/data_compare_controller.dart';
import '../../dashboard/application/dashboard_controller.dart';
import '../../dashboard/application/dashboard_layout.dart';
import '../../dashboard/application/refresh_scheduler.dart';
import '../../dashboard/application/tile_runner.dart';
import '../domain/query_models.dart';
import '../domain/text_offsets.dart';
import '../../schema/domain/schema_models.dart';
import '../../workspace/domain/workspace_models.dart';
import 'query_run.dart';

enum TabKind {
  query,
  table,
  collection,
  shell,
  designer,
  diagram,
  gridFs,
  mongoSql,
  mockData,
  monitor,
  plan,
  taskManager,
  compare,
  dashboard,
  rbac,
}

/// One workspace tab (SQL editor or Table browser/editor).
class EditorTab {
  EditorTab({
    required this.id,
    required this.connectionId,
    required this.title,
    this.kind = TabKind.query,
    this.tableRef,
    this.newTable = false,
    this.shellDatabase = '',
    this.diagramFile,
    this.mockTargets = const [],
    CodeLineEditingController? controller,
  }) : controller = controller ?? CodeLineEditingController();

  final String id;
  final String connectionId;
  final String title;
  final TabKind kind;
  final TableRef? tableRef;

  /// For a designer tab: the table does not exist yet.
  final bool newTable;
  final String shellDatabase;

  /// For a diagram tab: the saved diagram it shows, if any.
  final FilePath? diagramFile;

  /// For a mock data tab: the tables or collections it opened with.
  final List<TableRef> mockTargets;
  final CodeLineEditingController controller;

  bool get isQuery => kind == TabKind.query;
  bool get isTable => kind == TabKind.table;
  bool get isCollection => kind == TabKind.collection;
  bool get isShell => kind == TabKind.shell;
  bool get isDesigner => kind == TabKind.designer;
  bool get isMongoSql => kind == TabKind.mongoSql;
  bool get isDiagram => kind == TabKind.diagram;
  bool get isGridFs => kind == TabKind.gridFs;
  bool get isPlan => kind == TabKind.plan;
  bool get isMockData => kind == TabKind.mockData;
  bool get isMonitor => kind == TabKind.monitor;
  bool get isTaskManager => kind == TabKind.taskManager;
  bool get isCompare => kind == TabKind.compare;
  bool get isDashboard => kind == TabKind.dashboard;
  bool get isRbac => kind == TabKind.rbac;

  /// The same tab, with its editor kept, under a new title.
  EditorTab withTitle(String newTitle) =>
      _copy(title: newTitle, diagramFile: diagramFile);

  /// The same diagram tab, now showing the saved diagram [file].
  EditorTab withDiagramFile(FilePath? file, String newTitle) =>
      _copy(title: newTitle, diagramFile: file);

  EditorTab _copy({required String title, required FilePath? diagramFile}) =>
      EditorTab(
        id: id,
        connectionId: connectionId,
        title: title,
        kind: kind,
        tableRef: tableRef,
        newTable: newTable,
        shellDatabase: shellDatabase,
        diagramFile: diagramFile,
        mockTargets: mockTargets,
        controller: controller,
      );
}

@immutable
class EditorTabsState {
  const EditorTabsState({
    this.tabs = const [],
    this.activeByConnection = const {},
  });

  final List<EditorTab> tabs;

  /// Active tab id per connection id.
  final Map<String, String> activeByConnection;

  List<EditorTab> tabsFor(String connectionId) => [
    for (final t in tabs)
      if (t.connectionId == connectionId) t,
  ];

  EditorTab? activeFor(String? connectionId) {
    if (connectionId == null) return null;
    final id = activeByConnection[connectionId];
    return tabs.where((t) => t.id == id).firstOrNull ??
        tabsFor(connectionId).firstOrNull;
  }
}

/// Editor tabs of all connections, and the run actions on them.
class EditorTabs extends Notifier<EditorTabsState> {
  int _seq = 0;

  /// Chooses the tab to show after one closes; set by the layout, which
  /// knows the groups. Without it the connection's last tab is shown.
  String? Function(String connectionId, String tabId)? closeSuccessor;

  // Not read from `state`: provider state is off limits during disposal.
  final List<EditorTab> _live = [];

  @override
  EditorTabsState build() {
    ref.onDispose(() {
      for (final t in _live) {
        t.controller.dispose();
      }
      _live.clear();
    });
    return const EditorTabsState();
  }

  /// Opens a new tab for [connectionId] and makes it active.
  EditorTab open(String connectionId) {
    final n = state.tabsFor(connectionId).length + 1;
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: 'Query $n',
    );
    ref.read(queryRunProvider(tab.id).notifier).bind(connectionId);
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  /// Opens a Table tab for [connectionId] and [tableRef]. If already open, focuses it.
  EditorTab openTable(String connectionId, TableRef tableRef) {
    final existing = state.tabs
        .where(
          (t) =>
              t.isTable &&
              t.connectionId == connectionId &&
              t.tableRef == tableRef,
        )
        .firstOrNull;
    if (existing != null) {
      select(existing.id);
      return existing;
    }

    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: tableRef.table,
      kind: TabKind.table,
      tableRef: tableRef,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  /// Opens the table designer on [tableRef]; with [newTable] the ref names
  /// the schema and table to create. An existing table's designer is reused.
  EditorTab openDesigner(
    String connectionId,
    TableRef tableRef, {
    bool newTable = false,
  }) {
    if (!newTable) {
      final existing = state.tabs
          .where(
            (t) =>
                t.isDesigner &&
                !t.newTable &&
                t.connectionId == connectionId &&
                t.tableRef == tableRef,
          )
          .firstOrNull;
      if (existing != null) {
        select(existing.id);
        return existing;
      }
    }
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: newTable ? 'New table' : 'Design ${tableRef.table}',
      kind: TabKind.designer,
      tableRef: tableRef,
      newTable: newTable,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  /// Opens the diagram of a schema, or the saved diagram [savedFile]; one
  /// that is open already is focused instead.
  EditorTab openDiagram(
    String connectionId, {
    String database = '',
    String schema = '',
    FilePath? savedFile,
    String? title,
  }) {
    final scope = TableRef(database: database, schema: schema, table: '');
    final existing = state.tabs
        .where(
          (t) =>
              t.isDiagram &&
              t.diagramFile == savedFile &&
              (savedFile != null ||
                  t.connectionId == connectionId && t.tableRef == scope),
        )
        .firstOrNull;
    if (existing != null) {
      select(existing.id);
      return existing;
    }
    final named = schema.isNotEmpty ? schema : database;
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: title ?? (named.isEmpty ? 'Diagram' : 'Diagram $named'),
      kind: TabKind.diagram,
      tableRef: scope,
      diagramFile: savedFile,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  /// Opens a document tab for collection [ref] (`ref.database` and
  /// `ref.table`). If already open, focuses it.
  EditorTab openCollection(String connectionId, TableRef ref) {
    final existing = state.tabs
        .where(
          (t) =>
              t.isCollection &&
              t.connectionId == connectionId &&
              t.tableRef == ref,
        )
        .firstOrNull;
    if (existing != null) {
      select(existing.id);
      return existing;
    }
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: ref.table,
      kind: TabKind.collection,
      tableRef: ref,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  EditorTab openGridFs(String connectionId, TableRef bucket) {
    final existing = state.tabs
        .where(
          (tab) =>
              tab.isGridFs &&
              tab.connectionId == connectionId &&
              tab.tableRef == bucket,
        )
        .firstOrNull;
    final tab =
        existing ??
        restoreTab(
          connectionId: connectionId,
          kind: TabKind.gridFs,
          title: bucket.table,
          tableRef: bucket,
        );
    select(tab.id);
    return tab;
  }

  /// Opens a mock data tab for [targets]; without targets, the connection's
  /// existing mock data tab is focused if there is one.
  EditorTab openMockData(
    String connectionId, {
    List<TableRef> targets = const [],
  }) {
    final existing = state.tabs
        .where(
          (t) =>
              t.isMockData &&
              t.connectionId == connectionId &&
              (targets.isEmpty || _sameTargets(t.mockTargets, targets)),
        )
        .firstOrNull;
    if (existing != null) {
      select(existing.id);
      return existing;
    }
    final named = targets.length == 1 ? ': ${targets.single.table}' : '';
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: 'Mock data$named',
      kind: TabKind.mockData,
      mockTargets: targets,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  bool _sameTargets(List<TableRef> a, List<TableRef> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  /// Opens a Mongo shell tab for [connectionId] and makes it active.
  EditorTab openShell(String connectionId, {String database = ''}) {
    final n = state.tabsFor(connectionId).where((t) => t.isShell).length + 1;
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: 'Shell $n',
      kind: TabKind.shell,
      shellDatabase: database,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  EditorTab openMongoSql(String connectionId, {required String database}) {
    final n = state.tabsFor(connectionId).where((t) => t.isMongoSql).length + 1;
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: 'SQL mode $n',
      kind: TabKind.mongoSql,
      shellDatabase: database,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  /// Opens or focuses the server monitor tab for [connectionId].
  EditorTab openMonitor(String connectionId, {String title = 'Monitor'}) {
    final existing = state.tabs
        .where((t) => t.isMonitor && t.connectionId == connectionId)
        .firstOrNull;
    if (existing != null) {
      select(existing.id);
      return existing;
    }
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: title,
      kind: TabKind.monitor,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  /// Opens or focuses the users and roles tab for [connectionId].
  EditorTab openRbac(String connectionId, {String title = 'Users and roles'}) {
    final existing = state.tabs
        .where((t) => t.isRbac && t.connectionId == connectionId)
        .firstOrNull;
    if (existing != null) {
      select(existing.id);
      return existing;
    }
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: title,
      kind: TabKind.rbac,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  /// Opens the one task manager tab, or returns the existing one.
  EditorTab openTaskManager(String connectionId, {String title = 'Tasks'}) {
    final existing = state.tabs.where((t) => t.isTaskManager).firstOrNull;
    if (existing != null) {
      select(existing.id);
      return existing;
    }
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: title,
      kind: TabKind.taskManager,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  /// Opens the one compare tab, or returns the existing one.
  EditorTab openCompare(String connectionId, {String title = 'Compare'}) {
    final existing = state.tabs.where((t) => t.isCompare).firstOrNull;
    if (existing != null) {
      select(existing.id);
      return existing;
    }
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: title,
      kind: TabKind.compare,
    );
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: {...state.activeByConnection, connectionId: tab.id},
    );
    return tab;
  }

  /// Shows the saved diagram [file] in diagram tab [tabId], under [title].
  void bindDiagram(String tabId, FilePath? file, String title) =>
      _replace(tabId, (t) => t.withDiagramFile(file, title));

  /// Renames a tab, e.g. after it was saved as a workspace file.
  void retitle(String tabId, String title) {
    final i = state.tabs.indexWhere((t) => t.id == tabId);
    if (i < 0 || state.tabs[i].title == title) return;
    _replace(tabId, (t) => t.withTitle(title));
  }

  void _replace(String tabId, EditorTab Function(EditorTab) change) {
    final i = state.tabs.indexWhere((t) => t.id == tabId);
    if (i < 0) return;
    final renamed = change(state.tabs[i]);
    final live = _live.indexWhere((t) => t.id == tabId);
    if (live >= 0) _live[live] = renamed;
    state = EditorTabsState(
      tabs: [...state.tabs]..[i] = renamed,
      activeByConnection: state.activeByConnection,
    );
  }

  /// Opens a Query tab populated with SQL text.
  EditorTab openQueryWithSql(String connectionId, String sql) {
    final tab = open(connectionId);
    tab.controller.text = sql;
    return tab;
  }

  /// Adds a tab read from a saved layout without changing the active tab.
  EditorTab restoreTab({
    required String connectionId,
    required TabKind kind,
    required String title,
    String shellDatabase = '',
    TableRef? tableRef,
    FilePath? diagramFile,
  }) {
    final tab = EditorTab(
      id: 'tab-${++_seq}',
      connectionId: connectionId,
      title: title,
      kind: kind,
      shellDatabase: shellDatabase,
      tableRef: tableRef,
      diagramFile: diagramFile,
    );
    if (kind == TabKind.query) {
      ref.read(queryRunProvider(tab.id).notifier).bind(connectionId);
    }
    _live.add(tab);
    state = EditorTabsState(
      tabs: [...state.tabs, tab],
      activeByConnection: state.activeByConnection,
    );
    return tab;
  }

  /// Closes a tab: cancels its statement, closes its session and results.
  void close(String tabId) {
    final tab = state.tabs.where((t) => t.id == tabId).firstOrNull;
    if (tab == null) return;
    final remaining = [
      for (final t in state.tabs)
        if (t.id != tabId) t,
    ];
    final successor = closeSuccessor?.call(tab.connectionId, tabId);
    final active = Map.of(state.activeByConnection);
    if (active[tab.connectionId] == tabId) {
      final siblings = [
        for (final t in remaining)
          if (t.connectionId == tab.connectionId) t,
      ];
      if (siblings.isEmpty) {
        active.remove(tab.connectionId);
      } else {
        active[tab.connectionId] = successor ?? siblings.last.id;
      }
    }
    state = EditorTabsState(tabs: remaining, activeByConnection: active);
    ref.invalidate(queryRunProvider(tabId));
    ref.invalidate(assistantPanelProvider(tabId));
    if (tab.isCompare) {
      ref.invalidate(compareControllerProvider(tabId));
      ref.invalidate(dataCompareControllerProvider(tabId));
    }
    if (tab.isDashboard) {
      // Disposing the scheduler cancels runs in flight and closes its sessions.
      ref.invalidate(refreshSchedulerProvider(tabId));
      ref.invalidate(tileRunnerProvider(tabId));
      ref.invalidate(dashboardControllerProvider(tabId));
      ref.invalidate(dashboardLayoutProvider(tabId));
    }
    // The editor widget may still be in the tree for this frame.
    _live.remove(tab);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => tab.controller.dispose(),
    );
  }

  /// Makes [tabId] the active tab of its connection.
  void select(String tabId) {
    final tab = state.tabs.where((t) => t.id == tabId).firstOrNull;
    if (tab == null) return;
    state = EditorTabsState(
      tabs: state.tabs,
      activeByConnection: {
        ...state.activeByConnection,
        tab.connectionId: tabId,
      },
    );
  }

  /// Runs statements of the tab's text. [mode] selects the statement at the
  /// cursor or all of them; with a non-empty selection, a cursor run runs the
  /// selection instead.
  Future<void> run(String tabId, ExecuteMode mode) async {
    final tab = state.tabs.where((t) => t.id == tabId).firstOrNull;
    if (tab == null) return;
    final c = tab.controller;
    final text = c.text;
    final lines = [
      for (var i = 0; i < c.codeLines.length; i++) c.codeLines[i].text,
    ];
    final sel = c.selection;
    final start = offsetOfPosition(lines, sel.startIndex, sel.startOffset);
    final end = offsetOfPosition(lines, sel.endIndex, sel.endOffset);
    var effective = mode;
    TextSpanRange? range;
    if (mode == ExecuteMode.statementAtCursor && end > start) {
      effective = ExecuteMode.selection;
    }
    if (effective == ExecuteMode.selection) range = TextSpanRange(start, end);
    await ref
        .read(queryRunProvider(tabId).notifier)
        .run(
          text: text,
          cursorOffset: offsetOfPosition(
            lines,
            sel.extentIndex,
            sel.extentOffset,
          ),
          mode: effective,
          selection: range,
        );
  }

  /// Cancels the tab's running statement.
  Future<void> cancel(String tabId) =>
      ref.read(queryRunProvider(tabId).notifier).cancel();
}

/// All editor tabs.
final editorTabsProvider = NotifierProvider<EditorTabs, EditorTabsState>(
  EditorTabs.new,
);
