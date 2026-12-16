import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/job_editor_controller.dart';
import '../application/sync_preflight_controller.dart';
import '../domain/sync_models.dart';
import '../domain/task_format.dart';
import 'job_editor_widgets.dart';
import 'sync_slot_flows.dart';

class SyncPreflightPanel extends ConsumerWidget {
  const SyncPreflightPanel({
    super.key,
    required this.request,
    required this.sync,
  });

  final JobEditorRequest request;
  final SyncDraft sync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(syncPreflightControllerProvider(request));
    final controller = ref.read(
      syncPreflightControllerProvider(request).notifier,
    );
    final editor = ref.read(jobEditorControllerProvider(request).notifier);
    final result = state.resultFor(sync);
    final stale = state.result != null && result == null;
    final ready =
        sync.tables.isNotEmpty &&
        sync.sourceConnectionId.isNotEmpty &&
        sync.targetConnectionId.isNotEmpty;

    return Column(
      key: const Key('sync-preflight'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonal(
            key: const Key('sync-run-preflight'),
            onPressed: ready && !state.running
                ? () => controller.run(sync)
                : null,
            child: Text(state.running ? 'Checking…' : 'Run preflight'),
          ),
        ),
        if (state.errorText != null)
          NoteText(
            state.errorText!,
            key: const Key('sync-preflight-error'),
            isError: true,
          ),
        if (stale)
          const NoteText(
            'The sync changed since the last preflight. Run it again.',
            key: Key('sync-preflight-stale'),
          ),
        if (result != null)
          _RevealOnMount(
            key: ValueKey(result),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (result.error != null)
                  NoteText(
                    result.error.toString(),
                    key: const Key('sync-preflight-failure'),
                    isError: true,
                  ),
                for (final check in result.checks) _CheckTile(check: check),
                if (result.willCreate.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const Text('On the source this will create:'),
                  for (final item in result.willCreate) Text('• $item'),
                ],
                if (result.orphans.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const Text('Slots that no job owns:'),
                  for (final orphan in result.orphans)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '• ${orphan.name}'
                            '${orphan.retainedBytes > 0 ? ' (${formatBytes(orphan.retainedBytes)} retained)' : ''}',
                          ),
                        ),
                        TextButton(
                          key: Key('sync-drop-orphan-${orphan.name}'),
                          onPressed: state.droppingOrphans.contains(orphan.name)
                              ? null
                              : () => dropOrphanFlow(
                                  context,
                                  controller,
                                  sourceConnectionId: sync.sourceConnectionId,
                                  name: orphan.name,
                                  from: result,
                                ),
                          child: const Text('Drop…'),
                        ),
                      ],
                    ),
                ],
                if (result.unboundedWal)
                  CheckboxListTile(
                    key: const Key('sync-allow-unbounded-wal'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'Let the slot keep unlimited WAL on the source',
                    ),
                    subtitle: const Text(
                      'While the job is stopped nothing limits the slot; '
                      'you get reminders as it grows.',
                    ),
                    value: sync.allowUnboundedWal,
                    onChanged: (v) =>
                        editor.updateSync(sync.copyWith(allowUnboundedWal: v)),
                  ),
                if (result.hasFailures)
                  state.accepted(sync)
                      ? const NoteText(
                          'Failed checks accepted. The sync may not start.',
                          key: Key('sync-preflight-accepted'),
                        )
                      : Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            key: const Key('sync-accept-failures'),
                            onPressed: () => controller.accept(sync),
                            child: const Text(
                              'Accept the failures and continue',
                            ),
                          ),
                        ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RevealOnMount extends StatefulWidget {
  const _RevealOnMount({super.key, required this.child});

  final Widget child;

  @override
  State<_RevealOnMount> createState() => _RevealOnMountState();
}

class _RevealOnMountState extends State<_RevealOnMount> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, duration: Duration.zero);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _CheckTile extends StatelessWidget {
  const _CheckTile({required this.check});

  final PreflightCheckModel check;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, color) = switch (check.severity) {
      PreflightSeverityModel.ok => (Icons.check_circle_outline, cs.primary),
      PreflightSeverityModel.warning => (Icons.warning_amber, cs.tertiary),
      PreflightSeverityModel.failed => (Icons.cancel_outlined, cs.error),
    };
    return ListTile(
      key: Key('sync-check-${check.name}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color, size: 20),
      title: Text(check.message.isEmpty ? check.name : check.message),
      subtitle:
          check.severity != PreflightSeverityModel.ok && check.fix.isNotEmpty
          ? Text('Fix: ${check.fix}', key: Key('sync-fix-${check.name}'))
          : null,
    );
  }
}
