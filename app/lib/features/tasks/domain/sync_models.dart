import 'package:flutter/foundation.dart';

import '../../compare/domain/compare_models.dart';
import '../../compare/domain/data_compare_models.dart';

enum InitialCopyChoice { copy, reconcile, skip }

/// Bounds of a sync job's lag limit, in seconds; core enforces the same.
const minLagLimitSeconds = 60;
const maxLagLimitSeconds = 24 * 60 * 60;

/// Shown, and blocks saving, when the lag limit text is not valid.
const lagLimitProblem =
    'Set the lag limit as minutes or minutes:seconds, from 1 minute to 24 hours.';

final _lagMinutes = RegExp(r'^(\d+)$');
final _lagMinutesSeconds = RegExp(r'^(\d+):([0-5]\d)$');

/// Parses the lag limit field: blank is the default (0), `90` is 90
/// minutes and `1:59` is 1 minute 59 seconds. Returns null for anything
/// else, including values outside 1 minute to 24 hours, so it is never
/// saved silently as something the field does not show.
int? parseLagLimit(String text) {
  final t = text.trim();
  if (t.isEmpty) return 0;
  final m = _lagMinutes.firstMatch(t);
  final ms = _lagMinutesSeconds.firstMatch(t);
  final int? seconds;
  if (m != null) {
    final minutes = int.tryParse(m[1]!);
    seconds = minutes == null ? null : minutes * 60;
  } else if (ms != null) {
    final minutes = int.tryParse(ms[1]!);
    seconds = minutes == null ? null : minutes * 60 + int.parse(ms[2]!);
  } else {
    seconds = null;
  }
  if (seconds == null ||
      seconds < minLagLimitSeconds ||
      seconds > maxLagLimitSeconds) {
    return null;
  }
  return seconds;
}

/// Formats a lag limit for the field: blank for the default, whole
/// minutes as `90`, anything else exactly as `1:59`.
String formatLagLimit(int seconds) {
  if (seconds <= 0) return '';
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  return rest == 0 ? '$minutes' : '$minutes:${'$rest'.padLeft(2, '0')}';
}

const _unset = Object();

@immutable
class SyncDraft {
  const SyncDraft({
    this.sourceConnectionId = '',
    this.targetConnectionId = '',
    this.tables = const [],
    this.initialCopy = InitialCopyChoice.copy,
    this.retainedBytesLimit = 0,
    this.replayDeletes = false,
    this.sourceHandle = '',
    this.allowUnboundedWal = false,
    this.lagLimitSeconds = 0,
    this.lagLimitText,
  });

  final String sourceConnectionId;
  final String targetConnectionId;
  final List<TablePairConfig> tables;
  final InitialCopyChoice initialCopy;
  final int retainedBytesLimit;
  final bool replayDeletes;
  final String sourceHandle;
  final bool allowUnboundedWal;
  final int lagLimitSeconds;

  /// What the user typed in the lag limit field when it is not the
  /// canonical form of [lagLimitSeconds]; null otherwise. When it does not
  /// parse, the editor shows [lagLimitProblem] and saving is blocked.
  final String? lagLimitText;

  /// True when the lag limit field holds text that cannot be saved.
  bool get lagLimitInvalid =>
      lagLimitText != null && parseLagLimit(lagLimitText!) == null;

  SyncDraft copyWith({
    String? sourceConnectionId,
    String? targetConnectionId,
    List<TablePairConfig>? tables,
    InitialCopyChoice? initialCopy,
    int? retainedBytesLimit,
    bool? replayDeletes,
    String? sourceHandle,
    bool? allowUnboundedWal,
    int? lagLimitSeconds,
    Object? lagLimitText = _unset,
  }) => SyncDraft(
    sourceConnectionId: sourceConnectionId ?? this.sourceConnectionId,
    targetConnectionId: targetConnectionId ?? this.targetConnectionId,
    tables: tables ?? this.tables,
    initialCopy: initialCopy ?? this.initialCopy,
    retainedBytesLimit: retainedBytesLimit ?? this.retainedBytesLimit,
    replayDeletes: replayDeletes ?? this.replayDeletes,
    sourceHandle: sourceHandle ?? this.sourceHandle,
    allowUnboundedWal: allowUnboundedWal ?? this.allowUnboundedWal,
    lagLimitSeconds: lagLimitSeconds ?? this.lagLimitSeconds,
    lagLimitText: identical(lagLimitText, _unset)
        ? this.lagLimitText
        : lagLimitText as String?,
  );

  /// Applies what the user typed in the lag limit field. Valid text sets
  /// [lagLimitSeconds]; invalid text keeps the last valid value and is
  /// kept as typed so the field and the error stay in step.
  SyncDraft withLagLimitText(String text) {
    final seconds = parseLagLimit(text);
    return copyWith(
      lagLimitSeconds: seconds,
      lagLimitText: seconds != null && formatLagLimit(seconds) == text.trim()
          ? null
          : text,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SyncDraft &&
      other.sourceConnectionId == sourceConnectionId &&
      other.targetConnectionId == targetConnectionId &&
      listEquals(other.tables, tables) &&
      other.initialCopy == initialCopy &&
      other.retainedBytesLimit == retainedBytesLimit &&
      other.replayDeletes == replayDeletes &&
      other.sourceHandle == sourceHandle &&
      other.allowUnboundedWal == allowUnboundedWal &&
      other.lagLimitSeconds == lagLimitSeconds &&
      other.lagLimitText == lagLimitText;

  @override
  int get hashCode => Object.hash(
    sourceConnectionId,
    targetConnectionId,
    Object.hashAll(tables),
    initialCopy,
    retainedBytesLimit,
    replayDeletes,
    sourceHandle,
    allowUnboundedWal,
    lagLimitSeconds,
    lagLimitText,
  );
}

enum PreflightSeverityModel { ok, warning, failed }

@immutable
class PreflightCheckModel {
  const PreflightCheckModel({
    required this.name,
    required this.severity,
    this.message = '',
    this.fix = '',
  });

  final String name;
  final PreflightSeverityModel severity;
  final String message;
  final String fix;
}

@immutable
class OrphanSlotModel {
  const OrphanSlotModel({required this.name, this.retainedBytes = 0});

  final String name;
  final int retainedBytes;
}

@immutable
class PreflightModel {
  const PreflightModel({
    this.checks = const [],
    this.orphans = const [],
    this.willCreate = const [],
    this.error,
  });

  final List<PreflightCheckModel> checks;
  final List<OrphanSlotModel> orphans;
  final List<String> willCreate;
  final CompareFailure? error;

  bool get hasFailures =>
      error != null ||
      checks.any((c) => c.severity == PreflightSeverityModel.failed);

  /// The source sets no max_slot_wal_keep_size, or it could not be read.
  bool get unboundedWal => checks.any(
    (c) =>
        c.name == 'max_slot_wal_keep_size' &&
        c.severity == PreflightSeverityModel.warning,
  );
}

enum SyncPhaseModel {
  unspecified,
  preflight,
  copying,
  streaming,
  paused,
  needsAttention,
}

@immutable
class SyncStatusModel {
  const SyncStatusModel({
    this.phase = SyncPhaseModel.unspecified,
    this.changesPerSecond = 0,
    this.lagSeconds = 0,
    this.retainedBytes = 0,
    this.checkpoint = '',
    this.checkpointAt,
    this.skippedDeletes = 0,
    this.copiedRows = 0,
    this.copyTotalRows = 0,
    this.error,
    this.holdsSlot = false,
    this.retainedUnknown = false,
    this.retainedReadAt,
  });

  final SyncPhaseModel phase;
  final double changesPerSecond;
  final double lagSeconds;
  final int retainedBytes;
  final String checkpoint;
  final DateTime? checkpointAt;
  final int skippedDeletes;
  final int copiedRows;
  final int copyTotalRows;
  final CompareFailure? error;

  /// The job is stopped and its PostgreSQL slot still keeps WAL on the source.
  final bool holdsSlot;
  final bool retainedUnknown;
  final DateTime? retainedReadAt;
}

@immutable
class DropSlotResult {
  const DropSlotResult({this.dropped = false, this.failure});

  final bool dropped;
  final CompareFailure? failure;

  bool get needsConfirmation =>
      failure?.kind == CompareErrorKind.confirmationRequired;

  bool get sourceUnreachable =>
      failure?.kind == CompareErrorKind.preflightFailed;
}

@immutable
class DropOrphanResult {
  const DropOrphanResult({
    this.dropped = false,
    this.failure,
    this.retainedBytes = 0,
    this.production = false,
    this.sourceRevision = '',
    this.missing = false,
    this.forgotten = false,
  });

  final bool dropped;
  final CompareFailure? failure;
  final int retainedBytes;
  final bool production;

  /// The saved source connection the confirmations apply to.
  final String sourceRevision;

  /// The source holds nothing under the name; its record is kept.
  final bool missing;
  final bool forgotten;

  bool get needsConfirmation =>
      failure?.kind == CompareErrorKind.confirmationRequired;
}
