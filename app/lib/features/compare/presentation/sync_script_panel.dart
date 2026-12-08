import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/data_compare_controller.dart';
import '../domain/data_compare_models.dart';
import 'compare_flows.dart';

class SyncScriptPanel extends ConsumerWidget {
  const SyncScriptPanel({super.key, required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dataCompareControllerProvider(tabId));
    final controller = ref.read(dataCompareControllerProvider(tabId).notifier);
    final preview = state.scriptPreview;
    final outcome = state.applyOutcome;
    final dryRun = state.dryRunOutcome;

    return Column(
      key: const Key('sync-script-panel'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<SyncDirection>(
                key: const Key('sync-direction'),
                segments: const [
                  ButtonSegment(
                    value: SyncDirection.sourceToTarget,
                    label: Text('Source → Target'),
                  ),
                  ButtonSegment(
                    value: SyncDirection.targetToSource,
                    label: Text('Target → Source'),
                  ),
                ],
                selected: {state.direction},
                onSelectionChanged: state.applying
                    ? null
                    : (s) => controller.setDirection(s.first),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    key: const Key('include-deletes-switch'),
                    value: state.includeDeletes,
                    onChanged: state.applying
                        ? null
                        : controller.setIncludeDeletes,
                  ),
                  const Text('Include deletes'),
                ],
              ),
              OutlinedButton(
                key: const Key('preview-sync-script'),
                onPressed: state.canPreviewScript
                    ? controller.buildSyncScript
                    : null,
                child: Text(
                  state.previewingScript ? 'Building…' : 'Preview script',
                ),
              ),
              OutlinedButton(
                key: const Key('dry-run-sync'),
                onPressed: state.canApply
                    ? () => controller.applySync(dryRun: true, confirmed: false)
                    : null,
                child: const Text('Dry run'),
              ),
              if (state.applying)
                OutlinedButton(
                  key: const Key('cancel-apply-sync'),
                  onPressed: controller.cancelApply,
                  child: const Text('Cancel apply'),
                )
              else
                FilledButton(
                  key: const Key('apply-sync'),
                  onPressed: state.canApply
                      ? () => applySyncFlow(context, ref, tabId)
                      : null,
                  child: const Text('Apply…'),
                ),
            ],
          ),
        ),
        if (state.applying)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  key: const Key('apply-sync-progress'),
                  value: state.applyTotal > 0
                      ? state.applyCommitted / state.applyTotal
                      : null,
                ),
                const SizedBox(height: 4),
                Text(
                  'Applying: ${state.applyCommitted}'
                  '${state.applyTotal > 0 ? ' of ${state.applyTotal}' : ''} rows',
                ),
              ],
            ),
          ),
        if (dryRun != null)
          _OutcomeCard(
            key: const Key('dry-run-outcome'),
            title: 'Dry run',
            outcome: dryRun,
          ),
        if (outcome != null)
          _OutcomeCard(
            key: const Key('apply-sync-outcome'),
            title: 'Applied',
            outcome: outcome,
            onReDiff: state.canStart ? controller.reDiffAfterApply : null,
          ),
        if (preview != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Values as read at ${preview.readAtLabel}',
                    key: const Key('script-read-at'),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  key: const Key('copy-sync-script'),
                  tooltip: 'Copy script',
                  icon: const Icon(Icons.copy, size: 16),
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: preview.script)),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  preview.script,
                  key: const Key('sync-script-text'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ),
        ] else
          const Spacer(),
      ],
    );
  }
}

class _OutcomeCard extends StatelessWidget {
  const _OutcomeCard({
    super.key,
    required this.title,
    required this.outcome,
    this.onReDiff,
  });

  final String title;
  final ApplySyncOutcome outcome;
  final VoidCallback? onReDiff;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: outcome.conflicts > 0
            ? cs.errorContainer.withValues(alpha: 0.4)
            : cs.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$title: ${outcome.inserted} inserted, '
                  '${outcome.updated} updated, '
                  '${outcome.deleted} deleted, '
                  '${outcome.conflicts} CONFLICT',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (onReDiff != null)
                FilledButton.tonal(
                  key: const Key('re-diff-data'),
                  onPressed: onReDiff,
                  child: const Text('Re-diff'),
                ),
            ],
          ),
          if (outcome.conflictKeys.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'CONFLICT keys: '
              '${outcome.conflictKeys.map((k) => k.displayLabel).join(', ')}',
              key: const Key('conflict-keys'),
              style: TextStyle(color: cs.error, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
