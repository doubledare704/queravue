import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/monitor.pbgrpc.dart' as pb;
import 'package:queravue/features/monitor/data/monitor_repository.dart';
import 'package:queravue/features/monitor/domain/monitor_models.dart';

import '../../support/fakes.dart';

class _TestMonitorService extends pb.MonitorServiceBase {
  @override
  Future<pb.ListMetricsResponse> listMetrics(
    ServiceCall call,
    pb.ListMetricsRequest request,
  ) async => pb.ListMetricsResponse();

  @override
  Stream<pb.WatchMetricsResponse> watchMetrics(
    ServiceCall call,
    pb.WatchMetricsRequest request,
  ) async* {
    throw const GrpcError.unavailable('core restarting');
  }

  @override
  Future<pb.ListActivityResponse> listActivity(
    ServiceCall call,
    pb.ListActivityRequest request,
  ) async => pb.ListActivityResponse(
    activities: [
      pb.Activity(
        id: '42',
        user: 'app',
        state: 'active',
        query: '<insufficient privilege>',
      ),
    ],
    error: pb.MonitorError(
      kind: pb.MonitorErrorKind.MONITOR_ERROR_KIND_PERMISSION,
      message: 'Grant pg_read_all_stats to see query text',
      hint: 'GRANT pg_read_all_stats TO monitor;',
    ),
  );

  @override
  Future<pb.CancelActivityResponse> cancelActivity(
    ServiceCall call,
    pb.CancelActivityRequest request,
  ) async => pb.CancelActivityResponse();

  @override
  Future<pb.GetSlowQuerySourcesResponse> getSlowQuerySources(
    ServiceCall call,
    pb.GetSlowQuerySourcesRequest request,
  ) async => pb.GetSlowQuerySourcesResponse();

  @override
  Future<pb.ListSlowQueriesResponse> listSlowQueries(
    ServiceCall call,
    pb.ListSlowQueriesRequest request,
  ) async => pb.ListSlowQueriesResponse();

  @override
  Future<pb.GetTopologyResponse> getTopology(
    ServiceCall call,
    pb.GetTopologyRequest request,
  ) async => pb.GetTopologyResponse();
}

class _LoopbackCoreConnection extends FakeCoreConnection {
  _LoopbackCoreConnection(this.channel)
    : monitorService = pb.MonitorServiceClient(channel),
      super(FakeCoreHandle(1));

  final ClientChannel channel;

  @override
  final pb.MonitorServiceClient monitorService;

  @override
  Future<void> close() async {
    await channel.terminate();
  }
}

void main() {
  test('GrpcMonitorRepository preserves partial activity rows and closes watchMetrics on terminal gRPC error', () async {
    final server = Server.create(services: [_TestMonitorService()]);
    await server.serve(address: InternetAddress.loopbackIPv4, port: 0);
    addTearDown(server.shutdown);

    final channel = ClientChannel(
      '127.0.0.1',
      port: server.port!,
      options: const ChannelOptions(credentials: ChannelCredentials.insecure()),
    );
    final conn = _LoopbackCoreConnection(channel);
    addTearDown(conn.close);

    final repo = GrpcMonitorRepository(() => conn);

    final activity = await repo.listActivity(sessionId: 's1');
    expect(activity.isOk, isFalse);
    expect(activity.error?.kind, MonitorErrorKind.permission);
    expect(activity.value, hasLength(1));
    expect(activity.value!.single.id, '42');

    final events = await repo
        .watchMetrics(sessionId: 's1')
        .toList()
        .timeout(const Duration(seconds: 5));
    expect(events, hasLength(1));
    expect(events.single, isA<WatchErrorEvent>());
    expect(
      (events.single as WatchErrorEvent).error.kind,
      MonitorErrorKind.network,
    );
  });
}
