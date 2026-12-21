import 'package:material_ui/material_ui.dart';

import '../domain/task_format.dart';
import '../domain/task_models.dart';
import 'jobs_list.dart';

class RunDetailPanel extends StatelessWidget {
  const RunDetailPanel({super.key, required this.run});

  final RunModel run;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final duration = run.duration(now);
    final summary = run.summary;
    final error = run.error;
    return SingleChildScrollView(
      key: const Key('run-detail'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.circle,
                size: 12,
                color: runStatusColor(context, run.status),
              ),
              const SizedBox(width: 8),
              Text(
                runStatusLabel(run.status),
                key: const Key('run-detail-status'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(width: 12),
              Text(
                '${jobKindLabel(run.kind)} · ${triggerLabel(run.triggerKind)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          _Field('Attempt', '${run.attempt}'),
          _Field('Scheduled', formatInstant(run.scheduledAt)),
          _Field('Started', formatInstant(run.startedAt)),
          _Field('Finished', formatInstant(run.finishedAt)),
          _Field('Duration', duration == null ? '—' : formatDuration(duration)),
          if (summary.rows > 0 || summary.bytes > 0 || summary.statements > 0)
            _Field(
              'Summary',
              [
                if (summary.rows > 0) '${summary.rows} rows',
                if (summary.rowsSkipped > 0) '${summary.rowsSkipped} skipped',
                if (summary.bytes > 0) formatBytes(summary.bytes),
                if (summary.statements > 0) '${summary.statements} statements',
              ].join(' · '),
              fieldKey: const Key('run-detail-summary'),
            ),
          if (summary.outputPath.isNotEmpty)
            _Field(
              'Output',
              summary.outputPath,
              fieldKey: const Key('run-detail-output'),
            ),
          if (run.reason.isNotEmpty) _Field('Reason', run.reason),
          if (error != null)
            _Field(
              'Error',
              '${error.code}: ${error.message}',
              fieldKey: const Key('run-detail-error'),
              color: theme.colorScheme.error,
            ),
          if (run.deliveries.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Notifications', style: theme.textTheme.titleSmall),
            for (final d in run.deliveries)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${d.channelName} · ${deliveryStatusLabel(d.status)}'
                  '${d.attempts > 0 ? ' · ${d.attempts} attempts' : ''}'
                  '${d.lastHttpStatus > 0 ? ' · HTTP ${d.lastHttpStatus}' : ''}',
                  key: Key('delivery-${d.channelName}'),
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.fieldKey, this.color});

  final String label;
  final String value;
  final Key? fieldKey;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: style?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              key: fieldKey,
              style: style?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
