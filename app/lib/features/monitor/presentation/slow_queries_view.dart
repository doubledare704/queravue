import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../application/slow_queries_controller.dart';
import '../domain/monitor_models.dart';
import 'monitor_error_banner.dart';

class SlowQueriesView extends StatelessWidget {
  const SlowQueriesView({
    super.key,
    required this.state,
    required this.isProduction,
    required this.canOpenSqlEditor,
    required this.onSortChanged,
    required this.onLimitChanged,
    required this.onRefresh,
    required this.onExplain,
    this.onOpenEnableCommand,
  });

  final SlowQueriesState state;
  final bool isProduction;
  final bool canOpenSqlEditor;
  final ValueChanged<SlowQuerySort> onSortChanged;
  final ValueChanged<int> onLimitChanged;
  final VoidCallback onRefresh;
  final ValueChanged<SlowQueryEntry> onExplain;
  final ValueChanged<String>? onOpenEnableCommand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final unavailableSources = [
      for (final source in state.sources)
        if (!source.available) source,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Sort',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SegmentedButton<SlowQuerySort>(
                              key: const Key('slow-queries-sort'),
                              showSelectedIcon: false,
                              segments: [
                                for (final sort in SlowQuerySort.values)
                                  ButtonSegment<SlowQuerySort>(
                                    value: sort,
                                    label: Text(slowQuerySortLabel(sort)),
                                  ),
                              ],
                              selected: {state.sort},
                              onSelectionChanged: (selected) {
                                if (selected.isNotEmpty) {
                                  onSortChanged(selected.first);
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Limit',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        DropdownButton<int>(
                          key: const Key('slow-queries-limit'),
                          value: slowQueryLimitChoices.contains(state.limit)
                              ? state.limit
                              : 50,
                          items: [
                            for (final limit in slowQueryLimitChoices)
                              DropdownMenuItem<int>(
                                value: limit,
                                child: Text('$limit'),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) onLimitChanged(value);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (state.loading)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              IconButton(
                key: const Key('slow-queries-refresh'),
                tooltip: 'Refresh slow queries',
                icon: const Icon(Icons.refresh, size: 18),
                onPressed: onRefresh,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (state.sourcesError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: MonitorErrorBanner(
              key: const Key('slow-queries-sources-error'),
              error: state.sourcesError!,
            ),
          ),
        if (unavailableSources.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final source in unavailableSources) ...[
                  _SlowQuerySourceBanner(
                    source: source,
                    isProduction: isProduction,
                    canOpenSqlEditor: canOpenSqlEditor,
                    onOpenEnableCommand: onOpenEnableCommand,
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        if (state.queriesError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: MonitorErrorBanner(
              key: const Key('slow-queries-error'),
              error: state.queriesError!,
              actionLabel: 'Retry',
              onAction: onRefresh,
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = math.max(constraints.maxWidth, 920.0);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SlowQueriesHeader(
                        sort: state.sort,
                        onSortChanged: onSortChanged,
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: state.queries.isEmpty
                            ? Center(
                                child: Text(
                                  state.loading
                                      ? 'Loading slow queries…'
                                      : 'No slow queries recorded.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                key: const Key('slow-queries-list'),
                                itemExtent: 52,
                                itemCount: state.queries.length,
                                itemBuilder: (context, index) {
                                  final query = state.queries[index];
                                  return _SlowQueryRow(
                                    index: index,
                                    query: query,
                                    onExplain: () => onExplain(query),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SlowQuerySourceBanner extends StatelessWidget {
  const _SlowQuerySourceBanner({
    required this.source,
    required this.isProduction,
    required this.canOpenSqlEditor,
    this.onOpenEnableCommand,
  });

  final SlowQuerySource source;
  final bool isProduction;
  final bool canOpenSqlEditor;
  final ValueChanged<String>? onOpenEnableCommand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final reason = source.reason;
    final hint = reason?.hint ?? '';
    final isUnavailable = reason?.isUnavailable ?? false;
    final showEnableCommand = isUnavailable && !isProduction && hint.isNotEmpty;

    return Container(
      key: Key('slow-query-source-banner-${source.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: cs.onTertiaryContainer.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                reason?.isPermission == true
                    ? Icons.lock_outline
                    : Icons.info_outline,
                size: 16,
                color: cs.onTertiaryContainer,
              ),
              Text(
                '${source.name} (${slowQuerySourceKindLabel(source.kind)})',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: cs.onTertiaryContainer,
                ),
              ),
              if (isProduction)
                Text(
                  'Production connection',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onTertiaryContainer.withValues(alpha: 0.8),
                  ),
                ),
            ],
          ),
          if (reason != null && reason.message.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              reason.message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onTertiaryContainer,
              ),
            ),
          ],
          if (hint.isNotEmpty && !showEnableCommand) ...[
            const SizedBox(height: 4),
            Text(
              hint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onTertiaryContainer,
                fontFamily: 'monospace',
                fontSize: 11,
              ),
            ),
          ],
          if (showEnableCommand) ...[
            const SizedBox(height: 6),
            Container(
              key: Key('slow-query-enable-command-${source.name}'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: cs.surface.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(4),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final label = Text(
                    'Enable command: ',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  );
                  final code = SelectableText(
                    hint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  );
                  final copyButton = IconButton(
                    tooltip: 'Copy enable command',
                    icon: const Icon(Icons.copy_outlined, size: 14),
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: hint)),
                  );
                  final openButton =
                      canOpenSqlEditor && onOpenEnableCommand != null
                      ? TextButton(
                          onPressed: () => onOpenEnableCommand!(hint),
                          child: const Text('Open in editor'),
                        )
                      : null;
                  if (constraints.maxWidth < 520) {
                    return Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [label, code, copyButton, ?openButton],
                    );
                  }
                  return Row(
                    children: [
                      label,
                      Expanded(child: code),
                      copyButton,
                      ?openButton,
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SlowQueriesHeader extends StatelessWidget {
  const _SlowQueriesHeader({required this.sort, required this.onSortChanged});

  final SlowQuerySort sort;
  final ValueChanged<SlowQuerySort> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(child: Text('Query', style: style)),
          SizedBox(width: 96, child: Text('Source', style: style)),
          SizedBox(width: 96, child: Text('Target', style: style)),
          SizedBox(
            width: 72,
            child: _SortHeaderCell(
              label: 'Calls',
              active: sort == SlowQuerySort.calls,
              onTap: () => onSortChanged(SlowQuerySort.calls),
            ),
          ),
          SizedBox(
            width: 92,
            child: _SortHeaderCell(
              label: 'Total time',
              active: sort == SlowQuerySort.totalTime,
              onTap: () => onSortChanged(SlowQuerySort.totalTime),
            ),
          ),
          SizedBox(
            width: 92,
            child: _SortHeaderCell(
              label: 'Mean time',
              active: sort == SlowQuerySort.meanTime,
              onTap: () => onSortChanged(SlowQuerySort.meanTime),
            ),
          ),
          SizedBox(width: 76, child: Text('Max', style: style)),
          SizedBox(width: 64, child: Text('Rows', style: style)),
          const SizedBox(width: 104),
        ],
      ),
    );
  }
}

class _SortHeaderCell extends StatelessWidget {
  const _SortHeaderCell({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: active ? cs.primary : cs.onSurfaceVariant,
    );
    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(label, overflow: TextOverflow.ellipsis, style: style),
          ),
          if (active) Icon(Icons.arrow_drop_down, size: 16, color: cs.primary),
        ],
      ),
    );
  }
}

class _SlowQueryRow extends StatelessWidget {
  const _SlowQueryRow({
    required this.index,
    required this.query,
    required this.onExplain,
  });

  final int index;
  final SlowQueryEntry query;
  final VoidCallback onExplain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final target = query.collection.isNotEmpty
        ? '${query.database}.${query.collection}'
        : query.database;
    final tabular = theme.textTheme.bodySmall?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Container(
      key: Key('slow-query-row-$index'),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: query.displayText,
              child: Text(
                query.displayText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 88,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  slowQuerySourceKindLabel(query.source),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 96,
            child: Text(
              target.isEmpty ? '—' : target,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ),
          SizedBox(
            width: 72,
            child: Text(
              formatCompactCount(query.calls),
              overflow: TextOverflow.ellipsis,
              style: tabular,
            ),
          ),
          SizedBox(
            width: 92,
            child: Text(
              formatDurationMs(query.totalMs),
              overflow: TextOverflow.ellipsis,
              style: tabular,
            ),
          ),
          SizedBox(
            width: 92,
            child: Text(
              formatDurationMs(query.meanMs),
              overflow: TextOverflow.ellipsis,
              style: tabular,
            ),
          ),
          SizedBox(
            width: 76,
            child: Text(
              formatDurationMs(query.maxMs),
              overflow: TextOverflow.ellipsis,
              style: tabular,
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              formatCompactCount(query.rows),
              overflow: TextOverflow.ellipsis,
              style: tabular,
            ),
          ),
          SizedBox(
            width: 104,
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: Key('slow-query-explain-$index'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: onExplain,
                child: const Text('Explain', maxLines: 1, softWrap: false),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
