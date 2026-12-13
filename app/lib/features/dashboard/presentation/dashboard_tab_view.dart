import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/application/editor_tabs.dart';
import '../../editor/application/tab_visibility.dart';
import '../application/dashboard_controller.dart';
import '../application/refresh_scheduler.dart';
import '../domain/dashboard_models.dart';
import '../domain/layout_engine.dart';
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
  LayoutHistory _history = LayoutHistory();
  String? _selectedTileId;
  bool _editMode = false;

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
      (_, visible) => _afterBuild(() => _scheduler.setTabVisible(visible)),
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
    super.dispose();
  }

  // Scheduler changes update a provider, which must not happen mid-build.
  void _afterBuild(VoidCallback change) => scheduleMicrotask(() {
    if (mounted) change();
  });

  void _onDashboardChanged(DashboardState? previous, DashboardState next) {
    if (next.phase != DashboardPhase.ready) return;
    final reloaded =
        previous?.phase != DashboardPhase.ready ||
        previous?.savedHash != next.savedHash && !next.dirty;
    _history = _history.sync(next.dashboard.tiles, clearHistory: reloaded);
    if (reloaded && next.dashboard.tiles.isEmpty) _editMode = true;
    if (previous?.dashboard != next.dashboard ||
        previous?.rootId != next.rootId ||
        previous?.phase != next.phase) {
      _afterBuild(
        () => _scheduler.configure(next.dashboard, rootId: next.rootId),
      );
    }
  }

  void _applyLayout(LayoutHistory next) {
    setState(() => _history = next);
    ref.read(dashboardControllerProvider(_id).notifier).setTiles(next.current);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dashboardControllerProvider(_id));
    final refresh = ref.watch(refreshSchedulerProvider(_id));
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashboardToolbar(
          tab: widget.tab,
          state: state,
          refresh: refresh,
          onAddTile: () => unawaited(addTileFlow(context, ref, widget.tab)),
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
              for (final e in refresh.tiles.entries) e.key: _runState(e.value),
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
            editMode: _editMode && state.canEdit,
            selectedTileId: _selectedTileId,
            onSelectTile: (id) => setState(() => _selectedTileId = id),
            onMoveTile: (id, x, y) =>
                _applyLayout(_history.move(id, x: x, y: y)),
            onResizeTile: (id, w, h) =>
                _applyLayout(_history.resize(id, w: w, h: h)),
            onRemoveTile: (id) => _applyLayout(_history.remove(id)),
            onEditTile: (tile) =>
                unawaited(editTileFlow(context, ref, _id, tile)),
            onRefreshTile: (id) => unawaited(scheduler.refreshTile(id)),
            onCopyTileImage: (_, boundary) =>
                unawaited(copyTileImageFlow(context, ref, boundary)),
            canUndo: _history.canUndo,
            canRedo: _history.canRedo,
            onUndo: () => _applyLayout(_history.undo()),
            onRedo: () => _applyLayout(_history.redo()),
            onEditModeChanged: state.canEdit
                ? (on) => setState(() => _editMode = on)
                : null,
          ),
        ),
      ],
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
