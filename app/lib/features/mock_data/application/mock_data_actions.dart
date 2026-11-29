import 'package:flutter/services.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../presentation/mock_data_flows.dart';
import 'mock_data_controller.dart';
import 'mock_data_support.dart';

EditorTab? _activeTab(ActionWatch watch) =>
    watch(editorTabsProvider).activeFor(watch(selectedConnectionProvider));

EditorTab? _activeMockTab(ActionWatch watch) {
  final tab = _activeTab(watch);
  return tab != null && tab.isMockData ? tab : null;
}

KeyChord _chord(LogicalKeyboardKey key) =>
    KeyChord(key, primary: true, alt: true, shift: true);

List<AppAction> mockDataActions() => [
  AppAction(
    id: 'mockData.open',
    title: 'Generate mock data…',
    category: ActionCategory.documents,
    defaultChord: _chord(LogicalKeyboardKey.keyM),
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final id = watch(selectedConnectionProvider);
      return id != null && watch(mockDataSupportProvider(id)).any;
    },
    run: (context, ref) async {
      final id = ref.read(selectedConnectionProvider);
      if (id == null || !ref.read(mockDataSupportProvider(id)).any) return;
      final active = ref.read(editorTabsProvider).activeFor(id);
      final table = active != null && (active.isTable || active.isCollection)
          ? active.tableRef
          : null;
      ref.read(editorTabsProvider.notifier).openMockData(id, targets: [?table]);
    },
  ),
  AppAction(
    id: 'mockData.run',
    title: 'Run mock data generation',
    category: ActionCategory.documents,
    defaultChord: _chord(LogicalKeyboardKey.enter),
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final tab = _activeMockTab(watch);
      return tab != null && watch(mockDataControllerProvider(tab.id)).canRun;
    },
    run: (context, ref) async {
      final tab = _activeMockTab(ref.read);
      if (tab != null) {
        await runMockFlow(context, ref, tab.id, tab.connectionId);
      }
    },
  ),
  AppAction(
    id: 'mockData.newSeed',
    title: 'New mock data seed',
    category: ActionCategory.documents,
    defaultChord: _chord(LogicalKeyboardKey.keyN),
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final tab = _activeMockTab(watch);
      return tab != null &&
          watch(mockDataControllerProvider(tab.id)).phase == MockPhase.ready &&
          !watch(mockDataControllerProvider(tab.id)).running;
    },
    run: (context, ref) async {
      final tab = _activeMockTab(ref.read);
      if (tab != null) {
        ref.read(mockDataControllerProvider(tab.id).notifier).newSeed();
      }
    },
  ),
  AppAction(
    id: 'mockData.cancel',
    title: 'Cancel mock data generation',
    category: ActionCategory.documents,
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final tab = _activeMockTab(watch);
      return tab != null &&
          (watch(mockDataControllerProvider(tab.id)).run?.canCancel ?? false);
    },
    run: (context, ref) async {
      final tab = _activeMockTab(ref.read);
      if (tab != null) {
        await ref.read(mockDataControllerProvider(tab.id).notifier).cancelRun();
      }
    },
  ),
];
