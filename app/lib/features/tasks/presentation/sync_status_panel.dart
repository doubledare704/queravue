import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/sync_status_controller.dart';
import '../domain/sync_format.dart';
import '../domain/sync_models.dart';
import '../domain/task_format.dart';
import '../domain/task_models.dart';
import 'sync_slot_flows.dart';

class SyncStatusPanel extends ConsumerWidget {
  const SyncStatusPanel({super.key, required this.job});

  final JobModel job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(syncStatusControllerProvider(job.id));
    final status = state.status;
    final slotNote = status == null ? null : stoppedSlotNote(status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Container(
      key: const Key('sync-status-panel'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: cs.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (status == null)
                Text(
                  state.streamError ?? 'Waiting for the sync status…',
                  key: const Key('sync-status-waiting'),
                )
              else ...[
                _Stat(
                  'sync-state',
                  'State',
                  syncPhaseLabel(status.phase),
                  emphasize: status.phase == SyncPhaseModel.needsAttention,
                ),
                if (status.phase == SyncPhaseModel.copying)
                  _Stat('sync-copy', 'Copied', syncCopyProgress(status)),
                _Stat(
                  'sync-rate',
                  'Rate',
                  '${status.changesPerSecond.toStringAsFixed(1)} changes/s',
                ),
                _Stat(
                  'sync-lag',
                  'Lag',
                  '${status.lagSeconds.toStringAsFixed(1)} s',
                ),
                _Stat(
                  'sync-retained',
                  'Retained WAL',
                  status.retainedUnknown
                      ? 'Unknown'
                      : formatBytes(status.retainedBytes),
                  emphasize: status.holdsSlot,
                ),
                _Stat(
                  'sync-checkpoint',
                  'Last checkpoint',
                  status.checkpointAt == null
                      ? '—'
                      : formatInstant(status.checkpointAt),
                ),
                if (status.skippedDeletes > 0)
                  _Stat(
                    'sync-skipped',
                    'Target has extra rows',
                    '${status.skippedDeletes} deletes skipped',
                  ),
              ],
              OutlinedButton(
                key: const Key('sync-drop-slot'),
                onPressed: () => dropSlotFlow(context, ref, job),
                child: const Text('Drop slot…'),
              ),
            ],
          ),
          if (slotNote != null)
            Padding(
              key: const Key('sync-stopped-slot'),
              padding: const EdgeInsets.only(top: 6),
              child: Text(slotNote, style: TextStyle(color: cs.error)),
            ),
          if (state.streamError case final streamError? when status != null)
            Padding(
              key: const Key('sync-stream-error'),
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Live status stopped: $streamError',
                style: TextStyle(color: cs.error),
              ),
            ),
          if (status?.error case final error?)
            Padding(
              key: const Key('sync-status-error'),
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                [
                  syncErrorTitle(error.kind),
                  error.message,
                  if (error.hint.isNotEmpty) error.hint,
                ].join('\n'),
                style: TextStyle(color: cs.error),
              ),
            ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.keyName, this.label, this.value, {this.emphasize = false});

  final String keyName;
  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        Text(
          value,
          key: Key(keyName),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: emphasize ? theme.colorScheme.error : null,
          ),
        ),
      ],
    );
  }
}
