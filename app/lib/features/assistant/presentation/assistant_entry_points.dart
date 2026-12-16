import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/application/editor_tabs.dart';
import '../application/assistant_availability.dart';
import '../application/assistant_panel_controller.dart';
import '../domain/assistant_models.dart';
import 'assistant_flows.dart';

class AssistantToggle extends ConsumerWidget {
  const AssistantToggle({super.key, required this.tab});

  final EditorTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(assistantAvailableProvider)) return const SizedBox.shrink();
    final open = ref.watch(
      assistantPanelProvider(tab.id).select((s) => s.open),
    );
    final blocked = ref.watch(assistantBlockReasonProvider(tab.connectionId));
    final controller = ref.read(assistantPanelProvider(tab.id).notifier);
    return IconButton(
      key: const Key('assistant-toggle'),
      tooltip: blocked ?? (open ? 'Close assistant' : 'Ask the assistant'),
      isSelected: open,
      onPressed: open ? controller.close : controller.open,
      icon: Icon(
        blocked == null ? Icons.auto_awesome_outlined : Icons.lock_outline,
      ),
      selectedIcon: const Icon(Icons.auto_awesome),
    );
  }
}

class FixWithAssistantButton extends ConsumerWidget {
  const FixWithAssistantButton({super.key, required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref
        .watch(editorTabsProvider)
        .tabs
        .where((t) => t.id == tabId && t.isQuery)
        .firstOrNull;
    if (tab == null ||
        !ref.watch(assistantAvailableProvider) ||
        ref.watch(assistantBlockReasonProvider(tab.connectionId)) != null) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      key: const Key('assistant-fix-from-banner'),
      onPressed: () =>
          runAssistantTask(context, ref, tab, AssistantTaskKind.fixError),
      icon: const Icon(Icons.auto_awesome_outlined, size: 16),
      label: const Text('Fix with AI'),
    );
  }
}

class PlanAssistantButtons extends ConsumerWidget {
  const PlanAssistantButtons({super.key, required this.tab});

  final EditorTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(assistantAvailableProvider) ||
        ref.watch(assistantBlockReasonProvider(tab.connectionId)) != null) {
      return const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (key, label, task) in [
          (
            'plan-assistant-explain',
            'Explain with AI',
            AssistantTaskKind.explain,
          ),
          (
            'plan-assistant-optimize',
            'Optimize with AI',
            AssistantTaskKind.optimize,
          ),
        ])
          TextButton.icon(
            key: Key(key),
            onPressed: () => runAssistantTask(context, ref, tab, task),
            icon: const Icon(Icons.auto_awesome_outlined, size: 16),
            label: Text(label),
          ),
      ],
    );
  }
}
