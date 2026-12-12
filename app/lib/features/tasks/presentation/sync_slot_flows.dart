import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../application/task_manager_controller.dart';
import '../data/job_editor_repository.dart';
import '../data/sync_repository.dart';
import '../domain/sync_format.dart';
import '../domain/sync_models.dart';
import '../domain/task_format.dart';
import '../domain/task_models.dart';

Future<bool> _ask(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('sync-slot-dialog'),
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
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(message)));
}

Future<String> _slotName(WidgetRef ref, JobModel job) async {
  final loaded = await ref.read(jobEditorRepositoryProvider).getJob(job.id);
  return syncSlotName(job.id, loaded.value?.sync.sourceHandle ?? '');
}

String _stateText(DropSlotResult first) {
  final failure = first.failure;
  if (failure == null) return '';
  return failure.hint.isEmpty ? failure.message : failure.hint;
}

/// First call reports the slot state; the confirmed call drops it.
Future<DropSlotResult?> _confirmedDrop(
  BuildContext context,
  WidgetRef ref,
  JobModel job, {
  required String title,
  required String action,
  required String effect,
}) async {
  final repo = ref.read(syncRepositoryProvider);
  final DropSlotResult first;
  try {
    first = await repo.dropSlot(job.id, confirmed: false);
  } on Object catch (e) {
    if (context.mounted) _snack(context, _errorText(e));
    return null;
  }
  if (first.dropped) return first;
  if (!first.needsConfirmation) {
    if (context.mounted) {
      _snack(
        context,
        first.failure?.message ?? 'The slot could not be checked.',
      );
    }
    return null;
  }
  final slot = await _slotName(ref, job);
  if (!context.mounted) return null;
  final ok = await _ask(
    context,
    title: title,
    body:
        'Slot and publication "$slot" on the source will be dropped. $effect'
        '\n\n${_stateText(first)}',
    action: action,
  );
  if (!ok) return null;
  try {
    return await repo.dropSlot(job.id, confirmed: true);
  } on Object catch (e) {
    if (context.mounted) _snack(context, _errorText(e));
    return null;
  }
}

String _errorText(Object e) => e is GrpcError
    ? (e.message ?? 'The slot request failed.')
    : 'Core is not connected.';

Future<void> dropSlotFlow(
  BuildContext context,
  WidgetRef ref,
  JobModel job,
) async {
  final result = await _confirmedDrop(
    context,
    ref,
    job,
    title: 'Drop the slot of "${job.name}"?',
    action: 'Drop slot',
    effect: 'The job stops and its checkpoint is reset; the next start copies again.',
  );
  if (result == null || !context.mounted) return;
  _snack(
    context,
    result.dropped
        ? 'The slot was dropped.'
        : (result.failure?.hint.isNotEmpty ?? false)
        ? '${result.failure!.message} ${result.failure!.hint}'
        : result.failure?.message ?? 'The slot could not be dropped.',
  );
}

Future<void> deleteSyncJobFlow(
  BuildContext context,
  WidgetRef ref,
  JobModel job,
) async {
  final result = await _confirmedDrop(
    context,
    ref,
    job,
    title: 'Delete "${job.name}" and drop its slot?',
    action: 'Delete and drop slot',
    effect:
        'The job and its run history are then deleted. This cannot be undone.',
  );
  if (result == null || !context.mounted) return;
  if (!result.dropped) {
    if (!result.sourceUnreachable) {
      _snack(
        context,
        result.failure?.message ?? 'The slot could not be dropped.',
      );
      return;
    }
    final slot = await _slotName(ref, job);
    if (!context.mounted) return;
    final anyway = await _ask(
      context,
      title: 'The source cannot be reached',
      body:
          'Slot "$slot" cannot be confirmed as removed. Delete the job '
          'anyway? The slot stays on the source and keeps retaining WAL until '
          'you drop it there.',
      action: 'Delete anyway',
    );
    if (!anyway || !context.mounted) return;
  }
  final outcome = await ref
      .read(taskManagerControllerProvider.notifier)
      .deleteJob(job.id);
  if (context.mounted && outcome is ActionFailed) {
    _snack(context, outcome.failure.message);
  }
}

String _failureText(DropOrphanResult result) {
  final failure = result.failure;
  if (failure == null) return 'The slot could not be dropped.';
  return failure.hint.isEmpty
      ? failure.message
      : '${failure.message} ${failure.hint}';
}

/// Returns true when the orphan is gone from the source.
Future<bool> dropOrphanFlow(
  BuildContext context,
  WidgetRef ref, {
  required String sourceConnectionId,
  required String name,
}) async {
  final repo = ref.read(syncRepositoryProvider);
  Future<DropOrphanResult?> call({
    required bool confirmed,
    bool productionConfirmed = false,
  }) async {
    try {
      return await repo.dropOrphan(
        sourceConnectionId,
        name,
        confirmed: confirmed,
        productionConfirmed: productionConfirmed,
      );
    } on Object catch (e) {
      if (context.mounted) _snack(context, _errorText(e));
      return null;
    }
  }

  var result = await call(confirmed: false);
  if (result == null) return false;
  if (result.needsConfirmation) {
    if (!context.mounted) return false;
    final retained = result.retainedBytes > 0
        ? ' It retains ${formatBytes(result.retainedBytes)} of WAL.'
        : '';
    final ok = await _ask(
      context,
      title: 'Drop the orphan slot "$name"?',
      body:
          'Slot and publication "$name" on the source will be dropped.'
          '$retained\n\n${result.failure!.hint}',
      action: 'Drop slot',
    );
    if (!ok) return false;
    result = await call(confirmed: true);
    if (result == null) return false;
  }
  if (result.needsConfirmation && result.production) {
    if (!context.mounted) return false;
    final ok = await _ask(
      context,
      title: 'Drop "$name" in production?',
      body:
          'The source connection is flagged production. Slot and publication '
          '"$name" will be dropped there.',
      action: 'Drop in production',
    );
    if (!ok) return false;
    result = await call(confirmed: true, productionConfirmed: true);
    if (result == null) return false;
  }
  if (!context.mounted) return result.dropped;
  _snack(
    context,
    result.dropped ? 'The orphan slot was dropped.' : _failureText(result),
  );
  return result.dropped;
}
