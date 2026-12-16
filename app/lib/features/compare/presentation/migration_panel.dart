import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/compare_controller.dart';
import '../domain/compare_models.dart';
import 'compare_flows.dart';

class MigrationPanel extends ConsumerWidget {
  const MigrationPanel({super.key, required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(compareControllerProvider(tabId));
    final controller = ref.read(compareControllerProvider(tabId).notifier);
    final preview = state.preview;
    final byId = state.byId;
    final breaking = [
      for (final id in state.selected)
        if (byId[id]?.breaksAnyView ?? false) byId[id]!,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton(
                key: const Key('preview-migration'),
                onPressed: state.canPreview && !state.previewing
                    ? controller.buildPreview
                    : null,
                child: Text(
                  state.previewing ? 'Building…' : 'Preview migration',
                ),
              ),
              if (preview != null)
                IconButton(
                  key: const Key('copy-migration'),
                  tooltip: 'Copy SQL',
                  icon: const Icon(Icons.copy, size: 16),
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: preview.script)),
                ),
              if (preview != null)
                Chip(
                  key: const Key('transactional-chip'),
                  label: Text(
                    preview.transactional
                        ? 'One transaction'
                        : 'Not transactional',
                  ),
                ),
              FilledButton(
                key: const Key('apply-migration'),
                onPressed: state.canApply
                    ? () => applyMigrationFlow(context, ref, tabId)
                    : null,
                child: Text(state.applying ? 'Applying…' : 'Apply…'),
              ),
            ],
          ),
        ),
        if (breaking.isNotEmpty)
          _BreaksSection(
            rows: breaking,
            acknowledged: state.acknowledged,
            onChanged: (id, v) => controller.acknowledge(id, value: v),
          ),
        if (state.outcome != null && !state.outcome!.complete)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'Partial run: ${state.outcome!.executed} of ${state.outcome!.total} statements ran${state.outcome!.error == null ? '' : ' (${state.outcome!.error})'}. The list below is the re-diff.',
              key: const Key('partial-run'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (preview != null) ...[
          for (final w in preview.warnings)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(w, key: const Key('migration-warning')),
            ),
          Expanded(
            child: ListView.builder(
              key: const Key('migration-statements'),
              itemExtent: 44,
              itemCount: preview.statements.length,
              itemBuilder: (_, i) => _StatementRow(preview.statements[i], i),
            ),
          ),
        ] else
          const Spacer(),
      ],
    );
  }
}

class _BreaksSection extends StatelessWidget {
  const _BreaksSection({
    required this.rows,
    required this.acknowledged,
    required this.onChanged,
  });

  final List<SchemaChangeRow> rows;
  final Set<String> acknowledged;
  final void Function(String id, bool value) onChanged;

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('breaks-section'),
    color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 180),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final r in rows)
              CheckboxListTile(
                key: Key('ack-${r.id}'),
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: acknowledged.contains(r.id),
                onChanged: (v) => onChanged(r.id, v ?? false),
                title: Text(
                  '${r.summary} breaks view ${r.breaksViews.join(', ')}',
                ),
                subtitle: const Text('Acknowledge to allow applying'),
              ),
          ],
        ),
      ),
    ),
  );
}

class _StatementRow extends StatelessWidget {
  const _StatementRow(this.statement, this.index);

  final MigrationStatement statement;
  final int index;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: Key('statement-$index'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Row(
        children: [
          if (statement.destructive)
            Icon(Icons.warning_amber, size: 16, color: cs.error),
          if (statement.destructive) const SizedBox(width: 4),
          Expanded(
            child: Text(
              statement.sql,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: statement.destructive ? cs.error : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
