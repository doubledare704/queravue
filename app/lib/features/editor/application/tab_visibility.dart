import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/panes/pane_sizes.dart';
import '../../connections/application/connections_controller.dart';
import '../../keyvalue/application/key_value_actions.dart';
import '../../monitor/application/monitor_capabilities.dart';
import 'editor_layout_controller.dart';
import 'editor_tabs.dart';

/// Whether tab [tabId] is on screen: its connection is selected and the tab is
/// the active one of a shown editor group.
final tabVisibleProvider = Provider.family<bool, String>((ref, tabId) {
  final tabs = ref.watch(editorTabsProvider);
  final tab = tabs.tabs.where((t) => t.id == tabId).firstOrNull;
  if (tab == null) return false;
  final connectionId = tab.connectionId;
  final selectedConn = ref.watch(selectedConnectionProvider);
  if (selectedConn != null && selectedConn != connectionId) return false;
  if (ref.watch(hasKeyValueProvider(connectionId))) {
    if (ref.watch(keyValueShowingWorkspaceProvider(connectionId))) {
      return false;
    }
    return tabs.activeFor(connectionId)?.id == tabId;
  }
  final layout = ref.watch(editorLayoutProvider).of(connectionId);
  if (layout.groups.isEmpty) {
    return tabs.activeFor(connectionId)?.id == tabId;
  }
  final maximized = ref.watch(
    paneSizesProvider.select((p) => p.editorMaximized),
  );
  if (maximized) {
    final focused = layout.focused.clamp(0, layout.groups.length - 1);
    return layout.groups[focused].activeId == tabId;
  }
  return layout.groups.any((g) => g.activeId == tabId);
});
