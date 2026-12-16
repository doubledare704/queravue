import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/application/editor_tabs.dart';
import '../../editor/application/query_run.dart';
import '../../explain/application/plan_controller.dart';
import '../application/assistant_availability.dart';
import '../application/assistant_panel_controller.dart';
import '../application/assistant_providers_controller.dart';
import '../application/assistant_source.dart';
import '../domain/assistant_models.dart';
import 'assistant_flows.dart';
import 'assistant_settings_dialog.dart';
import 'diff_view.dart';

class AssistantPanel extends ConsumerStatefulWidget {
  const AssistantPanel({super.key, required this.tab});

  final EditorTab tab;

  @override
  ConsumerState<AssistantPanel> createState() => _AssistantPanelState();
}

class _AssistantPanelState extends ConsumerState<AssistantPanel> {
  final _prompt = TextEditingController();

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  EditorTab get _tab => widget.tab;

  void _send(AssistantTaskKind task) {
    final prompt = _prompt.text.trim();
    if (task == AssistantTaskKind.generateQuery && prompt.isEmpty) return;
    runAssistantTask(context, ref, _tab, task, prompt: prompt);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(assistantPanelProvider(_tab.id));
    final controller = ref.read(assistantPanelProvider(_tab.id).notifier);
    if (_tab.isQuery) {
      ref.watch(queryRunProvider(_tab.id).select((r) => r.phase));
    } else {
      ref.watch(planControllerProvider(_tab.id).select((p) => p.plan));
    }
    final blocked = ref.watch(assistantBlockReasonProvider(_tab.connectionId));
    final providers = ref.watch(assistantProvidersProvider).value ?? const [];
    final usable = providers.where(isUsableProvider).toList();
    final source = assistantSourceFor(ref, _tab);
    final enabled = blocked == null && usable.isNotEmpty && !state.busy;
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Material(
      key: const Key('assistant-panel'),
      color: cs.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('Assistant', style: text.titleSmall),
                const Spacer(),
                if (usable.length > 1)
                  DropdownButton<String>(
                    key: const Key('assistant-provider'),
                    value: firstUsableProvider(usable, state.providerId)?.id,
                    isDense: true,
                    items: [
                      for (final p in usable)
                        DropdownMenuItem(value: p.id, child: Text(p.name)),
                    ],
                    onChanged: state.busy
                        ? null
                        : (id) =>
                              id == null ? null : controller.selectProvider(id),
                  ),
                IconButton(
                  key: const Key('assistant-close'),
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: controller.close,
                ),
              ],
            ),
            if (blocked != null)
              _Notice(key: const Key('assistant-blocked'), text: blocked)
            else if (usable.isEmpty)
              _Notice(
                key: const Key('assistant-no-provider'),
                text: 'No usable provider yet.',
                action: TextButton(
                  onPressed: () => showAssistantSettings(context, ref),
                  child: const Text('Open settings'),
                ),
              ),
            TextField(
              key: const Key('assistant-prompt'),
              controller: _prompt,
              enabled: enabled,
              minLines: 2,
              maxLines: 4,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Ask for a query…',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (state.busy)
                  FilledButton.icon(
                    key: const Key('assistant-cancel'),
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.error,
                      foregroundColor: cs.onError,
                    ),
                    onPressed: controller.cancel,
                    icon: const Icon(Icons.stop, size: 16),
                    label: const Text('Cancel'),
                  )
                else
                  FilledButton(
                    key: const Key('assistant-ask'),
                    onPressed: enabled
                        ? () => _send(AssistantTaskKind.generateQuery)
                        : null,
                    child: const Text('Ask'),
                  ),
                if (source?.hasError ?? false)
                  OutlinedButton(
                    key: const Key('assistant-fix'),
                    onPressed: enabled
                        ? () => _send(AssistantTaskKind.fixError)
                        : null,
                    child: const Text('Fix error'),
                  ),
                OutlinedButton(
                  key: const Key('assistant-explain'),
                  onPressed: enabled
                      ? () => _send(AssistantTaskKind.explain)
                      : null,
                  child: const Text('Explain'),
                ),
                OutlinedButton(
                  key: const Key('assistant-optimize'),
                  onPressed: enabled
                      ? () => _send(AssistantTaskKind.optimize)
                      : null,
                  child: const Text('Optimize'),
                ),
                TextButton(
                  key: const Key('assistant-show-sent'),
                  onPressed: blocked == null && usable.isNotEmpty
                      ? () => showWhatWillBeSent(
                          context,
                          ref,
                          _tab,
                          prompt: _prompt.text.trim(),
                        )
                      : null,
                  child: const Text('Show what will be sent'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: _Result(
                  state: state,
                  currentText: source?.queryText ?? '',
                  onAccept: (sql) {
                    source?.apply(sql);
                    controller.dismissReply();
                  },
                  onReject: controller.dismissReply,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: cs.secondaryContainer,
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: TextStyle(color: cs.onSecondaryContainer)),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({
    required this.state,
    required this.currentText,
    required this.onAccept,
    required this.onReject,
  });

  final AssistantPanelState state;
  final String currentText;
  final ValueChanged<String> onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final reply = state.reply;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.busy) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 6),
          SelectableText(
            state.streamed,
            key: const Key('assistant-streamed'),
            style: text.bodySmall,
          ),
        ],
        if (state.failure case final failure?)
          SelectableText(
            failure,
            key: const Key('assistant-failure'),
            style: TextStyle(color: cs.error),
          ),
        if (reply != null) ...[
          if (reply.explanation.isNotEmpty)
            SelectableText(
              reply.explanation,
              key: const Key('assistant-explanation'),
            ),
          if (reply.notes.isNotEmpty) ...[
            const SizedBox(height: 4),
            SelectableText(reply.notes, style: text.bodySmall),
          ],
          if (reply.sql.isNotEmpty) ...[
            const SizedBox(height: 8),
            DiffView(before: currentText, after: reply.sql),
            const SizedBox(height: 6),
            Row(
              children: [
                FilledButton(
                  key: const Key('assistant-accept'),
                  onPressed: () => onAccept(reply.sql),
                  child: const Text('Accept'),
                ),
                const SizedBox(width: 6),
                TextButton(
                  key: const Key('assistant-reject'),
                  onPressed: onReject,
                  child: const Text('Reject'),
                ),
              ],
            ),
          ],
          if (state.usage case final usage?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${usage.inputTokens} in · ${usage.outputTokens} out',
                style: text.labelSmall,
              ),
            ),
        ],
      ],
    );
  }
}
