import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/schema.pb.dart' as schema_pb;
import '../../../core_client/gen/queravue/v1/transfer.pb.dart' as transfer_pb;
import '../../editor/data/query_repository.dart' show rowFromProto;
import '../../schema/domain/schema_models.dart';
import '../domain/mock_models.dart';

abstract interface class MockDataRepository {
  Future<MockSuggestion> suggest({
    required String sessionId,
    List<TableRef> tables,
    List<TableRef> collections,
    int rows,
  });

  Future<List<MockPreviewTable>> preview({
    required String sessionId,
    required pb.MockSpec spec,
    int rows,
  });

  /// Runs [spec]; cancelling the subscription cancels the run on the core.
  Stream<MockRunEvent> run({
    required String sessionId,
    required pb.MockSpec spec,
    required bool confirmed,
  });
}

final mockDataRepositoryProvider = Provider<MockDataRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcMockDataRepository(() => supervisor.connection);
});

class GrpcMockDataRepository implements MockDataRepository {
  GrpcMockDataRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _options = CallOptions(timeout: const Duration(seconds: 120));

  CoreConnection get _conn =>
      _connection() ?? (throw StateError('Core is not connected'));

  @override
  Future<MockSuggestion> suggest({
    required String sessionId,
    List<TableRef> tables = const [],
    List<TableRef> collections = const [],
    int rows = 0,
  }) async {
    final pb.SuggestMockSpecResponse response;
    try {
      response = await _conn.mockDataService.suggestMockSpec(
        pb.SuggestMockSpecRequest(
          sessionId: sessionId,
          tables: [
            for (final t in tables)
              schema_pb.TableRef(
                database: t.database,
                schema: t.schema,
                table: t.table,
              ),
          ],
          collections: [
            for (final c in collections)
              transfer_pb.CollectionRef(
                database: c.database,
                collection: c.table,
              ),
          ],
          rows: Int64(rows),
        ),
        options: _options,
      );
    } on GrpcError catch (error) {
      throw _transportFailure(error);
    }
    if (response.hasError()) throw MockFailure.fromProto(response.error);
    return MockSuggestion(
      spec: response.spec,
      cycles: response.cycles,
      fakerKinds: response.fakerKinds,
      warnings: response.warnings,
    );
  }

  @override
  Future<List<MockPreviewTable>> preview({
    required String sessionId,
    required pb.MockSpec spec,
    int rows = 0,
  }) async {
    final pb.PreviewMockResponse response;
    try {
      response = await _conn.mockDataService.previewMock(
        pb.PreviewMockRequest(sessionId: sessionId, spec: spec, rows: rows),
        options: _options,
      );
    } on GrpcError catch (error) {
      throw _transportFailure(error);
    }
    if (response.hasError()) throw MockFailure.fromProto(response.error);
    return [
      for (final p in response.previews)
        MockPreviewTable(
          target: p.target,
          columns: p.columns,
          rows: [for (final r in p.rows.rows) rowFromProto(r)],
          documents: p.documentsEjson,
        ),
    ];
  }

  @override
  Stream<MockRunEvent> run({
    required String sessionId,
    required pb.MockSpec spec,
    required bool confirmed,
  }) {
    late ResponseStream<pb.RunMockResponse> call;
    late StreamController<MockRunEvent> controller;
    StreamSubscription<pb.RunMockResponse>? subscription;
    controller = StreamController<MockRunEvent>(
      onListen: () {
        call = _conn.mockDataService.runMock(
          pb.RunMockRequest(
            sessionId: sessionId,
            spec: spec,
            confirmed: confirmed,
          ),
        );
        subscription = call.listen(
          (response) => controller.add(_event(response)),
          onError: (Object error, StackTrace stack) => controller.addError(
            error is GrpcError ? _transportFailure(error) : error,
            stack,
          ),
          onDone: controller.close,
        );
      },
      onCancel: () async {
        await subscription?.cancel();
        await call.cancel();
      },
    );
    return controller.stream;
  }
}

MockRunEvent _event(pb.RunMockResponse r) => switch (r.whichEvent()) {
  pb.RunMockResponse_Event.progress => MockProgressEvent(
    r.progress.target,
    r.progress.rows.toInt(),
    r.progress.rowsPerSecond,
  ),
  pb.RunMockResponse_Event.targetDone => _done(r.targetDone),
  pb.RunMockResponse_Event.summary => MockSummaryEvent(
    r.summary.rows.toInt(),
    r.summary.elapsedMs.toInt(),
    [for (final d in r.summary.done) _done(d)],
  ),
  pb.RunMockResponse_Event.error => MockErrorEvent(
    MockFailure.fromProto(r.error),
  ),
  pb.RunMockResponse_Event.notSet => MockErrorEvent(
    const MockFailure(MockErrorKind.MOCK_ERROR_KIND_SERVER, 'Empty event'),
  ),
};

MockTargetDoneEvent _done(pb.MockTargetDone d) =>
    MockTargetDoneEvent(d.target, d.rows.toInt(), d.elapsedMs.toInt());

MockFailure _transportFailure(GrpcError error) {
  final kind = switch (error.code) {
    StatusCode.unavailable => MockErrorKind.MOCK_ERROR_KIND_NETWORK,
    StatusCode.deadlineExceeded => MockErrorKind.MOCK_ERROR_KIND_TIMEOUT,
    StatusCode.unauthenticated ||
    StatusCode.permissionDenied => MockErrorKind.MOCK_ERROR_KIND_AUTH,
    StatusCode.failedPrecondition ||
    StatusCode.unimplemented => MockErrorKind.MOCK_ERROR_KIND_UNSUPPORTED,
    StatusCode.cancelled => MockErrorKind.MOCK_ERROR_KIND_CANCELED,
    _ => MockErrorKind.MOCK_ERROR_KIND_SERVER,
  };
  return MockFailure(kind, error.message ?? error.codeName);
}
