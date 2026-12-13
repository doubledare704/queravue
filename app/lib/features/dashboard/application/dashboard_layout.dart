import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/layout_engine.dart';
import 'dashboard_controller.dart';

@immutable
class DashboardLayoutState {
  const DashboardLayoutState({required this.history, this.editMode = false});

  final LayoutHistory history;
  final bool editMode;

  bool get canUndo => editMode && history.canUndo;
  bool get canRedo => editMode && history.canRedo;
}

final dashboardLayoutProvider =
    NotifierProvider.family<
      DashboardLayoutNotifier,
      DashboardLayoutState,
      String
    >(DashboardLayoutNotifier.new);

/// Layout undo history and edit mode of one dashboard tab.
class DashboardLayoutNotifier extends Notifier<DashboardLayoutState> {
  DashboardLayoutNotifier(this.tabId);

  final String tabId;

  DashboardController get _controller =>
      ref.read(dashboardControllerProvider(tabId).notifier);

  @override
  DashboardLayoutState build() {
    ref.listen(dashboardControllerProvider(tabId), _onDashboardChanged);
    final initial = DashboardLayoutState(history: LayoutHistory());
    final current = ref.read(dashboardControllerProvider(tabId));
    return current.phase == DashboardPhase.ready
        ? _synced(initial, current, reloaded: true)
        : initial;
  }

  void _onDashboardChanged(DashboardState? previous, DashboardState next) {
    if (next.phase != DashboardPhase.ready) return;
    final reloaded =
        previous?.phase != DashboardPhase.ready ||
        previous?.savedHash != next.savedHash && !next.dirty;
    state = _synced(state, next, reloaded: reloaded);
  }

  static DashboardLayoutState _synced(
    DashboardLayoutState layout,
    DashboardState dashboard, {
    required bool reloaded,
  }) {
    final tiles = dashboard.dashboard.tiles;
    return DashboardLayoutState(
      history: layout.history.sync(tiles, clearHistory: reloaded),
      editMode: layout.editMode || reloaded && tiles.isEmpty,
    );
  }

  void setEditMode(bool on) =>
      state = DashboardLayoutState(history: state.history, editMode: on);

  void apply(LayoutHistory next) {
    state = DashboardLayoutState(history: next, editMode: state.editMode);
    _controller.setTiles(next.current);
  }

  void undo() {
    if (state.canUndo) apply(state.history.undo());
  }

  void redo() {
    if (state.canRedo) apply(state.history.redo());
  }
}
