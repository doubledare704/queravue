import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/shortcuts.dart';
import '../../editor/application/editor_tabs.dart';
import '../../editor/application/tab_visibility.dart';
import '../application/dashboard_controller.dart';
import '../application/dashboard_layout.dart';
import '../application/refresh_scheduler.dart';
import '../domain/dashboard_models.dart';
import 'dashboard_flows.dart';
import 'dashboard_toolbar.dart';
import 'grid/dashboard_grid_canvas.dart';

/// A dashboard file in an editor tab. Tiles refresh only while the tab is on
/// screen and the window has focus.
class DashboardTabView extends ConsumerStatefulWidget {
  const DashboardTabView({super.key, required this.tab});

  final EditorTab tab;

  @override
  ConsumerState<DashboardTabView> createState() => _DashboardTabViewState();
}

class _DashboardTabViewState extends ConsumerState<DashboardTabView> {
  late final AppLifecycleListener _lifecycle;
  late final RefreshScheduler _schedulerAtMount;
  final _focus = FocusNode(debugLabel: 'dashboard-tab');
  String? _selectedTileId;

  String get _id => widget.tab.id;

  RefreshScheduler get _scheduler =>
      ref.read(refreshSchedulerProvider(_id).notifier).scheduler;

  @override
  void initState() {
    super.initState();
    _schedulerAtMount = _scheduler;
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) => _afterBuild(
        () => _scheduler.setWindowFocused(s == AppLifecycleState.resumed),
      ),
    );
    ref.listenManual(
      tabVisibleProvider(_id),
      (_, visible) => _afterBuild(() {
        _scheduler.setTabVisible(visible);
        if (visible) {
          _takeFocus();
        } else if (_focus.hasFocus) {
          _focus.unfocus();
        }
      }),
      fireImmediately: true,
    );
    ref.listenManual(
      dashboardControllerProvider(_id),
      _onDashboardChanged,
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    // Switching connections unmounts the view while the scheduler lives on.
    final scheduler = _schedulerAtMount;
    scheduleMicrotask(() => scheduler.setTabVisible(false));
    _lifecycle.dispose();
    _focus.dispose();
    super.dispose();
  }

  // Scheduler changes update a provider, which must not happen mid-build.
  void _afterBuild(VoidCallback change) => scheduleMicrotask(() {
    if (mounted) change();
  });

  // Tabs stay mounted in an IndexedStack, so a hidden tab would otherwise
  // keep focus and take keys meant for the one on screen.
  // A closing dialog hands focus back to the previous tab's editor a frame
  // later, so ask again after the next two frames.
  void _takeFocus({int retries = 2}) {
    if (!_focus.hasFocus) _focus.requestFocus();
    if (retries == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(tabVisibleProvider(_id))) {
        _takeFocus(retries: retries - 1);
      }
    });
  }

  void _onDashboardChanged(DashboardState? previous, DashboardState next) {
    if (next.phase != DashboardPhase.ready) return;
    if (previous?.dashboard != next.dashboard ||
        previous?.rootId != next.rootId ||
        previous?.phase != next.phase) {
      _afterBuild(
        () => _scheduler.configure(next.dashboard, rootId: next.rootId),
      );
    }
  }

  Future<void> _removeTile(String id) async {
    final tile = ref
        .read(dashboardControllerProvider(_id))
        .dashboard
        .tiles
        .where((t) => t.id == id)
        .firstOrNull;
    if (tile == null || !await confirmRemoveTile(context, tile)) return;
    if (!mounted) return;
    final history = ref.read(dashboardLayoutProvider(_id)).history;
    _layout.apply(history.remove(id));
  }

  DashboardLayoutNotifier get _layout =>
      ref.read(dashboardLayoutProvider(_id).notifier);

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dashboardControllerProvider(_id));
    final refresh = ref.watch(refreshSchedulerProvider(_id));
    final layout = ref.watch(dashboardLayoutProvider(_id));
    final history = layout.history;
    final cs = Theme.of(context).colorScheme;
    if (state.phase == DashboardPhase.loading ||
        state.phase == DashboardPhase.initial) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (state.phase == DashboardPhase.failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              state.loadError?.message ?? 'The dashboard could not be opened.',
              key: const Key('dashboard-load-error'),
              style: TextStyle(color: cs.error),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => unawaited(
                ref.read(dashboardControllerProvider(_id).notifier).reload(),
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    final scheduler = _scheduler;
    final editMode = layout.editMode && state.canEdit;
    return CallbackShortcuts(
      bindings: {
        if (editMode) ...{
          primaryShortcut(LogicalKeyboardKey.keyZ): _layout.undo,
          primaryShortcut(LogicalKeyboardKey.keyZ, shift: true): _layout.redo,
        },
      },
      child: Focus(
        focusNode: _focus,
        child: Listener(
          onPointerDown: (_) => _takeFocus(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DashboardToolbar(
                tab: widget.tab,
                state: state,
                refresh: refresh,
                onAddTile: () =>
                    unawaited(addTileFlow(context, ref, widget.tab)),
                onRefreshAll: () => unawaited(refreshDashboard(ref, _id)),
                onSave: () => unawaited(saveDashboardFlow(context, ref, _id)),
              ),
              if (state.showReadOnlyBanner)
                MaterialBanner(
                  key: const Key('dashboard-read-only'),
                  content: const Text(
                    'This dashboard uses a newer file format. It opened read-only.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: ref
                          .read(dashboardControllerProvider(_id).notifier)
                          .dismissReadOnlyBanner,
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              const Divider(height: 1),
              Expanded(
                child: DashboardGridCanvas(
                  key: Key('dashboard-canvas-$_id'),
                  tiles: state.dashboard.tiles,
                  tileStates: {
                    for (final e in refresh.tiles.entries)
                      e.key: _runState(e.value),
                  },
                  previousValues: {
                    for (final e in refresh.tiles.entries)
                      e.key: e.value.previousValue,
                  },
                  accumulatedPoints: {
                    for (final e in refresh.tiles.entries)
                      e.key: e.value.accumulatedPoints.isEmpty
                          ? null
                          : e.value.accumulatedPoints,
                  },
                  editMode: editMode,
                  selectedTileId: _selectedTileId,
                  onSelectTile: (id) => setState(() => _selectedTileId = id),
                  onMoveTile: (id, x, y) =>
                      _layout.apply(history.move(id, x: x, y: y)),
                  onResizeTile: (id, w, h) =>
                      _layout.apply(history.resize(id, w: w, h: h)),
                  onRemoveTile: (id) => unawaited(_removeTile(id)),
                  onEditTile: (tile) =>
                      unawaited(editTileFlow(context, ref, _id, tile)),
                  onRefreshTile: (id) => unawaited(scheduler.refreshTile(id)),
                  onCopyTileImage: (_, boundary) =>
                      unawaited(copyTileImageFlow(context, ref, boundary)),
                  canUndo: history.canUndo,
                  canRedo: history.canRedo,
                  onUndo: _layout.undo,
                  onRedo: _layout.redo,
                  onEditModeChanged: state.canEdit ? _layout.setEditMode : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

TileRunState _runState(TileRefreshState s) => TileRunState(
  phase: s.phase,
  data: s.data,
  error: s.error,
  lateCount: s.lateCount,
  consecutiveFailures: s.consecutiveFailures,
  lastRunAt: s.lastRunAt,
);
