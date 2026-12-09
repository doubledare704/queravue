import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../core_status/core_status_controller.dart';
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
    ref.watch(coreStatusProvider);
    final Stream<SyncStatusModel> stream;
    try {
      stream = ref.watch(syncRepositoryProvider).watchStatus(jobId);
    } on StateError {
      return const SyncStatusState(streamError: 'Core is not connected.');
    }
    final sub = stream.listen(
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
