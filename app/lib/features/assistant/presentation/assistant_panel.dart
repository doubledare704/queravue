import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/application/editor_tabs.dart';
import '../../editor/application/query_run.dart';
import '../../explain/application/plan_controller.dart';
import '../application/assistant_availability.dart';
import '../application/assistant_panel_controller.dart';
import '../application/assistant_providers_controller.dart';
import '../application/assistant_source.dart';
import '../domain/assistant_models.dart';
import '../domain/line_diff.dart';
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
  late final _prompt = TextEditingController(
    text: ref.read(assistantPanelProvider(widget.tab.id)).prompt,
  );
  String _shownText = '';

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

  void _accept(String sql, AssistantTaskKind task) {
    final source = assistantSourceFor(ref, _tab, task: task);
    final replacesBuffer = task != AssistantTaskKind.fixError;
    if (source == null || (replacesBuffer && source.queryText != _shownText)) {
      setState(() {});
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('The text changed; review the new diff.')),
      );
      return;
    }
    source.apply(sql);
    ref.read(assistantPanelProvider(_tab.id).notifier).dismissReply();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _tab.controller,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final state = ref.watch(assistantPanelProvider(_tab.id));
    final controller = ref.read(assistantPanelProvider(_tab.id).notifier);
    if (_tab.isQuery) {
      ref.watch(queryRunProvider(_tab.id).select((r) => r.phase));
    } else {
      ref.watch(planControllerProvider(_tab.id).select((p) => p.plan));
    }
    final blocked = ref.watch(assistantBlockReasonProvider(_tab.connectionId));
    final providersAsync = ref.watch(assistantProvidersProvider);
    final usable = (providersAsync.value ?? const <AssistantProviderConfig>[])
        .where(isUsableProvider)
        .toList();
    final source = assistantSourceFor(ref, _tab);
    final fixSource = assistantSourceFor(
      ref,
      _tab,
      task: AssistantTaskKind.fixError,
    );
    final enabled = blocked == null && usable.isNotEmpty && !state.busy;
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final reply = state.reply;
    final editorText = source?.queryText ?? '';
    final diffBase = state.task == AssistantTaskKind.fixError
        ? state.baseText
        : editorText;
    _shownText = editorText;

    return Material(
      key: const Key('assistant-panel'),
      color: cs.surfaceContainerLow,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            sliver: SliverToBoxAdapter(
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
                          value: firstUsableProvider(
                            usable,
                            state.providerId,
                          )?.id,
                          isDense: true,
                          items: [
                            for (final p in usable)
                              DropdownMenuItem(
                                value: p.id,
                                child: Text(p.name),
                              ),
                          ],
                          onChanged: state.busy
                              ? null
                              : (id) => id == null
                                    ? null
                                    : controller.selectProvider(id),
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
                  else if (providersAsync.hasError)
                    _Notice(
                      key: const Key('assistant-providers-error'),
                      text: 'Could not load the providers.',
                      action: TextButton(
                        onPressed: () =>
                            ref.invalidate(assistantProvidersProvider),
                        child: const Text('Retry'),
                      ),
                    )
                  else if (providersAsync.hasValue && usable.isEmpty)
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
                    onChanged: controller.setPrompt,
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
                    crossAxisAlignment: WrapCrossAlignment.center,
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
                      if (fixSource?.hasError ?? false)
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
                      PopupMenuButton<AssistantTaskKind>(
                        key: const Key('assistant-show-sent'),
                        enabled: blocked == null && usable.isNotEmpty,
                        tooltip: 'Preview the request for…',
                        onSelected: (task) => showWhatWillBeSent(
                          context,
                          ref,
                          _tab,
                          task: task,
                          prompt: _prompt.text.trim(),
                        ),
                        itemBuilder: (_) => [
                          for (final (task, label) in [
                            (AssistantTaskKind.generateQuery, 'Ask'),
                            (AssistantTaskKind.explain, 'Explain'),
                            (AssistantTaskKind.optimize, 'Optimize'),
                            if (fixSource?.hasError ?? false)
                              (AssistantTaskKind.fixError, 'Fix error'),
                          ])
                            PopupMenuItem(
                              key: Key('assistant-show-sent-${task.name}'),
                              value: task,
                              child: Text(label),
                            ),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            'Show what will be sent ▾',
                            style: text.labelLarge?.copyWith(color: cs.primary),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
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
                    if (reply.notes.isNotEmpty)
                      SelectableText(reply.notes, style: text.bodySmall),
                    if (reply.sql.isNotEmpty) const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ),
          if (reply != null && reply.sql.isNotEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              sliver: DiffSliver(
                key: const Key('assistant-diff'),
                lines: lineDiff(diffBase, reply.sql),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(10),
              sliver: SliverToBoxAdapter(
                child: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton(
                      key: const Key('assistant-accept'),
                      onPressed: () => _accept(reply.sql, state.task),
                      child: const Text('Accept'),
                    ),
                    TextButton(
                      key: const Key('assistant-reject'),
                      onPressed: controller.dismissReply,
                      child: const Text('Reject'),
                    ),
                    Text(
                      'Accepting only edits the text; press Run to execute.',
                      style: text.labelSmall,
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (state.usage case final usage? when reply != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              sliver: SliverToBoxAdapter(
                child: Text(
                  '${usage.inputTokens} in · ${usage.outputTokens} out',
                  style: text.labelSmall,
                ),
              ),
            ),
        ],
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
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(text, style: TextStyle(color: cs.onSecondaryContainer)),
          ?action,
        ],
      ),
    );
  }
}
