import 'package:flutter/services.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../presentation/transfer_flows.dart';
import 'transfer_capabilities.dart';

EditorTab? _activeTab(ActionWatch watch) =>
    watch(editorTabsProvider).activeFor(watch(selectedConnectionProvider));

bool _enabled(
  ActionWatch watch,
  bool Function(EditorTab, TransferCapabilities) test,
) {
  final tab = _activeTab(watch);
  return tab != null &&
      test(tab, watch(transferCapabilitiesProvider(tab.connectionId)));
}

List<AppAction> transferActions() => [
  AppAction(
    id: 'transfer.export',
    title: 'Export…',
    subtitle: 'Result, table or collection to CSV, JSON, SQL and more',
    category: ActionCategory.connection,
    defaultChord: const KeyChord(
      LogicalKeyboardKey.keyE,
      primary: true,
      alt: true,
    ),
    enabledWhen: (watch) => _enabled(watch, canExportTab),
    run: exportActiveTabFlow,
  ),
  AppAction(
    id: 'transfer.import',
    title: 'Import…',
    subtitle: 'Load a file into the table or collection of the active tab',
    category: ActionCategory.connection,
    defaultChord: const KeyChord(
      LogicalKeyboardKey.keyI,
      primary: true,
      alt: true,
    ),
    enabledWhen: (watch) => _enabled(watch, canImportTab),
    run: importActiveTabFlow,
  ),
];
