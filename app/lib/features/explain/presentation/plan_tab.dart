import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../assistant/application/assistant_panel_controller.dart';
import '../../assistant/presentation/assistant_entry_points.dart';
import '../../assistant/presentation/assistant_panel.dart';
import '../../editor/application/editor_tabs.dart';
import '../../workspace/domain/workspace_models.dart';
import '../application/plan_controller.dart';
import 'plan_compare_flows.dart';
import 'plan_view.dart';

class PlanTab extends ConsumerWidget {
  const PlanTab({super.key, required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(planControllerProvider(tabId));
    final controller = ref.read(planControllerProvider(tabId).notifier);
    final assistantTab = ref
        .watch(editorTabsProvider)
        .tabs
        .where((t) => t.id == tabId)
        .firstOrNull;
    final assistantOpen = ref.watch(
      assistantPanelProvider(tabId).select((s) => s.open),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.file case final file?)
          _ReadOnlyBanner(file: file, mode: state.mode)
        else
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final mode in state.modes)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(
                        mode == explainAnalyze ? 'Analyze' : 'Estimate',
                      ),
                      selected: state.mode == mode,
                      onSelected: state.busy || state.confirmation != null
                          ? null
                          : (_) => controller.run(mode),
                    ),
                  ),
                if (state.canCancel)
                  TextButton(
                    onPressed: controller.cancel,
                    child: const Text('Cancel'),
                  ),
              ],
            ),
          ),
        if (state.plan != null && !state.busy)
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              children: [
                TextButton.icon(
                  key: const Key('plan-compare-with'),
                  onPressed: () =>
                      comparePlanWithAnotherFlow(context, ref, tabId),
                  icon: const Icon(Icons.compare_arrows, size: 18),
                  label: const Text('Compare with another plan…'),
                ),
                if (assistantTab != null && !state.isReadOnly)
                  PlanAssistantButtons(tab: assistantTab),
              ],
            ),
          ),
        if (state.busy) const LinearProgressIndicator(),
        if (state.problem case final message?)
          Padding(
            padding: const EdgeInsets.all(12),
            child: SelectableText(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (state.confirmation case final operation?)
          Expanded(
            child: _ConfirmAnalyze(
              operation: operation,
              statement: controller.statement,
              resolve: controller.resolveConfirmation,
            ),
          )
        else if (state.plan case final scene?)
          Expanded(
            flex: 3,
            child: PlanView(key: ObjectKey(scene), scene: scene),
          ),
        if (assistantTab != null && assistantOpen) ...[
          const Divider(height: 1),
          Expanded(flex: 2, child: AssistantPanel(tab: assistantTab)),
        ],
      ],
    );
  }
}

class _ReadOnlyBanner extends StatelessWidget {
  const _ReadOnlyBanner({required this.file, required this.mode});

  final FilePath file;
  final ExplainMode? mode;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final modeLabel = mode == explainAnalyze ? 'Analyze' : 'Estimate';
    return Material(
      key: const Key('plan-read-only'),
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.lock_outline, size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Saved plan · $modeLabel · ${file.path} · read-only',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmAnalyze extends StatelessWidget {
  const _ConfirmAnalyze({
    required this.operation,
    required this.statement,
    required this.resolve,
  });

  final String operation;
  final String statement;
  final ValueChanged<bool> resolve;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () => resolve(false),
    },
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Confirm Analyze',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Analyze will $operation. It can put load on the server and hold locks while the statement runs.',
          ),
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(child: SelectableText(statement)),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                autofocus: true,
                onPressed: () => resolve(false),
                child: const Text('Decline'),
              ),
              FilledButton(
                onPressed: () => resolve(true),
                child: const Text('Run Analyze'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
