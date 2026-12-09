import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../tasks/application/task_attention.dart';
import '../domain/compare_models.dart';
import '../presentation/compare_flows.dart';
import 'compare_capabilities.dart';
import 'compare_controller.dart';
import 'data_compare_controller.dart';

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

/// The first side picked becomes the source; later picks replace the target.
bool compareWithSide(WidgetRef ref, CompareSideRef side) {
  if (side.connectionId.isEmpty) return false;
  final tab = ref
      .read(editorTabsProvider.notifier)
      .openCompare(side.connectionId);
  ref.read(selectedConnectionProvider.notifier).select(tab.connectionId);
  final state = ref.read(compareControllerProvider(tab.id));
  if (state.applying ||
      ref.read(dataCompareControllerProvider(tab.id)).applying) {
    return false;
  }
  final controller = ref.read(compareControllerProvider(tab.id).notifier);
  if (state.source == null || state.source!.connectionId.isEmpty) {
    controller.setSource(side);
  } else {
    controller.setTarget(side);
  }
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

String? activeDataCompareTabId(ActionWatch watch) {
  if (!watch(compareDataAvailableProvider)) return null;
  final tab = watch(editorTabsProvider)
      .activeFor(watch(selectedConnectionProvider));
  return tab != null && tab.isCompare ? tab.id : null;
}

DataCompareState? _dataState(ActionWatch watch) {
  final id = activeDataCompareTabId(watch);
  return id == null ? null : watch(dataCompareControllerProvider(id));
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
    id: 'compare.with',
    title: 'Compare with…',
    subtitle: 'Use the selected connection as a side of a comparison',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyL),
    hideWhenDisabled: true,
    enabledWhen: (watch) =>
        watch(compareAvailableProvider) &&
        watch(selectedConnectionProvider) != null,
    run: (_, ref) async {
      compareWithSide(
        ref,
        CompareSideRef(connectionId: ref.read(selectedConnectionProvider)!),
      );
    },
  ),
  AppAction(
    id: 'compare.schedule',
    title: 'Schedule this compare…',
    subtitle: 'Watch for drift between the two sides on a schedule',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyS),
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final id = activeCompareTabId(watch) ?? activeDataCompareTabId(watch);
      if (id == null || !watch(tasksAvailableProvider)) return false;
      return watch(compareControllerProvider(id)).canRun;
    },
    run: (context, ref) async {
      final id =
          activeCompareTabId(ref.read) ?? activeDataCompareTabId(ref.read);
      if (id != null) await scheduleCompareFlow(context, ref, id);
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
      final d = _dataState(watch);
      return s != null &&
          !s.applying &&
          s.phase != DiffPhase.running &&
          (d == null || (!d.applying && d.phase != DiffPhase.running));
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
  AppAction(
    id: 'compare.data.start',
    title: 'Start data diff',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyG),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _dataState(watch)?.canStart ?? false,
    run: (_, ref) async {
      final id = activeDataCompareTabId(ref.read);
      if (id != null) {
        await ref
            .read(dataCompareControllerProvider(id).notifier)
            .startDataDiff();
      }
    },
  ),
  AppAction(
    id: 'compare.data.cancel',
    title: 'Cancel data diff',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyX),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _dataState(watch)?.phase == DiffPhase.running,
    run: (_, ref) async {
      final id = activeDataCompareTabId(ref.read);
      if (id != null) {
        ref.read(dataCompareControllerProvider(id).notifier).cancelDataDiff();
      }
    },
  ),
  AppAction(
    id: 'compare.data.nextDiff',
    title: 'Next data difference',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.bracketRight),
    hideWhenDisabled: true,
    enabledWhen: (watch) => (_dataState(watch)?.rows.isNotEmpty ?? false),
    run: (_, ref) async {
      final id = activeDataCompareTabId(ref.read);
      if (id != null) {
        await ref.read(dataCompareControllerProvider(id).notifier).moveFocus(1);
      }
    },
  ),
  AppAction(
    id: 'compare.data.prevDiff',
    title: 'Previous data difference',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.bracketLeft),
    hideWhenDisabled: true,
    enabledWhen: (watch) => (_dataState(watch)?.rows.isNotEmpty ?? false),
    run: (_, ref) async {
      final id = activeDataCompareTabId(ref.read);
      if (id != null) {
        await ref
            .read(dataCompareControllerProvider(id).notifier)
            .moveFocus(-1);
      }
    },
  ),
  AppAction(
    id: 'compare.data.toggleSelection',
    title: 'Toggle diff row selection',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyT),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _dataState(watch)?.focusedRow != null,
    run: (_, ref) async {
      final id = activeDataCompareTabId(ref.read);
      if (id != null) {
        ref
            .read(dataCompareControllerProvider(id).notifier)
            .toggleFocusedRowSelection();
      }
    },
  ),
  AppAction(
    id: 'compare.data.preview',
    title: 'Preview sync script',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyV),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _dataState(watch)?.canPreviewScript ?? false,
    run: (_, ref) async {
      final id = activeDataCompareTabId(ref.read);
      if (id != null) {
        await ref
            .read(dataCompareControllerProvider(id).notifier)
            .buildSyncScript();
      }
    },
  ),
  AppAction(
    id: 'compare.data.apply',
    title: 'Apply data sync…',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyB),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _dataState(watch)?.canApply ?? false,
    run: (context, ref) async {
      final id = activeDataCompareTabId(ref.read);
      if (id != null) await applySyncFlow(context, ref, id);
    },
  ),
];
