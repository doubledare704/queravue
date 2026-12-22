import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/task_manager_controller.dart';
import '../domain/task_format.dart';
import '../domain/task_models.dart';
import 'jobs_list.dart';
import '../../../shared/theme.dart';

const runRowHeight = 40.0;

enum RunFilter {
  all('All', {}),
  succeeded('Succeeded', {RunStatus.succeeded}),
  failed('Failed', {
    RunStatus.failed,
    RunStatus.timedOut,
    RunStatus.interrupted,
    RunStatus.abandoned,
  }),
  running('Running', {RunStatus.queued, RunStatus.running}),
  skipped('Skipped', {RunStatus.skipped, RunStatus.missed}),
  canceled('Canceled', {RunStatus.canceled});

  const RunFilter(this.label, this.statuses);

  final String label;
  final Set<RunStatus> statuses;
}

class RunHistoryList extends ConsumerWidget {
  const RunHistoryList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(taskManagerControllerProvider);
    final controller = ref.read(taskManagerControllerProvider.notifier);
    final filter = RunFilter.values.firstWhere(
      (f) => _sameStatuses(f.statuses, state.statusFilter),
      orElse: () => RunFilter.all,
    );
    final rows = state.runs.length + (state.hasMoreRuns ? 1 : 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Wrap(
            spacing: 6,
            children: [
              for (final f in RunFilter.values)
                ChoiceChip(
                  key: Key('run-filter-${f.name}'),
                  label: Text(f.label),
                  visualDensity: VisualDensity.compact,
                  selected: f == filter,
                  onSelected: (_) => controller.setStatusFilter(f.statuses),
                ),
            ],
          ),
        ),
        Expanded(
          child: state.runsFailure != null && state.runs.isEmpty
              ? _RunsError(
                  message: state.runsFailure!.message,
                  onRetry: controller.reloadRuns,
                )
              : state.runs.isEmpty && !state.loadingRuns
              ? const Center(key: Key('runs-empty'), child: Text('No runs yet'))
              : ListView.builder(
                  key: const Key('runs-list'),
                  itemExtent: scaledExtent(context, runRowHeight),
                  itemCount: rows,
                  itemBuilder: (context, i) {
                    if (i >= state.runs.length) {
                      if (state.runsFailure != null) {
                        return Center(
                          key: const Key('runs-more-error'),
                          child: TextButton(
                            key: const Key('runs-more-retry'),
                            onPressed: controller.loadMoreRuns,
                            child: Text(
                              '${state.runsFailure!.message} · Retry',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        );
                      }
                      Future.microtask(controller.loadMoreRuns);
                      return const Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    }
                    final run = state.runs[i];
                    return RunTile(
                      key: ValueKey(run.id),
                      run: run,
                      selected: run.id == state.selectedRunId,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

bool _sameStatuses<T>(Set<T> a, Set<T> b) =>
    a.length == b.length && a.containsAll(b);

class _RunsError extends StatelessWidget {
  const _RunsError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    key: const Key('runs-error'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message),
        TextButton(
          key: const Key('runs-retry'),
          onPressed: onRetry,
          child: const Text('Retry'),
        ),
      ],
    ),
  );
}

class RunTile extends ConsumerWidget {
  const RunTile({super.key, required this.run, required this.selected});

  final RunModel run;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final duration = run.duration(now);
    return Material(
      color: selected ? theme.colorScheme.primaryContainer : Colors.transparent,
      child: InkWell(
        key: Key('run-${run.id}'),
        onTap: () =>
            ref.read(taskManagerControllerProvider.notifier).selectRun(run.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(
                Icons.circle,
                size: 10,
                color: runStatusColor(context, run.status),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 84,
                child: Text(
                  runStatusLabel(run.status),
                  style: theme.textTheme.bodySmall,
                ),
              ),
              Expanded(
                child: Text(
                  formatInstant(run.startedAt ?? run.scheduledAt),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              if (duration != null)
                Text(
                  formatDuration(duration),
                  style: theme.textTheme.labelSmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
