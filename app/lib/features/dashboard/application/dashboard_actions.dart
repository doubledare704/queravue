import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../../shared/shortcuts.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../editor/application/query_run.dart';
import '../presentation/dashboard_flows.dart';
import 'dashboard_controller.dart';
import 'dashboard_layout.dart';
import 'dashboard_tab_opener.dart';

EditorTab? _activeTab(ActionWatch watch) =>
    watch(editorTabsProvider).activeFor(watch(selectedConnectionProvider));

String? activeDashboardTabId(ActionWatch watch) {
  if (!watch(dashboardsAvailableProvider)) return null;
  final tab = _activeTab(watch);
  return tab != null && tab.isDashboard ? tab.id : null;
}

String? _editableDashboardId(ActionWatch watch) {
  final id = activeDashboardTabId(watch);
  return id != null && watch(dashboardControllerProvider(id)).canEdit
      ? id
      : null;
}

bool _layoutCan(ActionWatch watch, bool Function(DashboardLayoutState) can) {
  final id = _editableDashboardId(watch);
  return id != null && can(watch(dashboardLayoutProvider(id)));
}

void _onEditableLayout(
  WidgetRef ref,
  void Function(DashboardLayoutNotifier) change,
) {
  final id = _editableDashboardId(ref.read);
  if (id != null) change(ref.read(dashboardLayoutProvider(id).notifier));
}

bool canSaveActiveDashboard(ActionWatch watch) {
  final id = activeDashboardTabId(watch);
  return id != null && watch(dashboardControllerProvider(id)).canSave;
}

EditorTab? _activeQueryTab(ActionWatch watch) {
  if (!watch(dashboardsAvailableProvider)) return null;
  final tab = _activeTab(watch);
  return tab != null && tab.isQuery ? tab : null;
}

bool _activeResultCanChart(ActionWatch watch) {
  final tab = _activeQueryTab(watch);
  if (tab == null) return false;
  final active = watch(queryRunProvider(tab.id)).active;
  return active != null && active.resultId != null && active.hasRows;
}

List<AppAction> dashboardActions() => [
  AppAction(
    id: 'dashboard.new',
    title: 'New dashboard…',
    subtitle: 'Empty, or from a starter',
    category: ActionCategory.workspace,
    defaultChord: const KeyChord(
      LogicalKeyboardKey.keyD,
      primary: true,
      alt: true,
    ),
    hideWhenDisabled: true,
    enabledWhen: (watch) => watch(dashboardsAvailableProvider),
    run: (context, ref) async {
      await newDashboardFlow(context, ref);
    },
  ),
  AppAction(
    id: 'dashboard.refresh',
    title: 'Refresh dashboard',
    subtitle: 'Run every tile of the active dashboard now',
    category: ActionCategory.view,
    defaultChord: const KeyChord(LogicalKeyboardKey.f5),
    hideWhenDisabled: true,
    enabledWhen: (watch) => activeDashboardTabId(watch) != null,
    run: (_, ref) async {
      final id = activeDashboardTabId(ref.read);
      if (id != null) await refreshDashboard(ref, id);
    },
  ),
  AppAction(
    id: 'dashboard.toggleAutoRefresh',
    title: 'Toggle auto-refresh',
    subtitle: 'Turn the active dashboard\'s refresh interval off or on',
    category: ActionCategory.view,
    defaultChord: const KeyChord(LogicalKeyboardKey.f5, shift: true),
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final id = activeDashboardTabId(watch);
      return id != null && watch(dashboardControllerProvider(id)).canEdit;
    },
    run: (_, ref) async {
      final id = activeDashboardTabId(ref.read);
      if (id != null) toggleAutoRefresh(ref, id);
    },
  ),
  AppAction(
    id: 'dashboard.undoLayout',
    title: 'Undo layout change',
    subtitle: '${primaryLabel}Z in a dashboard in edit mode',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) => _layoutCan(watch, (s) => s.canUndo),
    run: (_, ref) async => _onEditableLayout(ref, (l) => l.undo()),
  ),
  AppAction(
    id: 'dashboard.redoLayout',
    title: 'Redo layout change',
    subtitle: '⇧${primaryLabel}Z in a dashboard in edit mode',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) => _layoutCan(watch, (s) => s.canRedo),
    run: (_, ref) async => _onEditableLayout(ref, (l) => l.redo()),
  ),
  AppAction(
    id: 'dashboard.chartResult',
    title: 'Chart this result',
    subtitle: 'A tile from the active result, without running it again',
    category: ActionCategory.editor,
    hideWhenDisabled: true,
    enabledWhen: _activeResultCanChart,
    run: (context, ref) async {
      final tab = _activeQueryTab(ref.read);
      if (tab != null) await chartResultFlow(context, ref, tab.id);
    },
  ),
  AppAction(
    id: 'dashboard.saveAsTile',
    title: 'Save as tile to dashboard…',
    subtitle: 'The active SQL editor as a dashboard tile',
    category: ActionCategory.editor,
    hideWhenDisabled: true,
    enabledWhen: (watch) => _activeQueryTab(watch) != null,
    run: (context, ref) async {
      final tab = _activeQueryTab(ref.read);
      if (tab != null) await saveEditorAsTileFlow(context, ref, tab);
    },
  ),
];
