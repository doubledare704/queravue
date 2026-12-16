import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/task_attention.dart';
import '../application/task_manager_actions.dart';

class TaskStatusItem extends ConsumerWidget {
  const TaskStatusItem({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(tasksAvailableProvider)) return const SizedBox.shrink();
    final running = ref.watch(runningTaskCountProvider);
    final failures = ref.watch(failuresSinceViewedProvider);
    final style = Theme.of(context).textTheme.labelSmall;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: InkWell(
        key: const Key('task-status-item'),
        onTap: () {
          if (openTaskManagerTab(ref)) return;
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(content: Text('Select a connection to open tasks')),
          );
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.schedule_outlined, size: 12),
            const SizedBox(width: 4),
            Text(
              running == 0 ? 'Tasks' : 'Tasks · $running running',
              key: const Key('task-status-label'),
              style: style,
            ),
            if (failures > 0) ...[
              const SizedBox(width: 6),
              Container(
                key: const Key('task-failure-badge'),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.error,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$failures',
                  style: style?.copyWith(
                    color: Theme.of(context).colorScheme.onError,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
