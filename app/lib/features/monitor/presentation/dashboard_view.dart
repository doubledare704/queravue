import 'package:material_ui/material_ui.dart';

import '../application/metrics_controller.dart';
import '../domain/monitor_models.dart';
import 'monitor_error_banner.dart';
import 'sparkline_painter.dart';

class MonitorDashboardView extends StatelessWidget {
  const MonitorDashboardView({
    super.key,
    required this.state,
    required this.onWindowChanged,
    required this.onRetry,
  });

  final MetricsState state;
  final ValueChanged<Duration> onWindowChanged;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final groups = state.groups;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      state.streaming ? Icons.sensors : Icons.sensors_off,
                      size: 16,
                      color: state.streaming
                          ? Colors.green
                          : cs.onSurfaceVariant,
                    ),
                    Text(
                      state.streaming
                          ? 'Live · every ${(state.intervalMs / 1000).toStringAsFixed(0)}s'
                          : 'Paused',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Window',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  SegmentedButton<Duration>(
                    key: const Key('monitor-window-selector'),
                    showSelectedIcon: false,
                    segments: [
                      for (final window in monitorWindowChoices)
                        ButtonSegment<Duration>(
                          value: window,
                          label: Text('${window.inMinutes}m'),
                        ),
                    ],
                    selected: {state.window},
                    onSelectionChanged: (selected) {
                      if (selected.isNotEmpty) onWindowChanged(selected.first);
                    },
                  ),
                ],
              ),
              const SizedBox(width: 8),
              IconButton(
                key: const Key('monitor-dashboard-retry'),
                tooltip: 'Reconnect metrics stream',
                icon: const Icon(Icons.refresh, size: 18),
                onPressed: onRetry,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (state.globalError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: MonitorErrorBanner(
              key: const Key('monitor-global-error'),
              error: state.globalError!,
              actionLabel: 'Reconnect',
              onAction: onRetry,
            ),
          ),
        Expanded(
          child: groups.isEmpty
              ? Center(
                  child: state.streaming && state.globalError == null
                      ? const CircularProgressIndicator()
                      : Text(
                          'No metrics reported yet.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: groups.length,
                  itemBuilder: (context, index) {
                    final group = groups[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _MetricGroupSection(
                        group: group,
                        descriptors: state.descriptorsFor(group),
                        state: state,
                        error: state.groupErrors[group],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MetricGroupSection extends StatelessWidget {
  const _MetricGroupSection({
    required this.group,
    required this.descriptors,
    required this.state,
    this.error,
  });

  final MetricGroup group;
  final List<MetricDescriptor> descriptors;
  final MetricsState state;
  final MonitorError? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          metricGroupLabel(group),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          MonitorErrorBanner(
            key: Key('monitor-group-error-${group.name}'),
            error: error!,
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final descriptor in descriptors)
              SizedBox(
                width: 224,
                child: MetricTile(
                  key: Key('metric-tile-${descriptor.key}'),
                  descriptor: descriptor,
                  value: state.latestValueFor(descriptor.key),
                  points: state.seriesFor(descriptor.key),
                  windowStartMs: state.windowStartMs,
                  windowEndMs: state.windowEndMs,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.descriptor,
    required this.value,
    required this.points,
    this.windowStartMs,
    this.windowEndMs,
  });

  final MetricDescriptor descriptor;
  final double? value;
  final List<SparklinePoint> points;
  final int? windowStartMs;
  final int? windowEndMs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final formatted = formatMetricValue(value, descriptor.unit);
    final tile = Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              descriptor.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              formatted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              width: double.infinity,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: SparklinePainter(
                    points: points,
                    unit: descriptor.unit,
                    lineColor: cs.primary,
                    baselineColor: cs.outlineVariant,
                    windowStartMs: windowStartMs,
                    windowEndMs: windowEndMs,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (descriptor.description.isEmpty) return tile;
    return Tooltip(message: descriptor.description, child: tile);
  }
}
