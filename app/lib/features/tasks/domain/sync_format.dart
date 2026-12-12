import '../../compare/domain/compare_models.dart';
import 'sync_models.dart';
import 'task_format.dart';

String syncPhaseLabel(SyncPhaseModel phase) => switch (phase) {
  SyncPhaseModel.preflight => 'Checking',
  SyncPhaseModel.copying => 'Copying',
  SyncPhaseModel.streaming => 'Streaming',
  SyncPhaseModel.paused => 'Paused',
  SyncPhaseModel.needsAttention => 'Needs attention',
  SyncPhaseModel.unspecified => 'Starting',
};

String syncCopyProgress(SyncStatusModel s) => s.copyTotalRows > 0
    ? '${s.copiedRows} of ${s.copyTotalRows} rows'
    : '${s.copiedRows} rows';

String syncSlotName(String jobId, String sourceHandle) {
  final handle = (sourceHandle.isEmpty ? jobId : sourceHandle)
      .trim()
      .toLowerCase();
  final body = handle.replaceAll(RegExp(r'[^a-z0-9_]'), '_');
  final name = handle.startsWith('queravue_') ? body : 'queravue_$body';
  return name.length > 63 ? name.substring(0, 63) : name;
}

String syncErrorTitle(CompareErrorKind kind) => switch (kind) {
  CompareErrorKind.preflightFailed => 'A sync check failed',
  CompareErrorKind.conflict => 'The target has a conflicting row',
  CompareErrorKind.unmappedColumns => 'The schema no longer matches',
  CompareErrorKind.unsupported => 'The source cannot continue',
  _ => 'The sync stopped',
};

/// What a stopped job's slot keeps on the source; null when it keeps none.
String? stoppedSlotLabel(SyncStatusModel s) {
  if (!s.holdsSlot) return null;
  return s.retainedUnknown
      ? 'Slot holds WAL of unknown size'
      : 'Slot holds ${formatBytes(s.retainedBytes)} of WAL';
}

String? stoppedSlotNote(SyncStatusModel s) {
  final label = stoppedSlotLabel(s);
  if (label == null) return null;
  final readAt = s.retainedReadAt;
  final readNote = readAt == null ? '' : ', read ${formatInstant(readAt)}';
  return '$label on the source$readNote. '
      'Drop the slot to free it, or resume the job.';
}
