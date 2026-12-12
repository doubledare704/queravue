import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/compare.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/compare.pbenum.dart' as pbenum;
import '../../../core_client/gen/queravue/v1/compare.pbgrpc.dart'
    show SyncServiceClient;
import '../../compare/data/data_compare_mappers.dart';
import '../domain/sync_models.dart';

abstract interface class SyncRepository {
  Future<PreflightModel> preflight(SyncDraft spec, {String jobId = ''});

  Stream<SyncStatusModel> watchStatus(String jobId);

  Future<DropSlotResult> dropSlot(String jobId, {required bool confirmed});

  /// Completing [cancelled] cancels the call.
  Future<DropOrphanResult> dropOrphan(
    String sourceConnectionId,
    String name, {
    bool confirmed = false,
    bool productionConfirmed = false,
    String sourceRevision = '',
    bool forgetMissing = false,
    Future<void>? cancelled,
  });
}

final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcSyncRepository(() => supervisor.connection);
});

class GrpcSyncRepository implements SyncRepository {
  GrpcSyncRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _options = CallOptions(timeout: const Duration(seconds: 60));

  SyncServiceClient get _client =>
      (_connection() ?? (throw StateError('Core is not connected')))
          .syncService;

  @override
  Future<PreflightModel> preflight(SyncDraft spec, {String jobId = ''}) async {
    final r = await _client.preflight(
      pb.PreflightRequest(
        sourceConnectionId: spec.sourceConnectionId,
        targetConnectionId: spec.targetConnectionId,
        tables: [for (final t in spec.tables) tableRefToProto(t.source)],
        mapping: [for (final t in spec.tables) tablePairToProto(t)],
        jobId: jobId,
      ),
      options: _options,
    );
    return preflightFromProto(r);
  }

  @override
  Stream<SyncStatusModel> watchStatus(String jobId) => _client
      .getSyncStatus(pb.GetSyncStatusRequest(jobId: jobId))
      .map(syncStatusFromProto);

  @override
  Future<DropSlotResult> dropSlot(
    String jobId, {
    required bool confirmed,
  }) async {
    final r = await _client.dropSlot(
      pb.DropSlotRequest(jobId: jobId, confirmed: confirmed),
      options: _options,
    );
    return DropSlotResult(
      dropped: r.dropped,
      failure: r.hasError() ? failureFromProto(r.error) : null,
    );
  }

  @override
  Future<DropOrphanResult> dropOrphan(
    String sourceConnectionId,
    String name, {
    bool confirmed = false,
    bool productionConfirmed = false,
    String sourceRevision = '',
    bool forgetMissing = false,
    Future<void>? cancelled,
  }) async {
    final call = _client.dropOrphan(
      pb.DropOrphanRequest(
        sourceConnectionId: sourceConnectionId,
        name: name,
        confirmed: confirmed,
        productionConfirmed: productionConfirmed,
        sourceRevision: sourceRevision,
        forgetMissing: forgetMissing,
      ),
      options: _options,
    );
    unawaited(cancelled?.then((_) => call.cancel()));
    final r = await call;
    return DropOrphanResult(
      dropped: r.dropped,
      failure: r.hasError() ? failureFromProto(r.error) : null,
      retainedBytes: r.retainedBytes.toInt(),
      production: r.production,
      sourceRevision: r.sourceRevision,
      missing: r.missing,
      forgotten: r.forgotten,
    );
  }
}

PreflightModel preflightFromProto(pb.PreflightResponse r) => PreflightModel(
  checks: [
    for (final c in r.checks)
      PreflightCheckModel(
        name: c.name,
        severity: switch (c.severity) {
          pbenum.PreflightSeverity.PREFLIGHT_SEVERITY_FAILED =>
            PreflightSeverityModel.failed,
          pbenum.PreflightSeverity.PREFLIGHT_SEVERITY_WARNING =>
            PreflightSeverityModel.warning,
          _ => PreflightSeverityModel.ok,
        },
        message: c.message,
        fix: c.fix,
      ),
  ],
  orphans: [
    for (final o in r.orphans)
      OrphanSlotModel(name: o.name, retainedBytes: o.retainedBytes.toInt()),
  ],
  willCreate: List.of(r.willCreate),
  error: r.hasError() ? failureFromProto(r.error) : null,
);

SyncStatusModel syncStatusFromProto(pb.GetSyncStatusResponse r) =>
    SyncStatusModel(
      phase: switch (r.phase) {
        pbenum.SyncPhase.SYNC_PHASE_PREFLIGHT => SyncPhaseModel.preflight,
        pbenum.SyncPhase.SYNC_PHASE_COPYING => SyncPhaseModel.copying,
        pbenum.SyncPhase.SYNC_PHASE_STREAMING => SyncPhaseModel.streaming,
        pbenum.SyncPhase.SYNC_PHASE_PAUSED => SyncPhaseModel.paused,
        pbenum.SyncPhase.SYNC_PHASE_NEEDS_ATTENTION =>
          SyncPhaseModel.needsAttention,
        _ => SyncPhaseModel.unspecified,
      },
      changesPerSecond: r.changesPerSecond,
      lagSeconds: r.lagSeconds,
      retainedBytes: r.retainedBytes.toInt(),
      checkpoint: r.checkpoint,
      checkpointAt: r.hasCheckpointAt() ? r.checkpointAt.toDateTime() : null,
      skippedDeletes: r.skippedDeletes.toInt(),
      copiedRows: r.copiedRows.toInt(),
      copyTotalRows: r.copyTotalRows.toInt(),
      error: r.hasError() ? failureFromProto(r.error) : null,
      holdsSlot: r.holdsSlot,
      retainedUnknown: r.retainedUnknown,
      retainedReadAt: r.hasRetainedReadAt()
          ? r.retainedReadAt.toDateTime()
          : null,
    );
