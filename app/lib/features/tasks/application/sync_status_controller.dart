import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../data/sync_repository.dart';
import '../domain/sync_models.dart';

@immutable
class SyncStatusState {
  const SyncStatusState({this.status, this.streamError});

  final SyncStatusModel? status;
  final String? streamError;
}

final syncStatusControllerProvider = NotifierProvider.autoDispose
    .family<SyncStatusController, SyncStatusState, String>(
      SyncStatusController.new,
    );

class SyncStatusController extends Notifier<SyncStatusState> {
  SyncStatusController(this.jobId);

  final String jobId;

  @override
  SyncStatusState build() {
    final sub = ref
        .read(syncRepositoryProvider)
        .watchStatus(jobId)
        .listen(
          (status) => state = SyncStatusState(status: status),
          onError: (Object e) => state = SyncStatusState(
            status: state.status,
            streamError: e is GrpcError
                ? (e.message ?? 'The status stream ended.')
                : 'The status stream ended.',
          ),
        );
    ref.onDispose(sub.cancel);
    return const SyncStatusState();
  }
}
