import 'dart:async';

import 'package:grpc/grpc.dart';

import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/tasks/data/sync_repository.dart';
import 'package:queravue/features/tasks/domain/sync_models.dart';

class FakeSyncRepository implements SyncRepository {
  PreflightModel preflightResult = const PreflightModel();
  Object? preflightError;
  Object? dropError;
  DropSlotResult unconfirmedDrop = const DropSlotResult(
    failure: CompareFailure(
      CompareErrorKind.confirmationRequired,
      'Dropping a replication slot requires confirmation',
      hint: 'The slot retains 2.0 GiB of WAL.',
    ),
  );
  DropSlotResult confirmedDrop = const DropSlotResult(dropped: true);

  final orphanDrops =
      <
        ({
          String source,
          String name,
          bool confirmed,
          bool production,
          String revision,
          bool forget,
        })
      >[];

  /// When set, calls wait for it; [gateConfirmedOnly] lets the probe through.
  Completer<void>? orphanGate;
  bool gateConfirmedOnly = false;
  int orphanCancels = 0;
  DropOrphanResult Function(bool confirmed, bool productionConfirmed)
  orphanDrop = (confirmed, productionConfirmed) => !confirmed
      ? const DropOrphanResult(
          failure: CompareFailure(
            CompareErrorKind.confirmationRequired,
            'dropping an orphan slot requires confirmation',
            hint: 'No job here owns this slot.',
          ),
          retainedBytes: 2048,
          sourceRevision: 'r1',
        )
      : const DropOrphanResult(dropped: true, sourceRevision: 'r1');

  final preflights = <({SyncDraft spec, String jobId})>[];
  final drops = <({String jobId, bool confirmed})>[];
  final statusControllers = <String, StreamController<SyncStatusModel>>{};

  StreamController<SyncStatusModel> statusOf(String jobId) => statusControllers
      .putIfAbsent(jobId, StreamController<SyncStatusModel>.broadcast);

  @override
  Future<PreflightModel> preflight(SyncDraft spec, {String jobId = ''}) async {
    preflights.add((spec: spec, jobId: jobId));
    if (preflightError != null) throw preflightError!;
    return preflightResult;
  }

  @override
  Stream<SyncStatusModel> watchStatus(String jobId) => statusOf(jobId).stream;

  @override
  Future<DropSlotResult> dropSlot(
    String jobId, {
    required bool confirmed,
  }) async {
    drops.add((jobId: jobId, confirmed: confirmed));
    if (dropError != null) throw dropError!;
    return confirmed ? confirmedDrop : unconfirmedDrop;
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
    orphanDrops.add((
      source: sourceConnectionId,
      name: name,
      confirmed: confirmed,
      production: productionConfirmed,
      revision: sourceRevision,
      forget: forgetMissing,
    ));
    final gate = orphanGate;
    if (gate != null && (confirmed || !gateConfirmedOnly)) {
      final cancelledFirst = Completer<void>();
      unawaited(
        cancelled?.then((_) {
          if (gate.isCompleted || cancelledFirst.isCompleted) return;
          orphanCancels++;
          cancelledFirst.complete();
        }),
      );
      await Future.any([gate.future, cancelledFirst.future]);
      if (cancelledFirst.isCompleted) throw GrpcError.cancelled();
    }
    return orphanDrop(confirmed, productionConfirmed);
  }
}
