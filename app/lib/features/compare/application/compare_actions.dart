import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../presentation/compare_flows.dart';
import 'compare_capabilities.dart';
import 'compare_controller.dart';

bool openCompareTab(WidgetRef ref) {
  final existing = ref
      .read(editorTabsProvider)
      .tabs
      .where((t) => t.isCompare)
      .firstOrNull;
  final connectionId =
      existing?.connectionId ?? ref.read(selectedConnectionProvider);
  if (connectionId == null) return false;
  ref.read(editorTabsProvider.notifier).openCompare(connectionId);
  ref.read(selectedConnectionProvider.notifier).select(connectionId);
  return true;
}

String? activeCompareTabId(ActionWatch watch) {
  if (!watch(compareSchemaAvailableProvider)) return null;
  final tab = watch(editorTabsProvider)
      .activeFor(watch(selectedConnectionProvider));
  return tab != null && tab.isCompare ? tab.id : null;
}

CompareState? _state(ActionWatch watch) {
  final id = activeCompareTabId(watch);
  return id == null ? null : watch(compareControllerProvider(id));
}

KeyChord _chord(LogicalKeyboardKey key) =>
    KeyChord(key, primary: true, alt: true, shift: true);

List<AppAction> compareActions() => [
  AppAction(
    id: 'compare.open',
    title: 'Compare schemas…',
    subtitle: 'Diff two databases and build a migration',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyQ),
    enabledWhen: (watch) =>
        watch(compareAvailableProvider) &&
        (watch(selectedConnectionProvider) != null ||
            watch(editorTabsProvider).tabs.any((t) => t.isCompare)),
    run: (_, ref) async {
      openCompareTab(ref);
    },
  ),
  AppAction(
    id: 'compare.run',
    title: 'Run comparison',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyZ),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _state(watch)?.canRun ?? false,
    run: (_, ref) async {
      final id = activeCompareTabId(ref.read);
      if (id != null) {
        await ref.read(compareControllerProvider(id).notifier).run();
      }
    },
  ),
  AppAction(
    id: 'compare.swap',
    title: 'Swap compare sides',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyW),
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final s = _state(watch);
      return s != null && !s.applying && s.phase != DiffPhase.running;
    },
    run: (_, ref) async {
      final id = activeCompareTabId(ref.read);
      if (id != null) {
        await ref.read(compareControllerProvider(id).notifier).swapSides();
      }
    },
  ),
  AppAction(
    id: 'compare.selectAll',
    title: 'Select all listed changes',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) => _state(watch)?.phase == DiffPhase.ready,
    run: (_, ref) async {
      final id = activeCompareTabId(ref.read);
      if (id != null) {
        ref.read(compareControllerProvider(id).notifier).selectAllVisible();
      }
    },
  ),
  AppAction(
    id: 'compare.preview',
    title: 'Preview migration',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyH),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _state(watch)?.canPreview ?? false,
    run: (_, ref) async {
      final id = activeCompareTabId(ref.read);
      if (id != null) {
        await ref.read(compareControllerProvider(id).notifier).buildPreview();
      }
    },
  ),
  AppAction(
    id: 'compare.apply',
    title: 'Apply migration…',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyY),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _state(watch)?.canApply ?? false,
    run: (context, ref) async {
      final id = activeCompareTabId(ref.read);
      if (id != null) await applyMigrationFlow(context, ref, id);
    },
  ),
];
