import 'package:flutter/foundation.dart';

import '../../compare/domain/compare_models.dart';
import '../../compare/domain/data_compare_models.dart';

enum InitialCopyChoice { copy, reconcile, skip }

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
  });

  final String sourceConnectionId;
  final String targetConnectionId;
  final List<TablePairConfig> tables;
  final InitialCopyChoice initialCopy;
  final int retainedBytesLimit;
  final bool replayDeletes;
  final String sourceHandle;
  final bool allowUnboundedWal;

  SyncDraft copyWith({
    String? sourceConnectionId,
    String? targetConnectionId,
    List<TablePairConfig>? tables,
    InitialCopyChoice? initialCopy,
    int? retainedBytesLimit,
    bool? replayDeletes,
    String? sourceHandle,
    bool? allowUnboundedWal,
  }) => SyncDraft(
    sourceConnectionId: sourceConnectionId ?? this.sourceConnectionId,
    targetConnectionId: targetConnectionId ?? this.targetConnectionId,
    tables: tables ?? this.tables,
    initialCopy: initialCopy ?? this.initialCopy,
    retainedBytesLimit: retainedBytesLimit ?? this.retainedBytesLimit,
    replayDeletes: replayDeletes ?? this.replayDeletes,
    sourceHandle: sourceHandle ?? this.sourceHandle,
    allowUnboundedWal: allowUnboundedWal ?? this.allowUnboundedWal,
  );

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
      other.allowUnboundedWal == allowUnboundedWal;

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
