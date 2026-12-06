import 'task_models.dart';

String jobKindLabel(JobKind kind) => switch (kind) {
  JobKind.script => 'Script',
  JobKind.export => 'Export',
  JobKind.import => 'Import',
  JobKind.compare => 'Compare',
  JobKind.sync => 'Sync',
  JobKind.unspecified => 'Job',
};

String runStatusLabel(RunStatus status) => switch (status) {
  RunStatus.queued => 'Queued',
  RunStatus.running => 'Running',
  RunStatus.succeeded => 'Succeeded',
  RunStatus.failed => 'Failed',
  RunStatus.canceled => 'Canceled',
  RunStatus.timedOut => 'Timed out',
  RunStatus.skipped => 'Skipped',
  RunStatus.missed => 'Missed',
  RunStatus.interrupted => 'Interrupted',
  RunStatus.abandoned => 'Abandoned',
  RunStatus.needsAttention => 'Needs attention',
  RunStatus.unspecified => 'Unknown',
};

String triggerLabel(RunTriggerKind kind) => switch (kind) {
  RunTriggerKind.cron => 'Schedule',
  RunTriggerKind.interval => 'Interval',
  RunTriggerKind.once => 'Once',
  RunTriggerKind.catchUp => 'Catch-up',
  RunTriggerKind.manual => 'Manual',
  RunTriggerKind.unspecified => '',
};

String deliveryStatusLabel(DeliveryStatus status) => switch (status) {
  DeliveryStatus.pending => 'Pending',
  DeliveryStatus.sent => 'Sent',
  DeliveryStatus.failed => 'Failed',
  DeliveryStatus.suppressed => 'Suppressed',
  DeliveryStatus.unspecified => 'Unknown',
};

extension RunStatusGroups on RunStatus {
  bool get isFailure => switch (this) {
    RunStatus.failed ||
    RunStatus.timedOut ||
    RunStatus.interrupted ||
    RunStatus.abandoned => true,
    _ => false,
  };

  bool get isFinished => this != RunStatus.unspecified && !isActive;
}

extension RunTiming on RunModel {
  Duration? duration(DateTime now) {
    final start = startedAt;
    if (start == null) return null;
    return (finishedAt ?? now).difference(start);
  }
}

String formatDuration(Duration d) {
  if (d.inMilliseconds < 1000) return '${d.inMilliseconds} ms';
  if (d.inSeconds < 60) {
    return '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';
  }
  if (d.inMinutes < 60) return '${d.inMinutes}m ${d.inSeconds % 60}s';
  return '${d.inHours}h ${d.inMinutes % 60}m';
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KiB', 'MiB', 'GiB', 'TiB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(1)} ${units[unit]}';
}

String formatInstant(DateTime? at) {
  if (at == null) return '—';
  final t = at.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

String formatRelative(DateTime? at, DateTime now) {
  if (at == null) return '—';
  final delta = at.difference(now);
  final abs = delta.abs();
  final text = abs.inSeconds < 60
      ? 'a moment'
      : abs.inMinutes < 60
      ? '${abs.inMinutes} min'
      : abs.inHours < 48
      ? '${abs.inHours} h'
      : '${abs.inDays} d';
  if (abs.inSeconds < 60) return delta.isNegative ? 'just now' : 'in a moment';
  return delta.isNegative ? '$text ago' : 'in $text';
}

String nextRunLabel(JobModel job, RunModel? lastRun, DateTime now) {
  if (!job.enabled) return 'Disabled';
  DateTime? soonest;
  String? cron;
  for (final trigger in job.triggers) {
    if (!trigger.enabled) continue;
    switch (trigger.kind) {
      case TriggerKind.once:
        final at = trigger.at;
        if (at != null && at.isAfter(now)) {
          if (soonest == null || at.isBefore(soonest)) soonest = at;
        }
      case TriggerKind.interval:
        final base = lastRun?.finishedAt ?? lastRun?.startedAt ?? now;
        var at = base.add(Duration(seconds: trigger.everySeconds));
        if (!at.isAfter(now)) {
          at = now.add(Duration(seconds: trigger.everySeconds));
        }
        if (soonest == null || at.isBefore(soonest)) soonest = at;
      case TriggerKind.cron:
        cron ??= trigger.expression;
    }
  }
  if (soonest != null) return formatRelative(soonest, now);
  if (cron != null) return cron;
  return 'No schedule';
}
