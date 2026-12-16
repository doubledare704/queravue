import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/job_editor_opener.dart';
import '../application/task_attention.dart';
import '../application/task_manager_controller.dart';
import '../application/tasks_controller.dart';
import '../domain/task_format.dart';
import '../application/sync_capability.dart';
import '../domain/task_models.dart';
import 'sync_status_panel.dart';
import 'agent_banner.dart';
import 'jobs_list.dart';
import 'run_detail_panel.dart';
import 'run_history_list.dart';
import 'run_log_view.dart';
import 'task_manager_flows.dart';

const cancelRevealDelay = Duration(milliseconds: 300);

class TaskManagerTabView extends ConsumerStatefulWidget {
  const TaskManagerTabView({super.key});

  @override
  ConsumerState<TaskManagerTabView> createState() => _TaskManagerTabViewState();
}

class _TaskManagerTabViewState extends ConsumerState<TaskManagerTabView> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(taskFailuresViewedAtProvider.notifier).markViewed();
    });
  }

  RunModel? _activeRunOfSelected() {
    final jobId = ref.read(taskManagerControllerProvider).selectedJobId;
    return ref
        .read(tasksControllerProvider)
        .activeRuns
        .values
        .where((r) => r.jobId == jobId)
        .firstOrNull;
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts() {
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final manager = ref.read(taskManagerControllerProvider.notifier);
    SingleActivator primary(LogicalKeyboardKey key) =>
        SingleActivator(key, meta: mac, control: !mac);
    return {
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          manager.moveJobSelection(1),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          manager.moveJobSelection(-1),
      const SingleActivator(LogicalKeyboardKey.enter): manager.selectNewestRun,
      const SingleActivator(LogicalKeyboardKey.space): () {
        final job = _selectedJob();
        if (job != null && !job.isInvalid) {
          setJobEnabledFlow(context, ref, job.id, enabled: !job.enabled);
        }
      },
      primary(LogicalKeyboardKey.keyR): () {
        final job = _selectedJob();
        if (job != null && !job.isInvalid) {
          runJobNowFlow(context, ref, job.id);
        }
      },
      primary(LogicalKeyboardKey.period): () {
        final run = _activeRunOfSelected();
        if (run != null) cancelRunFlow(context, ref, run.id);
      },
    };
  }

  JobModel? _selectedJob() {
    final id = ref.read(taskManagerControllerProvider).selectedJobId;
    return id == null ? null : ref.read(tasksControllerProvider).jobById(id);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(failuresSinceViewedProvider, (_, count) {
      if (count > 0) {
        ref.read(taskFailuresViewedAtProvider.notifier).markViewed();
      }
    });
    final connection = ref.watch(
      tasksControllerProvider.select((s) => s.connection),
    );
    if (connection == TasksConnection.unavailable) {
      return const Center(
        key: Key('tasks-unavailable'),
        child: Text('Scheduled tasks are not available in this core.'),
      );
    }
    return CallbackShortcuts(
      bindings: _shortcuts(),
      child: Focus(
        autofocus: true,
        child: Column(
          key: const Key('task-manager'),
          children: [
            const AgentBanner(),
            if (connection == TasksConnection.reconnecting)
              const _Notice(
                key: Key('tasks-reconnecting'),
                text: 'Reconnecting to the task service…',
              ),
            Expanded(
              child: connection == TasksConnection.connecting
                  ? const Center(child: CircularProgressIndicator())
                  : Row(
                      children: [
                        const SizedBox(width: 340, child: JobsList()),
                        const VerticalDivider(width: 1),
                        const Expanded(child: _JobPane()),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    color: Theme.of(context).colorScheme.tertiaryContainer,
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

class _JobPane extends ConsumerWidget {
  const _JobPane();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedId = ref.watch(
      taskManagerControllerProvider.select((s) => s.selectedJobId),
    );
    final job = selectedId == null
        ? null
        : ref.watch(
            tasksControllerProvider.select((s) => s.jobById(selectedId)),
          );
    if (job == null) {
      return const Center(
        key: Key('job-pane-empty'),
        child: Text('Select a job'),
      );
    }
    final detail = ref.watch(
      taskManagerControllerProvider.select((s) => s.detail),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _JobHeader(job: job),
        const Divider(height: 1),
        if (job.kind == JobKind.sync && ref.watch(syncAvailableProvider))
          SyncStatusPanel(key: ValueKey('sync-${job.id}'), job: job),
        Expanded(
          child: Row(
            children: [
              const SizedBox(width: 360, child: RunHistoryList()),
              const VerticalDivider(width: 1),
              Expanded(
                child: detail == null
                    ? const Center(
                        key: Key('run-pane-empty'),
                        child: Text('Select a run'),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Flexible(flex: 2, child: RunDetailPanel(run: detail)),
                          const Divider(height: 1),
                          Expanded(
                            flex: 3,
                            child: RunLogView(
                              key: ValueKey(detail.id),
                              runId: detail.id,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _JobHeader extends ConsumerWidget {
  const _JobHeader({required this.job});

  final JobModel job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final activeRun = ref.watch(
      tasksControllerProvider.select(
        (s) => s.activeRuns.values.where((r) => r.jobId == job.id).firstOrNull,
      ),
    );
    final opener = ref.watch(jobEditorOpenerProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(jobKindIcon(job.kind), size: 18),
          Text(job.name, style: theme.textTheme.titleMedium),
          Text(jobKindLabel(job.kind), style: theme.textTheme.bodySmall),
          ConnectionChip(connectionId: job.connectionId),
          FilledButton.tonalIcon(
            key: const Key('job-run-now'),
            onPressed: job.isInvalid
                ? null
                : () => runJobNowFlow(context, ref, job.id),
            icon: const Icon(Icons.play_arrow, size: 18),
            label: const Text('Run now'),
          ),
          if (activeRun != null)
            CancelRunButton(
              key: ValueKey('cancel-${activeRun.id}'),
              onCancel: () => cancelRunFlow(context, ref, activeRun.id),
            ),
          TextButton(
            key: const Key('job-edit'),
            onPressed: opener == null
                ? null
                : () => opener(context, jobId: job.id, duplicate: false),
            child: const Text('Edit'),
          ),
          TextButton(
            key: const Key('job-duplicate'),
            onPressed: opener == null
                ? null
                : () => opener(context, jobId: job.id, duplicate: true),
            child: const Text('Duplicate'),
          ),
          TextButton(
            key: const Key('job-prune'),
            onPressed: () => pruneHistoryFlow(context, ref, job),
            child: const Text('Prune history'),
          ),
          TextButton(
            key: const Key('job-delete'),
            onPressed: () => deleteJobFlow(context, ref, job),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class CancelRunButton extends StatefulWidget {
  const CancelRunButton({super.key, required this.onCancel});

  final VoidCallback onCancel;

  @override
  State<CancelRunButton> createState() => _CancelRunButtonState();
}

class _CancelRunButtonState extends State<CancelRunButton> {
  Timer? _timer;
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(cancelRevealDelay, () {
      if (mounted) setState(() => _revealed = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_revealed) return const SizedBox.shrink();
    return OutlinedButton.icon(
      key: const Key('job-cancel'),
      onPressed: widget.onCancel,
      icon: const Icon(Icons.stop, size: 18),
      label: const Text('Cancel'),
    );
  }
}
