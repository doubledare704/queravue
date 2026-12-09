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
  });

  final String sourceConnectionId;
  final String targetConnectionId;
  final List<TablePairConfig> tables;
  final InitialCopyChoice initialCopy;
  final int retainedBytesLimit;
  final bool replayDeletes;
  final String sourceHandle;

  SyncDraft copyWith({
    String? sourceConnectionId,
    String? targetConnectionId,
    List<TablePairConfig>? tables,
    InitialCopyChoice? initialCopy,
    int? retainedBytesLimit,
    bool? replayDeletes,
    String? sourceHandle,
  }) => SyncDraft(
    sourceConnectionId: sourceConnectionId ?? this.sourceConnectionId,
    targetConnectionId: targetConnectionId ?? this.targetConnectionId,
    tables: tables ?? this.tables,
    initialCopy: initialCopy ?? this.initialCopy,
    retainedBytesLimit: retainedBytesLimit ?? this.retainedBytesLimit,
    replayDeletes: replayDeletes ?? this.replayDeletes,
    sourceHandle: sourceHandle ?? this.sourceHandle,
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
      other.sourceHandle == sourceHandle;

  @override
  int get hashCode => Object.hash(
    sourceConnectionId,
    targetConnectionId,
    Object.hashAll(tables),
    initialCopy,
    retainedBytesLimit,
    replayDeletes,
    sourceHandle,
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
