import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/task_manager_controller.dart';
import '../application/sync_capability.dart';
import '../domain/task_models.dart';
import 'sync_slot_flows.dart';

TaskManagerController _manager(WidgetRef ref) =>
    ref.read(taskManagerControllerProvider.notifier);

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          key: const Key('confirm-cancel'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('confirm-accept'),
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                )
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<void> _withConfirmation(
  BuildContext context,
  Future<TaskActionOutcome> Function({required bool confirmed}) attempt, {
  required String action,
}) async {
  var outcome = await attempt(confirmed: false);
  if (!context.mounted) return;
  if (outcome is ActionNeedsConfirmation) {
    final failure = outcome.failure;
    final body = failure.hint.isEmpty
        ? failure.message
        : '${failure.message}\n\n${failure.hint}';
    final ok = await _confirm(
      context,
      title: 'Confirm on a production connection',
      body: body,
      action: action,
    );
    if (!ok || !context.mounted) return;
    outcome = await attempt(confirmed: true);
    if (!context.mounted) return;
  }
  if (outcome is ActionFailed) _snack(context, outcome.failure.message);
}

Future<void> runJobNowFlow(BuildContext context, WidgetRef ref, String jobId) =>
    _withConfirmation(
      context,
      ({required confirmed}) =>
          _manager(ref).runNow(jobId, confirmed: confirmed),
      action: 'Run now',
    );

Future<void> setJobEnabledFlow(
  BuildContext context,
  WidgetRef ref,
  String jobId, {
  required bool enabled,
}) => _withConfirmation(
  context,
  ({required confirmed}) =>
      _manager(ref).setEnabled(jobId, enabled: enabled, confirmed: confirmed),
  action: enabled ? 'Enable' : 'Disable',
);

Future<void> cancelRunFlow(
  BuildContext context,
  WidgetRef ref,
  String runId,
) async {
  final outcome = await _manager(ref).cancelRun(runId);
  if (context.mounted && outcome is ActionFailed) {
    _snack(context, outcome.failure.message);
  }
}

Future<void> deleteJobFlow(
  BuildContext context,
  WidgetRef ref,
  JobModel job,
) async {
  if (job.kind == JobKind.sync && ref.read(syncAvailableProvider)) {
    return deleteSyncJobFlow(context, ref, job);
  }
  final ok = await _confirm(
    context,
    title: 'Delete "${job.name}"?',
    body: 'The job and its run history are deleted. This cannot be undone.',
    action: 'Delete',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  final outcome = await _manager(ref).deleteJob(job.id);
  if (context.mounted && outcome is ActionFailed) {
    _snack(context, outcome.failure.message);
  }
}

Future<void> pruneHistoryFlow(
  BuildContext context,
  WidgetRef ref,
  JobModel job,
) async {
  final ok = await _confirm(
    context,
    title: 'Prune history of "${job.name}"?',
    body:
        'All finished runs of this job are deleted. Runs in progress are kept.',
    action: 'Prune',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  final outcome = await _manager(ref).pruneHistory(jobId: job.id);
  if (context.mounted && outcome is ActionFailed) {
    _snack(context, outcome.failure.message);
  }
}
