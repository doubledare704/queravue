import 'package:flutter/services.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../editor/application/query_run.dart';
import '../../explain/application/plan_controller.dart';
import '../domain/assistant_models.dart';
import '../presentation/assistant_flows.dart';
import 'assistant_availability.dart';
import 'assistant_panel_controller.dart';

EditorTab? _hostTab(ActionWatch watch) {
  final tab = watch(editorTabsProvider)
      .activeFor(watch(selectedConnectionProvider));
  if (tab == null || !(tab.isQuery || tab.isPlan)) return null;
  if (!watch(assistantAvailableProvider)) return null;
  if (watch(assistantBlockReasonProvider(tab.connectionId)) != null) {
    return null;
  }
  return tab;
}

bool _canAsk(ActionWatch watch) => _hostTab(watch) != null;

bool _canFix(ActionWatch watch) {
  final tab = _hostTab(watch);
  return tab != null &&
      tab.isQuery &&
      watch(queryRunProvider(tab.id)).phase == RunPhase.failed;
}

bool _canAnalyse(ActionWatch watch) {
  final tab = _hostTab(watch);
  return tab != null &&
      (tab.isQuery || watch(planControllerProvider(tab.id)).plan != null);
}

bool _canCancel(ActionWatch watch) {
  final tab = _hostTab(watch);
  return tab != null && watch(assistantPanelProvider(tab.id)).busy;
}

KeyChord _chord(LogicalKeyboardKey key) =>
    KeyChord(key, primary: true, alt: true);

AppAction _task({
  required String id,
  required String title,
  required String subtitle,
  required LogicalKeyboardKey key,
  required AssistantTaskKind task,
  required ActionEnabled enabledWhen,
}) => AppAction(
  id: id,
  title: title,
  subtitle: subtitle,
  category: ActionCategory.editor,
  defaultChord: _chord(key),
  hideWhenDisabled: true,
  enabledWhen: enabledWhen,
  run: (context, ref) async {
    final tab = _hostTab(ref.read);
    if (tab != null) await runAssistantTask(context, ref, tab, task);
  },
);

List<AppAction> assistantActions() => [
  AppAction(
    id: 'assistant.ask',
    title: 'Ask the assistant',
    subtitle: 'Open the assistant panel beside the editor',
    category: ActionCategory.editor,
    defaultChord: _chord(LogicalKeyboardKey.keyU),
    hideWhenDisabled: true,
    enabledWhen: _canAsk,
    run: (context, ref) async {
      final tab = _hostTab(ref.read);
      if (tab != null) ref.read(assistantPanelProvider(tab.id).notifier).open();
    },
  ),
  _task(
    id: 'assistant.fix',
    title: 'Fix this error with the assistant',
    subtitle: 'The last failed query in the active tab',
    key: LogicalKeyboardKey.keyF,
    task: AssistantTaskKind.fixError,
    enabledWhen: _canFix,
  ),
  _task(
    id: 'assistant.explain',
    title: 'Explain with the assistant',
    subtitle: 'The editor text, or the open plan',
    key: LogicalKeyboardKey.keyX,
    task: AssistantTaskKind.explain,
    enabledWhen: _canAnalyse,
  ),
  _task(
    id: 'assistant.optimize',
    title: 'Optimize with the assistant',
    subtitle: 'The editor text, or the open plan',
    key: LogicalKeyboardKey.keyZ,
    task: AssistantTaskKind.optimize,
    enabledWhen: _canAnalyse,
  ),
  AppAction(
    id: 'assistant.preview',
    title: 'Show what the assistant will send',
    subtitle: 'The exact context, before anything leaves this machine',
    category: ActionCategory.editor,
    defaultChord: _chord(LogicalKeyboardKey.keyP),
    hideWhenDisabled: true,
    enabledWhen: _canAsk,
    run: (context, ref) async {
      final tab = _hostTab(ref.read);
      if (tab == null) return;
      await showWhatWillBeSent(
        context,
        ref,
        tab,
        task: tab.isPlan
            ? AssistantTaskKind.explain
            : AssistantTaskKind.generateQuery,
        prompt: ref.read(assistantPanelProvider(tab.id)).prompt,
      );
    },
  ),
  AppAction(
    id: 'assistant.cancel',
    title: 'Cancel the assistant request',
    category: ActionCategory.editor,
    defaultChord: _chord(LogicalKeyboardKey.keyC),
    hideWhenDisabled: true,
    enabledWhen: _canCancel,
    run: (context, ref) async {
      final tab = _hostTab(ref.read);
      if (tab != null) {
        ref.read(assistantPanelProvider(tab.id).notifier).cancel();
      }
    },
  ),
];
