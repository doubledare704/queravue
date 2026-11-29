import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../connections/domain/cancellation.dart';

abstract interface class ExplainRepository {
  Future<GetExplainOptionsResponse> getOptions(String sessionId);
  Future<ExplainResponse> explain(
    ExplainRequest request,
    CancellationToken token,
  );
}

final explainRepositoryProvider = Provider<ExplainRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcExplainRepository(() => supervisor.connection);
});

class GrpcExplainRepository implements ExplainRepository {
  GrpcExplainRepository(this._connection);

  final CoreConnection? Function() _connection;

  CoreConnection get _core =>
      _connection() ?? (throw StateError('Core is not connected'));

  @override
  Future<GetExplainOptionsResponse> getOptions(String sessionId) =>
      _core.explainService.getExplainOptions(
        GetExplainOptionsRequest(sessionId: sessionId),
        options: CallOptions(timeout: const Duration(seconds: 10)),
      );

  @override
  Future<ExplainResponse> explain(
    ExplainRequest request,
    CancellationToken token,
  ) async {
    if (token.isCancelled) throw const OperationCancelled();
    final call = _core.explainService.explain(request);
    var active = true;
    unawaited(
      token.whenCancelled.then((_) async {
        if (active) await call.cancel();
      }),
    );
    try {
      return await call;
    } finally {
      active = false;
    }
  }
}
