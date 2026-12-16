import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../application/activity_controller.dart';
import '../domain/monitor_models.dart';
import 'monitor_error_banner.dart';

class ActivityView extends StatelessWidget {
  const ActivityView({
    super.key,
    required this.state,
    required this.onToggleIncludeIdle,
    required this.onRefresh,
    required this.onCancelActivity,
    required this.onDismissActionError,
  });

  final ActivityState state;
  final ValueChanged<bool> onToggleIncludeIdle;
  final VoidCallback onRefresh;
  final Future<MonitorError?> Function(
    String activityId, {
    required bool terminate,
    required bool confirmed,
  })
  onCancelActivity;
  final VoidCallback onDismissActionError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final activities = state.activities;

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
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          key: const Key('activity-include-idle'),
                          value: state.includeIdle,
                          onChanged: (value) =>
                              onToggleIncludeIdle(value ?? false),
                        ),
                        GestureDetector(
                          onTap: () => onToggleIncludeIdle(!state.includeIdle),
                          child: const Text('Include idle'),
                        ),
                      ],
                    ),
                    Text(
                      '${activities.length} sessions · refreshes every 2s',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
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
                key: const Key('activity-refresh'),
                tooltip: 'Refresh activity',
                icon: const Icon(Icons.refresh, size: 18),
                onPressed: onRefresh,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: MonitorErrorBanner(
              key: const Key('activity-error'),
              error: state.error!,
              actionLabel: 'Retry',
              onAction: onRefresh,
            ),
          ),
        if (state.actionError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: MonitorErrorBanner(
              key: const Key('activity-action-error'),
              error: state.actionError!,
              onDismiss: onDismissActionError,
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = math.max(constraints.maxWidth, 860.0);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _ActivityHeader(),
                      const Divider(height: 1),
                      Expanded(
                        child: activities.isEmpty
                            ? Center(
                                child: Text(
                                  state.loading
                                      ? 'Loading activity…'
                                      : 'No matching server activity.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                key: const Key('activity-list'),
                                itemExtent: 46,
                                itemCount: activities.length,
                                itemBuilder: (context, index) {
                                  final entry = activities[index];
                                  return _ActivityRow(
                                    entry: entry,
                                    busy: state.cancellingId == entry.id,
                                    showCancel: state.cancelSupported,
                                    showTerminate: state.terminateSupported,
                                    onInspect: () =>
                                        _showDetails(context, entry),
                                    onConfirmCancel: (terminate) =>
                                        _confirmAndCancel(
                                          context,
                                          entry,
                                          terminate,
                                        ),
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

  Future<void> _confirmAndCancel(
    BuildContext context,
    ActivityEntry entry,
    bool terminate,
  ) async {
    final verb = terminate ? 'Terminate session' : 'Cancel query';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$verb ${entry.id}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              terminate
                  ? 'This ends server session ${entry.id}${entry.user.isNotEmpty ? ' (${entry.user})' : ''}.'
                  : 'This cancels the active statement on session ${entry.id}${entry.user.isNotEmpty ? ' (${entry.user})' : ''}.',
            ),
            if (entry.query.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                entry.query,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(ctx).textTheme.bodySmall
                    ?.copyWith(fontFamily: 'monospace'),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep running'),
          ),
          FilledButton(
            key: const Key('confirm-cancel-activity'),
            style: terminate
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                    foregroundColor: Theme.of(ctx).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(verb),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onCancelActivity(entry.id, terminate: terminate, confirmed: true);
    }
  }

  Future<void> _showDetails(BuildContext context, ActivityEntry entry) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Session ${entry.id}'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  [
                    if (entry.user.isNotEmpty) 'User: ${entry.user}',
                    if (entry.database.isNotEmpty) 'DB: ${entry.database}',
                    if (entry.client.isNotEmpty) 'Client: ${entry.client}',
                    if (entry.state.isNotEmpty) 'State: ${entry.state}',
                    'Duration: ${formatDurationMs(entry.durationMs)}',
                    if (entry.wait.isNotEmpty) 'Wait: ${entry.wait}',
                  ].join('  ·  '),
                ),
                if (entry.query.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SelectableText(
                    entry.query,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ],
                if (entry.details.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final stat in entry.details)
                        Chip(label: Text('${stat.label}: ${stat.value}')),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _ActivityHeader extends StatelessWidget {
  const _ActivityHeader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          SizedBox(width: 84, child: Text('ID', style: style)),
          SizedBox(width: 110, child: Text('User', style: style)),
          SizedBox(width: 110, child: Text('Database', style: style)),
          SizedBox(width: 110, child: Text('State', style: style)),
          SizedBox(width: 84, child: Text('Duration', style: style)),
          SizedBox(width: 110, child: Text('Wait', style: style)),
          Expanded(child: Text('Query', style: style)),
          const SizedBox(width: 84),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.entry,
    required this.busy,
    required this.showCancel,
    required this.showTerminate,
    required this.onInspect,
    required this.onConfirmCancel,
  });

  final ActivityEntry entry;
  final bool busy;
  final bool showCancel;
  final bool showTerminate;
  final VoidCallback onInspect;
  final ValueChanged<bool> onConfirmCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return InkWell(
      key: Key('activity-row-${entry.id}'),
      onTap: onInspect,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4)),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 84,
              child: Text(
                entry.id,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
            SizedBox(
              width: 110,
              child: Text(
                entry.user.isEmpty ? '—' : entry.user,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
            SizedBox(
              width: 110,
              child: Text(
                entry.database.isEmpty ? '—' : entry.database,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
            SizedBox(
              width: 110,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    entry.state.isEmpty ? 'unknown' : entry.state,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 84,
              child: Text(
                formatDurationMs(entry.durationMs),
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            SizedBox(
              width: 110,
              child: Text(
                entry.wait.isEmpty ? '—' : entry.wait,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
            Expanded(
              child: Text(
                entry.query.isEmpty ? '—' : entry.query,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
            SizedBox(
              width: 84,
              child: busy
                  ? const Center(
                      child: SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : entry.cancellable && (showCancel || showTerminate)
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (showCancel)
                          IconButton(
                            key: Key('activity-cancel-${entry.id}'),
                            tooltip: 'Cancel query',
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            icon: const Icon(Icons.cancel_outlined),
                            onPressed: () => unawaited(
                              Future.sync(() => onConfirmCancel(false)),
                            ),
                          ),
                        if (showTerminate)
                          IconButton(
                            key: Key('activity-terminate-${entry.id}'),
                            tooltip: 'Terminate session',
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            icon: Icon(
                              Icons.power_settings_new,
                              color: cs.error,
                            ),
                            onPressed: () => unawaited(
                              Future.sync(() => onConfirmCancel(true)),
                            ),
                          ),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
