import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/core_supervisor.dart';
import '../../connections/application/connections_controller.dart';
import '../../core_status/core_status_controller.dart';
import '../../diagram/application/saved_diagram_opener.dart'
    show ProviderReader;
import '../../editor/application/editor_tabs.dart';
import '../../editor/application/layout_persistence.dart';
import '../../explain/application/plan_file_opener.dart'
    show fileTabHostConnection;
import '../../workspace/application/tab_files.dart';
import '../../workspace/application/workspace_controller.dart';
import '../../workspace/domain/workspace_models.dart';
import '../domain/dashboard_models.dart';
import 'dashboard_controller.dart';

final dashboardsAvailableProvider = Provider<bool>((ref) {
  final status = ref.watch(coreStatusProvider);
  return status is CoreConnected &&
      status.info.capabilities.contains('dashboards');
});

bool isDashboardPath(FilePath file) =>
    file.path.endsWith(DashboardLimits.fileSuffix);

String dashboardTabTitle(String path) {
  final name = path.split('/').last;
  return name.endsWith(DashboardLimits.fileSuffix)
      ? name.substring(0, name.length - DashboardLimits.fileSuffix.length)
      : name;
}

/// [name] as a dashboard path inside [dir], with the file suffix added.
String dashboardPathFor(String dir, String name) {
  final trimmed = name.trim().replaceAll(RegExp(r'^/+'), '');
  final file = trimmed.endsWith(DashboardLimits.fileSuffix)
      ? trimmed
      : '$trimmed${DashboardLimits.fileSuffix}';
  return dir.isEmpty ? file : '$dir/$file';
}

List<EditorTab> openDashboardTabs(ProviderReader read) => [
  for (final t in read(editorTabsProvider).tabs)
    if (t.isDashboard) t,
];

Future<OpenOutcome> openDashboardFile(
  ProviderReader read,
  FilePath file,
) async {
  final shown = openDashboardTabs(read).where((t) {
    final s = read(dashboardControllerProvider(t.id));
    return s.rootId == file.root && s.path == file.path;
  }).firstOrNull;
  if (shown != null) {
    _show(read, shown);
    return Opened(shown.id);
  }
  final tab = await _newDashboardTab(read, dashboardTabTitle(file.path));
  if (tab == null) return _noHost;
  final loaded = await read(dashboardControllerProvider(tab.id).notifier)
      .load(file.root, file.path);
  if (!loaded) {
    final error = read(dashboardControllerProvider(tab.id)).loadError;
    read(editorTabsProvider.notifier).close(tab.id);
    return OpenFailed(error?.message ?? 'The dashboard could not be opened.');
  }
  read(layoutPersistenceProvider).changed();
  return Opened(tab.id);
}

/// Writes an empty dashboard to [path] in [rootId] and opens it. An existing
/// file is never overwritten.
Future<OpenOutcome> createEmptyDashboard(
  ProviderReader read, {
  required String rootId,
  required String path,
}) async {
  final title = dashboardTabTitle(path);
  final tab = await _newDashboardTab(read, title);
  if (tab == null) return _noHost;
  final controller = read(dashboardControllerProvider(tab.id).notifier)
    ..initNew(rootId: rootId, path: path, title: title);
  final outcome = await controller.save();
  final failure = switch (outcome) {
    DashboardSaveSaved() => null,
    DashboardSaveConflict() => 'A file named $path already exists.',
    DashboardSaveFailed(:final failure) => failure.message,
  };
  if (failure != null) {
    read(editorTabsProvider.notifier).close(tab.id);
    return OpenFailed(failure);
  }
  _refreshTree(read);
  read(layoutPersistenceProvider).changed();
  return Opened(tab.id);
}

/// Writes a starter's saved queries and dashboard into [rootId] and opens it.
Future<OpenOutcome> createStarterDashboard(
  ProviderReader read, {
  required String starterId,
  required String connectionId,
  required String rootId,
  String folder = '',
}) async {
  final tab = await _newDashboardTab(read, starterId);
  if (tab == null) return _noHost;
  final controller = read(dashboardControllerProvider(tab.id).notifier);
  final created = await controller.createFromStarter(
    starterId: starterId,
    connectionId: connectionId,
    rootId: rootId,
    folder: folder,
  );
  if (!created) {
    final error = read(dashboardControllerProvider(tab.id)).loadError;
    read(editorTabsProvider.notifier).close(tab.id);
    return OpenFailed(error?.message ?? 'The starter could not be created.');
  }
  read(editorTabsProvider.notifier).retitle(
    tab.id,
    dashboardTabTitle(read(dashboardControllerProvider(tab.id)).path),
  );
  _refreshTree(read);
  read(layoutPersistenceProvider).changed();
  return Opened(tab.id);
}

/// Adds [tile] under the last tile of dashboard tab [tabId] and shows it.
DashboardTile? addTileToDashboard(
  ProviderReader read,
  String tabId,
  DashboardTile tile,
) {
  final controller = read(dashboardControllerProvider(tabId).notifier);
  final added = controller.addTile(
    tile.copyWith(id: '', layout: controller.nextTileLayout()),
  );
  final tab = read(editorTabsProvider).tabs.where((t) => t.id == tabId);
  if (tab.isNotEmpty) _show(read, tab.first);
  return added;
}

const _noHost = OpenFailed(
  'Add a connection first: dashboard tabs open in its tab bar.',
);

Future<EditorTab?> _newDashboardTab(ProviderReader read, String title) async {
  final host = await fileTabHostConnection(read);
  if (host == null) return null;
  final tab = read(editorTabsProvider.notifier)
      .restoreTab(connectionId: host, kind: TabKind.dashboard, title: title);
  _show(read, tab);
  return tab;
}

void _show(ProviderReader read, EditorTab tab) {
  read(selectedConnectionProvider.notifier).select(tab.connectionId);
  read(editorTabsProvider.notifier).select(tab.id);
}

void _refreshTree(ProviderReader read) =>
    unawaited(read(workspaceProvider.notifier).refresh());
