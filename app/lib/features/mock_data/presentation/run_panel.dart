import 'package:material_ui/material_ui.dart';

import '../application/mock_data_controller.dart';

String formatCount(num value) {
  final text = value.round().toString();
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) out.write(',');
    out.write(text[i]);
  }
  return out.toString();
}

String _seconds(int ms) => '${(ms / 1000).toStringAsFixed(1)} s';

/// What a run did so far: progress per target while it runs, then what is
/// committed.
class MockRunPanel extends StatelessWidget {
  const MockRunPanel({
    super.key,
    required this.run,
    required this.onCancel,
    required this.onDismiss,
  });

  final MockRunState run;
  final VoidCallback onCancel;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('mock-run-panel'),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _headline(),
                  key: const Key('mock-run-headline'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: run.failure != null && !run.canceled
                        ? theme.colorScheme.error
                        : null,
                  ),
                ),
              ),
              if (run.running && run.canCancel)
                OutlinedButton(
                  key: const Key('mock-cancel'),
                  onPressed: onCancel,
                  child: const Text('Cancel'),
                ),
              if (!run.running)
                IconButton(
                  key: const Key('mock-run-dismiss'),
                  tooltip: 'Dismiss',
                  icon: const Icon(Icons.close, size: 16),
                  visualDensity: VisualDensity.compact,
                  onPressed: onDismiss,
                ),
            ],
          ),
          for (final target in run.targets) _targetRow(theme, target),
          if (!run.running && run.committedRows > 0 && !run.succeeded)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Tables that finished stay committed; nothing is rolled back.',
                key: const Key('mock-run-committed-note'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (run.failure != null && !run.canceled)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: SelectableText(
                run.failure!.message,
                key: const Key('mock-run-error'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _headline() {
    final rows = formatCount(run.summary?.rows ?? run.committedRows);
    if (run.running) {
      return run.canceled
          ? 'Cancelling after the current batch…'
          : 'Generating… $rows rows committed';
    }
    if (run.canceled) return 'Cancelled: at least $rows rows committed';
    if (run.failure != null) {
      return 'Failed: $rows rows committed before the error';
    }
    final elapsed = run.summary == null
        ? ''
        : ' in ${_seconds(run.summary!.elapsedMs)}';
    return 'Done: $rows rows committed$elapsed';
  }

  Widget _targetRow(ThemeData theme, MockTargetRun target) {
    final fraction = target.planned == 0
        ? 0.0
        : (target.rows / target.planned).clamp(0.0, 1.0);
    final inFlight = !target.done && target.rows > 0;
    final trailing = target.done
        ? '${formatCount(target.rows)} rows, ${_seconds(target.elapsedMs)}'
        : run.running && inFlight
        ? '${formatCount(target.rows)} / ${formatCount(target.planned)}'
              ' · ${formatCount(target.rowsPerSecond)} rows/s'
        : inFlight
        ? 'at least ${formatCount(target.rows)} of ${formatCount(target.planned)}'
        : run.running
        ? 'waiting'
        : 'not started';
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        key: Key('mock-run-${target.key}'),
        children: [
          SizedBox(
            width: 18,
            child: target.done
                ? Icon(Icons.check, size: 14, color: theme.colorScheme.primary)
                : null,
          ),
          SizedBox(
            width: 160,
            child: Text(target.label, overflow: TextOverflow.ellipsis),
          ),
          Expanded(
            child: LinearProgressIndicator(
              value: target.done ? 1 : fraction,
              minHeight: 6,
            ),
          ),
          SizedBox(
            width: 260,
            child: Text(
              trailing,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
