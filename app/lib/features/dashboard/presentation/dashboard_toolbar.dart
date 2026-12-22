import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/application/editor_tabs.dart';
import '../application/dashboard_controller.dart';
import '../application/refresh_scheduler.dart';
import 'refresh/production_badge.dart';
import '../../../shared/theme.dart';

const refreshIntervalChoices = [0, 5, 10, 30, 60, 300];

String refreshIntervalLabel(int seconds) => switch (seconds) {
  0 => 'Off',
  < 60 => '$seconds s',
  _ => '${seconds ~/ 60} min',
};

class DashboardToolbar extends ConsumerWidget {
  const DashboardToolbar({
    super.key,
    required this.tab,
    required this.state,
    required this.refresh,
    required this.onAddTile,
    required this.onRefreshAll,
    required this.onSave,
  });

  final EditorTab tab;
  final DashboardState state;
  final RefreshSchedulerState refresh;
  final VoidCallback onAddTile;
  final VoidCallback onRefreshAll;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = state.dashboard.title.trim().isEmpty
        ? tab.title
        : state.dashboard.title;
    final saved = state.dashboard.refreshIntervalSeconds;
    final interval = saved > 0 && saved < refresh.minRefreshSeconds
        ? refresh.minRefreshSeconds
        : saved;
    final choices = {
      for (final s in refreshIntervalChoices)
        if (s == 0 || s >= refresh.minRefreshSeconds) s,
      interval,
    }.toList()..sort();
    return SizedBox(
      height: scaledExtent(context, 40),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            Icon(
              Icons.dashboard_outlined,
              size: 16,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                state.isDirty ? '$title •' : title,
                key: const Key('dashboard-title'),
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (refresh.hasProductionTiles) ...[
              const SizedBox(width: 8),
              ProductionBadge(minRefreshSeconds: refresh.minRefreshSeconds),
            ],
            const Spacer(),
            const Text('Auto-refresh'),
            const SizedBox(width: 6),
            DropdownButton<int>(
              key: const Key('dashboard-refresh-interval'),
              value: interval,
              isDense: true,
              underline: const SizedBox.shrink(),
              items: [
                for (final s in choices)
                  DropdownMenuItem(
                    value: s,
                    child: Text(refreshIntervalLabel(s)),
                  ),
              ],
              onChanged: state.canEdit
                  ? (s) => ref
                        .read(dashboardControllerProvider(tab.id).notifier)
                        .setRefreshInterval(s ?? 0)
                  : null,
            ),
            IconButton(
              key: const Key('dashboard-refresh'),
              tooltip: 'Refresh all tiles (F5)',
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: onRefreshAll,
            ),
            IconButton(
              key: const Key('dashboard-add-tile'),
              tooltip: 'Add tile',
              icon: const Icon(Icons.add_chart, size: 18),
              onPressed: state.canEdit ? onAddTile : null,
            ),
            IconButton(
              key: const Key('dashboard-save'),
              tooltip: 'Save dashboard',
              icon: const Icon(Icons.save_outlined, size: 18),
              onPressed: state.canSave && state.isDirty ? onSave : null,
            ),
          ],
        ),
      ),
    );
  }
}
