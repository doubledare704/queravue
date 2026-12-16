import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../domain/plan_compare.dart';
import '../domain/plan_scene.dart';

const planCompareRowHeight = 56.0;

class PlanCompareView extends StatefulWidget {
  const PlanCompareView({
    super.key,
    required this.beforeName,
    required this.afterName,
    required this.rows,
  });

  final String beforeName;
  final String afterName;
  final List<ComparedNode> rows;

  @override
  State<PlanCompareView> createState() => _PlanCompareViewState();
}

class _PlanCompareViewState extends State<PlanCompareView> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(
      (_scroll.offset + delta).clamp(0, _scroll.position.maxScrollExtent),
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.maybePop(context),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          _scrollBy(planCompareRowHeight),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          _scrollBy(-planCompareRowHeight),
      const SingleActivator(LogicalKeyboardKey.pageDown): () =>
          _scrollBy(planCompareRowHeight * 8),
      const SingleActivator(LogicalKeyboardKey.pageUp): () =>
          _scrollBy(-planCompareRowHeight * 8),
      const SingleActivator(LogicalKeyboardKey.home): () =>
          _scrollBy(-double.maxFinite),
      const SingleActivator(LogicalKeyboardKey.end): () =>
          _scrollBy(double.maxFinite),
    },
    child: Focus(
      autofocus: true,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                Expanded(child: _title(context, widget.beforeName)),
                Expanded(child: _title(context, widget.afterName)),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              key: const Key('plan-compare-list'),
              controller: _scroll,
              itemCount: widget.rows.length,
              itemBuilder: (context, index) =>
                  _CompareRow(row: widget.rows[index]),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _title(BuildContext context, String name) => Text(
    name,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.titleSmall,
  );
}

class _CompareRow extends StatelessWidget {
  const _CompareRow({required this.row});

  final ComparedNode row;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tint = switch (row.change) {
      PlanChange.added => Colors.green.withValues(alpha: 0.16),
      PlanChange.removed => colors.error.withValues(alpha: 0.14),
      PlanChange.matched => Colors.transparent,
    };
    return Semantics(
      label: switch (row.change) {
        PlanChange.added => 'Added',
        PlanChange.removed => 'Removed',
        PlanChange.matched => 'Matched',
      },
      child: Container(
        key: Key('plan-compare-${row.change.name}'),
        color: tint,
        constraints: const BoxConstraints(minHeight: planCompareRowHeight),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: _Side(node: row.before, depth: row.depth),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: _Side(
                  node: row.after,
                  depth: row.depth,
                  deltas: row.deltas,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({
    required this.node,
    required this.depth,
    this.deltas = const [],
  });

  final PlanNode? node;
  final int depth;
  final List<PlanDelta> deltas;

  @override
  Widget build(BuildContext context) {
    final shown = node;
    if (shown == null) return const SizedBox.shrink();
    final object = [
      if (shown.object.isNotEmpty) shown.object,
      if (shown.index.isNotEmpty) shown.index,
    ].join(' · ');
    return Padding(
      padding: EdgeInsets.fromLTRB(12.0 + depth * 16, 6, 8, 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            shown.label.isEmpty ? shown.operation.name : shown.label,
            overflow: TextOverflow.ellipsis,
          ),
          if (object.isNotEmpty)
            Text(
              object,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (deltas.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [for (final delta in deltas) _DeltaBadge(delta: delta)],
            ),
        ],
      ),
    );
  }
}

class _DeltaBadge extends StatelessWidget {
  const _DeltaBadge({required this.delta});

  final PlanDelta delta;

  @override
  Widget build(BuildContext context) {
    final worse = delta.after > delta.before;
    final percent = delta.before == 0
        ? ''
        : ' (${worse ? '+' : ''}'
              '${planNumber((delta.after - delta.before) / delta.before * 100)}%)';
    return Text(
      '${delta.label} ${planNumber(delta.before)} → '
      '${planNumber(delta.after)}$percent',
      key: Key('plan-delta-${delta.label}'),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: worse ? Colors.red.shade700 : Colors.green.shade700,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
