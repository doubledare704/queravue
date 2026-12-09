import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/compare_controller.dart';
import '../application/data_compare_controller.dart';
import '../domain/data_compare_models.dart';
import 'diff_rows_pane.dart';
import 'pair_editor_panel.dart';
import 'sync_script_panel.dart';

class DataDiffView extends ConsumerWidget {
  const DataDiffView({super.key, required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dataCompareControllerProvider(tabId));
    final controller = ref.read(dataCompareControllerProvider(tabId).notifier);
    final cs = Theme.of(context).colorScheme;

    return Column(
      key: const Key('data-diff-view'),
      children: [
        _DataToolbar(tabId: tabId),
        if (state.error != null)
          _DataBanner(
            key: const Key('data-compare-error'),
            text: state.error!,
            icon: Icons.error_outline,
            color: cs.errorContainer,
          ),
        if (state.zeroDifferenceProof)
          _DataBanner(
            key: const Key('data-proof-banner'),
            text:
                'Re-diff found zero differences: the target data now matches the source.',
            icon: Icons.verified_outlined,
            color: cs.secondaryContainer,
          ),
        if (state.rowsStale)
          _DataBanner(
            key: const Key('data-stale-banner'),
            text: 'The target changed after the apply. These rows are out of date.',
            icon: Icons.sync_problem_outlined,
            color: cs.tertiaryContainer,
            action: FilledButton.tonal(
              key: const Key('re-diff-data'),
              onPressed: state.canStart ? controller.reDiffAfterApply : null,
              child: const Text('Re-diff'),
            ),
          ),
        if (state.phase == DiffPhase.running)
          _DataProgressBar(state: state)
        else if (state.phase == DiffPhase.ready)
          _CountsStrip(counts: state.activeCounts),
        Expanded(
          child: Row(
            children: [
              SizedBox(
                width: 320,
                child: PairEditorPanel(tabId: tabId),
              ),
              const VerticalDivider(width: 1),
              if (state.phase == DiffPhase.ready) ...[
                Expanded(
                  flex: 3,
                  child: Opacity(
                    opacity: state.rowsStale ? 0.5 : 1,
                    child: DiffRowsPane(tabId: tabId),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(flex: 2, child: SyncScriptPanel(tabId: tabId)),
              ] else
                Expanded(
                  child: Center(
                    key: const Key('data-idle-hint'),
                    child: Text(
                      state.phase == DiffPhase.running
                          ? 'Comparing table pairs…'
                          : state.pairs.isEmpty
                          ? 'Propose table pairs to begin.'
                          : 'Click "Compare data" to run the diff.',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DataToolbar extends ConsumerWidget {
  const _DataToolbar({required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dataCompareControllerProvider(tabId));
    final controller = ref.read(dataCompareControllerProvider(tabId).notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton(
            key: const Key('propose-pairs'),
            onPressed: state.canPropose ? controller.proposePairs : null,
            child: Text(state.proposing ? 'Proposing…' : 'Propose pairs'),
          ),
          if (state.phase == DiffPhase.running)
            OutlinedButton(
              key: const Key('cancel-data-diff'),
              onPressed: controller.cancelDataDiff,
              child: const Text('Cancel'),
            )
          else
            FilledButton(
              key: const Key('start-data-diff'),
              onPressed: state.canStart ? controller.startDataDiff : null,
              child: const Text('Compare data'),
            ),
          if (state.pairs.isNotEmpty)
            Text(
              '${state.pairs.length} pair${state.pairs.length == 1 ? '' : 's'}',
              key: const Key('pair-count'),
            ),
        ],
      ),
    );
  }
}

class _DataProgressBar extends StatelessWidget {
  const _DataProgressBar({required this.state});

  final DataCompareState state;

  @override
  Widget build(BuildContext context) {
    final donePairs = state.pairCounts.length;
    final totalPairs = state.pairs.length;
    final value = totalPairs > 0 ? donePairs / totalPairs : null;
    final counts = _sumCounts(state.pairCounts.values);

    return Padding(
      key: const Key('data-diff-progress'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: value),
          const SizedBox(height: 4),
          Text(
            'Pairs done: $donePairs / $totalPairs · '
            'Added: ${counts.onlySource} · '
            'Removed: ${counts.onlyTarget} · '
            'Changed: ${counts.changed} · '
            'Same: ${counts.same}',
            key: const Key('live-data-counts'),
          ),
        ],
      ),
    );
  }

  PairCountsModel _sumCounts(Iterable<PairCountsModel> items) {
    var onlySource = 0;
    var onlyTarget = 0;
    var changed = 0;
    var same = 0;
    for (final c in items) {
      onlySource += c.onlySource;
      onlyTarget += c.onlyTarget;
      changed += c.changed;
      same += c.same;
    }
    return PairCountsModel(
      pair: 0,
      onlySource: onlySource,
      onlyTarget: onlyTarget,
      changed: changed,
      same: same,
    );
  }
}

class _CountsStrip extends StatelessWidget {
  const _CountsStrip({required this.counts});

  final PairCountsModel? counts;

  @override
  Widget build(BuildContext context) {
    final c = counts;
    if (c == null) return const SizedBox.shrink();
    return Container(
      key: const Key('active-pair-counts'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Wrap(
        spacing: 16,
        children: [
          Text('Added (source only): ${c.onlySource}'),
          Text('Removed (target only): ${c.onlyTarget}'),
          Text('Changed: ${c.changed}'),
          Text('Same: ${c.same}'),
          if (c.columnsTotal > 0)
            Text('Equal on ${c.columnsCompared} of ${c.columnsTotal} columns'),
          if (c.warnings.isNotEmpty)
            Text(
              c.warnings.join('; '),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }
}

class _DataBanner extends StatelessWidget {
  const _DataBanner({
    super.key,
    required this.text,
    required this.icon,
    required this.color,
    this.action,
  });

  final String text;
  final IconData icon;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: color,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    child: Row(
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
        ?action,
      ],
    ),
  );
}
