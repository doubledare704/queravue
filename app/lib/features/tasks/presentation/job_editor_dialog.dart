import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../agent/application/agent_controller.dart';
import '../../connections/application/connections_controller.dart';
import '../application/job_editor_controller.dart';
import '../application/sync_preflight_controller.dart';
import '../domain/task_format.dart';
import '../domain/task_models.dart';
import 'job_editor_compare_section.dart';
import 'job_editor_export_section.dart';
import 'job_editor_import_section.dart';
import 'job_editor_policy_section.dart';
import 'job_editor_script_section.dart';
import 'job_editor_sync_section.dart';
import 'job_editor_triggers_section.dart';
import 'job_editor_widgets.dart';
import 'jobs_list.dart' show ConnectionChip;

Future<JobSaved?> showJobEditor(
  BuildContext context,
  JobEditorRequest request,
) => showDialog<JobSaved>(
  context: context,
  barrierDismissible: false,
  builder: (_) => JobEditorDialog(request: request),
);

Future<bool> _confirmWrites(
  BuildContext context,
  JobNeedsConfirmation needed,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('job-confirm-dialog'),
      title: const Text('Confirm before saving'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(needed.failure.message),
          if (needed.failure.hint.isNotEmpty) Text(needed.failure.hint),
          if (needed.effects.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('This job will run:'),
            for (final effect in needed.effects) Text('• $effect'),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const Key('confirm-cancel'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('confirm-accept'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Confirm and save'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class JobEditorDialog extends ConsumerWidget {
  const JobEditorDialog({super.key, required this.request});

  final JobEditorRequest request;

  Future<void> _save(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(jobEditorControllerProvider(request).notifier);
    var outcome = await controller.save();
    if (!context.mounted) return;
    if (outcome is JobNeedsConfirmation) {
      if (!await _confirmWrites(context, outcome) || !context.mounted) return;
      outcome = await controller.save(confirmed: true);
      if (!context.mounted) return;
    }
    if (outcome is JobSaved) Navigator.of(context).pop(outcome);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(jobEditorControllerProvider(request));
    final theme = Theme.of(context);

    Widget body;
    switch (state.phase) {
      case EditorPhase.loading:
        body = const Center(child: CircularProgressIndicator());
      case EditorPhase.loadFailed:
        body = Center(
          child: Text(
            state.failure?.message ?? 'The job could not be loaded.',
            key: const Key('job-editor-load-failed'),
          ),
        );
      case EditorPhase.ready || EditorPhase.saving:
        body = _Form(request: request);
    }

    final syncBlocker = state.draft.kind == JobKind.sync
        ? ref
              .watch(syncPreflightControllerProvider(request))
              .blockerFor(state.draft.sync)
        : null;
    final problems = [...state.problems, ?syncBlocker];
    return AlertDialog(
      key: const Key('job-editor'),
      title: Text(state.draft.isNew ? 'New job' : 'Edit job'),
      content: SizedBox(width: 760, height: 620, child: body),
      actions: [
        if (state.phase == EditorPhase.ready && problems.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              problems.first,
              key: const Key('job-editor-problem'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        TextButton(
          key: const Key('job-editor-cancel'),
          onPressed: state.busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('job-editor-save'),
          onPressed: state.canSave && syncBlocker == null && !state.busy
              ? () => _save(context, ref)
              : null,
          child: Text(state.busy ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

class _Form extends ConsumerWidget {
  const _Form({required this.request});

  final JobEditorRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(jobEditorControllerProvider(request));
    final controller = ref.read(jobEditorControllerProvider(request).notifier);
    final draft = state.draft;
    final connections =
        ref.watch(connectionsControllerProvider).value ?? const [];
    final agentOn = ref.watch(
      agentControllerProvider.select((a) => a.enabled && a.running),
    );
    final validation = state.validation;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!agentOn) _OnlyWhileOpenBanner(),
          CommitTextField(
            key: const Key('job-name'),
            value: draft.name,
            label: 'Name',
            onChanged: controller.setName,
          ),
          const SizedBox(height: 12),
          if (draft.kind != JobKind.sync)
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: const Key('job-connection'),
                    initialValue:
                        connections.any((c) => c.id == draft.connectionId)
                        ? draft.connectionId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Connection',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final c in connections)
                        DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            c.production ? '${c.name} · production' : c.name,
                          ),
                        ),
                    ],
                    onChanged: (id) {
                      if (id != null) controller.setConnection(id);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                if (draft.connectionId.isNotEmpty)
                  ConnectionChip(connectionId: draft.connectionId),
              ],
            ),
          const SizedBox(height: 12),
          SegmentedButton<JobKind>(
            key: const Key('job-kind'),
            segments: [
              for (final k in state.offeredKinds)
                ButtonSegment(value: k, label: Text(jobKindLabel(k))),
            ],
            emptySelectionAllowed: true,
            selected: state.kindOffered ? {draft.kind} : const {},
            onSelectionChanged: (v) {
              if (v.isNotEmpty) controller.setKind(v.first);
            },
          ),
          const SizedBox(height: 16),
          switch (draft.kind) {
            JobKind.script => ScriptSection(request: request),
            JobKind.export => ExportSection(request: request),
            JobKind.import => ImportSection(request: request),
            JobKind.compare => CompareSection(request: request),
            JobKind.sync => SyncSection(request: request),
            _ => const NoteText('This job kind cannot be edited here.'),
          },
          TriggersSection(request: request),
          PolicySection(request: request),
          NotificationsSection(request: request),
          SwitchListTile(
            key: const Key('job-enabled'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Enabled'),
            value: draft.enabled,
            onChanged: controller.setEnabled,
          ),
          if (validation != null)
            for (final error in validation.errors)
              NoteText(
                error.message,
                key: const Key('job-validation-error'),
                isError: true,
              ),
          if (state.failure != null)
            NoteText(
              state.failure!.isConflict
                  ? 'This job was changed elsewhere. Close the editor and open it again.'
                  : state.failure!.message,
              key: const Key('job-save-error'),
              isError: true,
            ),
        ],
      ),
    );
  }
}

class _OnlyWhileOpenBanner extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final error = ref.watch(agentControllerProvider.select((a) => a.error));
    return Container(
      key: const Key('job-agent-banner'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: cs.secondaryContainer,
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'This job runs only while Queravue is open.'
              '${error == null ? '' : ' $error'}',
            ),
          ),
          TextButton(
            key: const Key('job-enable-agent'),
            onPressed: () =>
                ref.read(agentControllerProvider.notifier).enable(),
            child: const Text('Enable agent'),
          ),
        ],
      ),
    );
  }
}
