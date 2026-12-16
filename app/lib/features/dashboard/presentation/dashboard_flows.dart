import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../editor/application/query_run.dart';
import '../../editor/data/query_repository.dart';
import '../../editor/domain/query_models.dart';
import '../../grid/application/result_window.dart';
import '../../workspace/application/tab_files.dart';
import '../../workspace/application/workspace_controller.dart';
import '../../workspace/domain/workspace_models.dart';
import '../../workspace/presentation/workspace_dialogs.dart';
import '../application/dashboard_controller.dart';
import '../application/dashboard_tab_opener.dart';
import '../application/refresh_scheduler.dart';
import '../application/tile_prefill.dart';
import '../application/tile_runner.dart';
import '../data/image_clipboard.dart';
import '../domain/dashboard_models.dart';
import 'charts/dashboard_chart.dart' show tileImageCapture;
import 'editor/tile_editor.dart';
import 'new_dashboard_dialog.dart';

const draftTileEditorId = 'tile-draft';

void _say(BuildContext context, String message) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));

/// Asks for a name and a workspace folder (or a starter) and opens the new
/// dashboard. Returns its tab id.
Future<String?> newDashboardFlow(
  BuildContext context,
  WidgetRef ref, {
  FilePath? dir,
  String? onlyRoot,
}) async {
  await ref.read(workspaceProvider.notifier).ensureLoaded();
  if (!context.mounted) return null;
  final roots = [
    for (final r in ref.read(workspaceProvider).roots)
      if (onlyRoot == null || r.id == onlyRoot) r,
  ];
  if (roots.isEmpty) {
    _say(context, 'No workspace folder is available.');
    return null;
  }
  final req = await showNewDashboardDialog(
    context,
    roots: roots,
    rootId: dir?.root,
    dir: dir?.path ?? '',
  );
  if (req == null || !context.mounted) return null;
  final starter = req.starter;
  final out = starter == null
      ? await createEmptyDashboard(
          ref.read,
          rootId: req.rootId,
          path: dashboardPathFor(req.dir, req.name),
        )
      : await createStarterDashboard(
          ref.read,
          starterId: starter.id,
          connectionId: req.connectionId,
          rootId: req.rootId,
          folder: req.dir,
        );
  switch (out) {
    case Opened(:final tabId):
      return tabId;
    case OpenFailed(:final message):
      if (context.mounted) _say(context, message);
      return null;
  }
}

/// Opens the tile editor prefilled with [tile], then adds the result to a
/// dashboard the user picks.
Future<void> saveAsTileFlow(
  BuildContext context,
  WidgetRef ref, {
  required DashboardTile tile,
  String? savedQueryRoot,
  pb.ChartData? preview,
}) async {
  await ref.read(workspaceProvider.notifier).ensureLoaded();
  if (!context.mounted) return;
  final rootId =
      savedQueryRoot ?? ref.read(workspaceProvider).roots.firstOrNull?.id ?? '';
  ref.read(tileRunnerProvider(draftTileEditorId).notifier).clearPreview();
  final edited = await showTileEditorDialog(
    context,
    initialTile: tile,
    rootId: rootId,
    dashboardId: draftTileEditorId,
    defaultConnection: tile.source.connection,
    initialPreviewData: preview,
  );
  ref.invalidate(tileRunnerProvider(draftTileEditorId));
  if (edited == null || !context.mounted) return;
  final onlyRoot = edited.source.query is SavedQuerySource && rootId.isNotEmpty
      ? rootId
      : null;
  final tabId = await _pickDashboard(context, ref, onlyRoot);
  if (tabId == null || !context.mounted) return;
  if (addTileToDashboard(ref.read, tabId, edited) == null) {
    final error = ref.read(dashboardControllerProvider(tabId)).saveError;
    _say(context, error?.message ?? 'The tile could not be added.');
  }
}

/// A dashboard to add a tile to: an open one, or a new one. A tile on a saved
/// query only fits dashboards in the query's workspace folder.
Future<String?> _pickDashboard(
  BuildContext context,
  WidgetRef ref,
  String? onlyRoot,
) async {
  final open = [
    for (final t in openDashboardTabs(ref.read))
      if (ref.read(dashboardControllerProvider(t.id)).canEdit &&
          (onlyRoot == null ||
              ref.read(dashboardControllerProvider(t.id)).rootId == onlyRoot))
        t,
  ];
  if (open.isEmpty) return newDashboardFlow(context, ref, onlyRoot: onlyRoot);
  const newOne = '';
  final picked = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      key: const Key('pick-dashboard-dialog'),
      title: const Text('Add tile to dashboard'),
      children: [
        for (final t in open)
          SimpleDialogOption(
            key: Key('pick-dashboard-${t.id}'),
            onPressed: () => Navigator.pop(ctx, t.id),
            child: Text(t.title),
          ),
        SimpleDialogOption(
          key: const Key('pick-dashboard-new'),
          onPressed: () => Navigator.pop(ctx, newOne),
          child: const Text('New dashboard…'),
        ),
      ],
    ),
  );
  if (picked != newOne || !context.mounted) return picked;
  return newDashboardFlow(context, ref, onlyRoot: onlyRoot);
}

/// "Chart this result": the active result of query tab [tabId], read from the
/// spool without a re-run.
Future<void> chartResultFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
) async {
  final tab = ref
      .read(editorTabsProvider)
      .tabs
      .where((t) => t.id == tabId)
      .firstOrNull;
  final run = ref.read(queryRunProvider(tabId));
  final active = run.active;
  final resultId = active?.resultId;
  if (tab == null || active == null || resultId == null) return;
  final pb.ChartData data;
  try {
    data = await spooledResultChartData(
      ref.read(queryRepositoryProvider),
      resultId: resultId,
      columns: ref.read(resultWindowProvider(resultId)).columns,
    );
  } on QueryException catch (e) {
    if (context.mounted) _say(context, e.message);
    return;
  }
  if (!context.mounted) return;
  final sql = run.statementTextOf(active.index) ?? '';
  await saveAsTileFlow(
    context,
    ref,
    tile: prefilledTile(
      connection: tab.connectionId,
      query: InlineQuerySource(sql),
      data: data,
    ),
    preview: data,
  );
}

/// "Save as tile to dashboard…" from a SQL editor: its saved file when the
/// buffer matches it, else its selection or text.
Future<void> saveEditorAsTileFlow(
  BuildContext context,
  WidgetRef ref,
  EditorTab tab,
) {
  final file = ref.read(tabFileProvider(tab.id));
  final saved =
      file != null && file.file.path.endsWith('.sql') && !isTabDirty(tab, file)
      ? file.file
      : null;
  final selected = tab.controller.selectedText;
  return saveAsTileFlow(
    context,
    ref,
    tile: prefilledTile(
      connection: tab.connectionId,
      query: saved != null
          ? SavedQuerySource(saved.path)
          : InlineQuerySource(
              selected.trim().isNotEmpty ? selected : tab.controller.text,
            ),
      title: saved?.name ?? '',
    ),
    savedQueryRoot: saved?.root,
  );
}

/// "Save as tile to dashboard…" on a saved query in the workspace tree.
Future<void> saveQueryFileAsTileFlow(
  BuildContext context,
  WidgetRef ref,
  FilePath file, {
  FileMeta meta = const FileMeta(),
}) => saveAsTileFlow(
  context,
  ref,
  tile: prefilledTile(
    connection: meta.connection.isNotEmpty
        ? meta.connection
        : ref.read(selectedConnectionProvider) ?? '',
    query: SavedQuerySource(file.path),
    title: meta.title.isNotEmpty ? meta.title : file.name,
  ),
  savedQueryRoot: file.root,
);

Future<void> addTileFlow(
  BuildContext context,
  WidgetRef ref,
  EditorTab tab,
) async {
  final state = ref.read(dashboardControllerProvider(tab.id));
  final tile = await showTileEditorDialog(
    context,
    rootId: state.rootId,
    dashboardId: tab.id,
    defaultConnection: tab.connectionId,
  );
  if (tile != null) addTileToDashboard(ref.read, tab.id, tile);
}

Future<void> editTileFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
  DashboardTile tile,
) async {
  final state = ref.read(dashboardControllerProvider(tabId));
  final edited = await showTileEditorDialog(
    context,
    initialTile: tile,
    rootId: state.rootId,
    dashboardId: tabId,
    readOnly: !state.canEdit,
  );
  if (edited != null) {
    ref.read(dashboardControllerProvider(tabId).notifier).updateTile(edited);
  }
}

Future<void> saveDashboardFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
) async {
  final controller = ref.read(dashboardControllerProvider(tabId).notifier);
  var out = await controller.save();
  if (out is DashboardSaveConflict && context.mounted) {
    final choice = await showConflictDialog(
      context,
      deleted: out.conflict.deletedOnDisk,
      name: ref.read(dashboardControllerProvider(tabId)).path,
    );
    if (choice == ConflictChoice.reload) {
      await controller.reload();
      return;
    }
    if (choice == null) return;
    out = await controller.keepMine();
  }
  if (out is DashboardSaveFailed && context.mounted) {
    _say(context, 'Save failed: ${out.failure.message}');
  }
}

Future<bool> confirmRemoveTile(BuildContext context, DashboardTile tile) async {
  final remove = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Remove "${tile.title}"?'),
      content: const Text('Undo brings it back.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('dashboard-remove-confirm'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  return remove ?? false;
}

Future<void> closeTabFlow(
  BuildContext context,
  WidgetRef ref,
  EditorTab tab,
) async {
  void close() => ref.read(editorTabsProvider.notifier).close(tab.id);
  final state = tab.isDashboard
      ? ref.read(dashboardControllerProvider(tab.id))
      : null;
  if (state == null || !state.isDirty || !state.canEdit) return close();
  final choice = await showDialog<_CloseChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Save changes to ${tab.title}?'),
      content: const Text(
        'Unsaved changes are lost if you close without saving.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('dashboard-close-discard'),
          onPressed: () => Navigator.pop(ctx, _CloseChoice.discard),
          child: const Text('Discard'),
        ),
        FilledButton(
          key: const Key('dashboard-close-save'),
          onPressed: () => Navigator.pop(ctx, _CloseChoice.save),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (choice == null) return;
  if (choice == _CloseChoice.save) {
    if (!context.mounted) return;
    await saveDashboardFlow(context, ref, tab.id);
    if (ref.read(dashboardControllerProvider(tab.id)).isDirty) return;
  }
  close();
}

enum _CloseChoice { save, discard }

Future<void> refreshDashboard(WidgetRef ref, String tabId) =>
    ref.read(refreshSchedulerProvider(tabId).notifier).scheduler.refreshAll();

/// Off when on; when off, back to the saved interval, else 30 s.
void toggleAutoRefresh(WidgetRef ref, String tabId) {
  final state = ref.read(dashboardControllerProvider(tabId));
  final current = state.dashboard.refreshIntervalSeconds;
  final saved = state.savedDashboard?.refreshIntervalSeconds ?? 0;
  final minimum = ref.read(refreshSchedulerProvider(tabId)).minRefreshSeconds;
  final next = current > 0 ? 0 : (saved > 0 ? saved : 30);
  ref
      .read(dashboardControllerProvider(tabId).notifier)
      .setRefreshInterval(next == 0 ? 0 : (next < minimum ? minimum : next));
}

Future<void> copyTileImageFlow(
  BuildContext context,
  WidgetRef ref,
  RenderRepaintBoundary boundary,
) async {
  final ratio = MediaQuery.devicePixelRatioOf(context);
  // The button's ink marks the tile dirty; capture once it has been painted.
  tileImageCapture.value = true;
  ByteData? bytes;
  try {
    await WidgetsBinding.instance.endOfFrame;
    if (!boundary.attached) return;
    final image = await boundary.toImage(pixelRatio: ratio);
    bytes = await image
        .toByteData(format: ui.ImageByteFormat.png)
        .whenComplete(image.dispose);
  } finally {
    tileImageCapture.value = false;
  }
  if (bytes == null) return;
  final copied = await ref
      .read(imageClipboardProvider)
      .writePng(bytes.buffer.asUint8List());
  if (context.mounted) {
    _say(
      context,
      copied
          ? 'Tile copied as PNG.'
          : 'Copying images is not available on this platform.',
    );
  }
}
