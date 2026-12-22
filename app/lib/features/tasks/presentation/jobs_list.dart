import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../../connections/domain/models.dart';
import '../../connections/presentation/connection_actions.dart';
import '../application/job_editor_opener.dart';
import '../application/sync_capability.dart';
import '../application/sync_status_controller.dart';
import '../application/task_manager_controller.dart';
import '../application/tasks_controller.dart';
import '../domain/sync_format.dart';
import '../domain/task_format.dart';
import '../domain/task_models.dart';
import 'task_manager_flows.dart';
import '../../../shared/theme.dart';

const jobRowHeight = 64.0;

IconData jobKindIcon(JobKind kind) => switch (kind) {
  JobKind.script => Icons.code,
  JobKind.export => Icons.file_download_outlined,
  JobKind.import => Icons.file_upload_outlined,
  JobKind.compare => Icons.compare_arrows,
  JobKind.sync => Icons.sync,
  JobKind.unspecified => Icons.schedule,
};

Color runStatusColor(BuildContext context, RunStatus status) {
  final cs = Theme.of(context).colorScheme;
  return switch (status) {
    RunStatus.succeeded => cs.success,
    RunStatus.running || RunStatus.queued => cs.primary,
    RunStatus.failed ||
    RunStatus.timedOut ||
    RunStatus.interrupted ||
    RunStatus.abandoned => cs.error,
    _ => cs.outline,
  };
}

final jobConnectionProvider = Provider.family<ConnectionProfile?, String>(
  (ref, id) => ref
      .watch(connectionsControllerProvider)
      .value
      ?.where((p) => p.id == id)
      .firstOrNull,
);

class ConnectionChip extends ConsumerWidget {
  const ConnectionChip({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(jobConnectionProvider(connectionId));
    final tagged = profile == null ? null : colorTagColor(profile.color);
    final color = profile?.production == true
        ? Colors.red
        : tagged ?? Theme.of(context).colorScheme.outline;
    return Container(
      key: Key('connection-chip-$connectionId'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        border: Border.all(color: color.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        profile?.name ?? 'Missing connection',
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}

class JobsList extends ConsumerWidget {
  const JobsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksControllerProvider);
    final selected = ref.watch(
      taskManagerControllerProvider.select((s) => s.selectedJobId),
    );
    final opener = ref.watch(jobEditorOpenerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Row(
            children: [
              Text('Jobs', style: Theme.of(context).textTheme.titleSmall),
              const Spacer(),
              Flexible(
                flex: 4,
                child: TextButton.icon(
                  key: const Key('new-job'),
                  onPressed: opener == null
                      ? null
                      : () => opener(context, jobId: null, duplicate: false),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text(
                    'New job…',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: tasks.jobs.isEmpty
              ? const Center(key: Key('jobs-empty'), child: Text('No jobs yet'))
              : ListView.builder(
                  key: const Key('jobs-list'),
                  itemExtent: scaledExtent(context, jobRowHeight),
                  itemCount: tasks.jobs.length,
                  itemBuilder: (context, i) {
                    final job = tasks.jobs[i];
                    return JobTile(
                      key: ValueKey(job.id),
                      job: job,
                      selected: job.id == selected,
                      run:
                          tasks.activeRuns.values
                              .where((r) => r.jobId == job.id)
                              .firstOrNull ??
                          tasks.lastRunByJob[job.id],
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class JobTile extends ConsumerWidget {
  const JobTile({
    super.key,
    required this.job,
    required this.selected,
    required this.run,
  });

  final JobModel job;
  final bool selected;
  final RunModel? run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final status = run?.status;
    return Material(
      color: selected ? theme.colorScheme.primaryContainer : Colors.transparent,
      child: InkWell(
        key: Key('job-${job.id}'),
        onTap: () =>
            ref.read(taskManagerControllerProvider.notifier).selectJob(job.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(jobKindIcon(job.kind), size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.name,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: ConnectionChip(connectionId: job.connectionId),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            job.isInvalid
                                ? job.definitionError!.message
                                : nextRunLabel(job, run, now),
                            key: Key('job-next-${job.id}'),
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (job.kind == JobKind.sync &&
                  !job.enabled &&
                  ref.watch(syncAvailableProvider))
                _StoppedSlotBadge(jobId: job.id),
              if (status != null)
                Tooltip(
                  message: runStatusLabel(status),
                  child: Icon(
                    Icons.circle,
                    key: Key('job-status-${job.id}'),
                    size: 10,
                    color: runStatusColor(context, status),
                  ),
                ),
              Semantics(
                label: 'Enable ${job.name}',
                child: Switch(
                  key: Key('job-enabled-${job.id}'),
                  value: job.enabled,
                  onChanged: job.isInvalid
                      ? null
                      : (value) => setJobEnabledFlow(
                          context,
                          ref,
                          job.id,
                          enabled: value,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoppedSlotBadge extends ConsumerWidget {
  const _StoppedSlotBadge({required this.jobId});

  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusControllerProvider(jobId)).status;
    final label = status == null ? null : stoppedSlotLabel(status);
    if (label == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: '$label on the source. Open the job to drop the slot.',
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Icon(
          Icons.storage,
          key: Key('job-slot-$jobId'),
          size: 16,
          color: cs.error,
        ),
      ),
    );
  }
}
