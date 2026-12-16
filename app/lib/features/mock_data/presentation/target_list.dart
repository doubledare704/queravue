import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/schema.pb.dart' as schema_pb;
import '../domain/mock_models.dart';

/// Targets in load order, with the rows each one gets.
class MockTargetList extends StatelessWidget {
  const MockTargetList({
    super.key,
    required this.targets,
    required this.selectedKey,
    required this.onSelect,
    required this.onRowsChanged,
    required this.onRemove,
    required this.onMove,
    this.canReorder = false,
    this.enabled = true,
  });

  final List<pb.MockTarget> targets;
  final String? selectedKey;
  final ValueChanged<String> onSelect;
  final void Function(String key, int rows) onRowsChanged;
  final ValueChanged<String> onRemove;
  final void Function(String key, int delta) onMove;
  final bool canReorder;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView.builder(
      itemCount: targets.length,
      itemBuilder: (context, index) {
        final target = targets[index];
        final key = targetKey(target.target);
        final selected = key == selectedKey;
        return Material(
          key: Key('mock-target-$key'),
          color: selected
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
              : Colors.transparent,
          child: InkWell(
            onTap: () => onSelect(key),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    child: Text(
                      '${index + 1}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Icon(
                    isCollectionTarget(target.target)
                        ? Icons.data_object
                        : Icons.table_chart_outlined,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      targetLabel(target.target),
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  SizedBox(
                    width: 84,
                    child: TextFormField(
                      key: Key('mock-rows-$key'),
                      initialValue: '${target.rows}',
                      enabled: enabled,
                      textAlign: TextAlign.end,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: (text) {
                        final rows = int.tryParse((text ?? '').trim());
                        return rows != null && rows >= 1 ? null : '≥ 1';
                      },
                      style: theme.textTheme.bodySmall,
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        suffixText: ' rows',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (text) {
                        final rows = int.tryParse(text.trim());
                        if (rows != null && rows >= 1) {
                          onRowsChanged(key, rows);
                        }
                      },
                    ),
                  ),
                  if (canReorder) ...[
                    IconButton(
                      key: Key('mock-up-$key'),
                      tooltip: 'Load earlier',
                      iconSize: 16,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: enabled && index > 0
                          ? () => onMove(key, -1)
                          : null,
                    ),
                    IconButton(
                      key: Key('mock-down-$key'),
                      tooltip: 'Load later',
                      iconSize: 16,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_downward),
                      onPressed: enabled && index < targets.length - 1
                          ? () => onMove(key, 1)
                          : null,
                    ),
                  ],
                  IconButton(
                    key: Key('mock-remove-$key'),
                    tooltip: 'Leave out',
                    iconSize: 16,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close),
                    onPressed: enabled ? () => onRemove(key) : null,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Names the edges of every foreign-key cycle that blocks the run and offers
/// the two ways out.
class MockCycleBanner extends StatelessWidget {
  const MockCycleBanner({
    super.key,
    required this.cycles,
    required this.onSetNull,
    required this.onLeaveOut,
  });

  final List<pb.MockCycle> cycles;
  final ValueChanged<pb.MockCycleEdge> onSetNull;
  final ValueChanged<schema_pb.TableRef> onLeaveOut;

  @override
  Widget build(BuildContext context) {
    if (cycles.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: const Key('mock-cycle-banner'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      color: colors.errorContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            cycles.length == 1
                ? 'Foreign keys form a cycle. Break it to run.'
                : 'Foreign keys form ${cycles.length} cycles. Break them to run.',
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.onErrorContainer,
            ),
          ),
          for (var i = 0; i < cycles.length; i++) _cycle(context, i, cycles[i]),
        ],
      ),
    );
  }

  Widget _cycle(BuildContext context, int index, pb.MockCycle cycle) {
    final colors = Theme.of(context).colorScheme;
    final tables = {for (final e in cycle.edges) tableRefKey(e.child): e.child};
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final edge in cycle.edges)
            Text(
              '${tableRefLabel(edge.child)} → ${tableRefLabel(edge.parent)} '
              '(${edge.constraintName})',
              style: TextStyle(color: colors.onErrorContainer),
            ),
          for (var edgeIndex = 0; edgeIndex < cycle.edges.length; edgeIndex++)
            if (cycle.edges[edgeIndex].nullable)
              OutlinedButton(
                key: Key('mock-null-$index-$edgeIndex'),
                onPressed: () => onSetNull(cycle.edges[edgeIndex]),
                child: Text('Set ${_edgeName(cycle.edges[edgeIndex])} to NULL'),
              ),
          for (final table in tables.values)
            OutlinedButton(
              key: Key('mock-leave-out-$index-${tableRefKey(table)}'),
              onPressed: () => onLeaveOut(table),
              child: Text('Leave out ${tableRefLabel(table)}'),
            ),
        ],
      ),
    );
  }
}

String _edgeName(pb.MockCycleEdge edge) => edge.constraintName.isEmpty
    ? '${tableRefLabel(edge.child)} → ${tableRefLabel(edge.parent)}'
    : '${tableRefLabel(edge.child)}.${edge.constraintName}';
