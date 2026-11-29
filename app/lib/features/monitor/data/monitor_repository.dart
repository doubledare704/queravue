import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/monitor.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/stats.pb.dart' as stats_pb;
import '../domain/monitor_models.dart';

abstract interface class MonitorRepository {
  Future<MonitorResult<List<MetricDescriptor>>> listMetrics(String sessionId);

  Stream<MonitorWatchEvent> watchMetrics({
    required String sessionId,
    Duration interval = const Duration(seconds: 2),
  });

  Future<MonitorResult<List<ActivityEntry>>> listActivity({
    required String sessionId,
    bool includeIdle = false,
  });

  Future<MonitorError?> cancelActivity({
    required String sessionId,
    required String activityId,
    required bool terminate,
    required bool confirmed,
  });

  Future<MonitorResult<List<SlowQuerySource>>> getSlowQuerySources(
    String sessionId,
  );

  Future<MonitorResult<List<SlowQueryEntry>>> listSlowQueries({
    required String sessionId,
    SlowQuerySort sort = SlowQuerySort.totalTime,
    int limit = 50,
    String database = '',
    List<SlowQuerySourceKind> sources = const [],
  });

  Future<MonitorResult<TopologyModel>> getTopology(String sessionId);
}

final monitorRepositoryProvider = Provider<MonitorRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcMonitorRepository(() => supervisor.connection);
});

class GrpcMonitorRepository implements MonitorRepository {
  GrpcMonitorRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _options = CallOptions(timeout: const Duration(seconds: 15));

  CoreConnection get _conn =>
      _connection() ?? (throw StateError('Core is not connected'));

  @override
  Future<MonitorResult<List<MetricDescriptor>>> listMetrics(
    String sessionId,
  ) async {
    final pb.ListMetricsResponse response;
    try {
      response = await _conn.monitorService.listMetrics(
        pb.ListMetricsRequest(sessionId: sessionId),
        options: _options,
      );
    } on GrpcError catch (error) {
      return MonitorResult.failed(_grpcError(error));
    }
    if (response.hasError()) {
      return MonitorResult.failed(_errorFromProto(response.error));
    }
    return MonitorResult.ok([
      for (final descriptor in response.metrics)
        _descriptorFromProto(descriptor),
    ]);
  }

  @override
  Stream<MonitorWatchEvent> watchMetrics({
    required String sessionId,
    Duration interval = const Duration(seconds: 2),
  }) {
    final controller = StreamController<MonitorWatchEvent>();
    ResponseStream<pb.WatchMetricsResponse>? call;
    StreamSubscription<pb.WatchMetricsResponse>? subscription;
    var cancelled = false;

    controller.onListen = () {
      try {
        call = _conn.monitorService.watchMetrics(
          pb.WatchMetricsRequest(
            sessionId: sessionId,
            intervalMs: interval.inMilliseconds,
          ),
        );
        subscription = call!.listen(
          (event) {
            if (cancelled) return;
            final mapped = _watchEventFromProto(event);
            if (mapped != null) controller.add(mapped);
          },
          onError: (Object error) {
            if (cancelled) return;
            if (error is GrpcError) {
              if (error.code == StatusCode.cancelled) {
                if (!controller.isClosed) unawaited(controller.close());
                return;
              }
              if (!controller.isClosed) {
                controller.add(WatchErrorEvent(_grpcError(error)));
                unawaited(controller.close());
              }
              return;
            }
            if (!controller.isClosed) {
              controller.add(
                WatchErrorEvent(
                  MonitorError(
                    kind: MonitorErrorKind.server,
                    message: error.toString(),
                  ),
                ),
              );
              unawaited(controller.close());
            }
          },
          onDone: () {
            if (!controller.isClosed) unawaited(controller.close());
          },
          cancelOnError: true,
        );
      } on Object catch (error) {
        if (!controller.isClosed) {
          controller.add(
            WatchErrorEvent(
              error is GrpcError
                  ? _grpcError(error)
                  : MonitorError(
                      kind: MonitorErrorKind.server,
                      message: error.toString(),
                    ),
            ),
          );
          unawaited(controller.close());
        }
      }
    };

    controller.onCancel = () async {
      cancelled = true;
      await call?.cancel();
      await subscription?.cancel();
    };

    return controller.stream;
  }

  @override
  Future<MonitorResult<List<ActivityEntry>>> listActivity({
    required String sessionId,
    bool includeIdle = false,
  }) async {
    final pb.ListActivityResponse response;
    try {
      response = await _conn.monitorService.listActivity(
        pb.ListActivityRequest(sessionId: sessionId, includeIdle: includeIdle),
        options: _options,
      );
    } on GrpcError catch (error) {
      return MonitorResult.failed(_grpcError(error));
    }
    final activities = [
      for (final activity in response.activities) _activityFromProto(activity),
    ];
    if (response.hasError()) {
      return MonitorResult.partial(activities, _errorFromProto(response.error));
    }
    return MonitorResult.ok(activities);
  }

  @override
  Future<MonitorError?> cancelActivity({
    required String sessionId,
    required String activityId,
    required bool terminate,
    required bool confirmed,
  }) async {
    final pb.CancelActivityResponse response;
    try {
      response = await _conn.monitorService.cancelActivity(
        pb.CancelActivityRequest(
          sessionId: sessionId,
          activityId: activityId,
          terminate: terminate,
          confirmed: confirmed,
        ),
        options: _options,
      );
    } on GrpcError catch (error) {
      return _grpcError(error);
    }
    return response.hasError() ? _errorFromProto(response.error) : null;
  }

  @override
  Future<MonitorResult<List<SlowQuerySource>>> getSlowQuerySources(
    String sessionId,
  ) async {
    final pb.GetSlowQuerySourcesResponse response;
    try {
      response = await _conn.monitorService.getSlowQuerySources(
        pb.GetSlowQuerySourcesRequest(sessionId: sessionId),
        options: _options,
      );
    } on GrpcError catch (error) {
      return MonitorResult.failed(_grpcError(error));
    }
    if (response.hasError()) {
      return MonitorResult.failed(_errorFromProto(response.error));
    }
    return MonitorResult.ok([
      for (final source in response.sources) _sourceFromProto(source),
    ]);
  }

  @override
  Future<MonitorResult<List<SlowQueryEntry>>> listSlowQueries({
    required String sessionId,
    SlowQuerySort sort = SlowQuerySort.totalTime,
    int limit = 50,
    String database = '',
    List<SlowQuerySourceKind> sources = const [],
  }) async {
    final pb.ListSlowQueriesResponse response;
    try {
      response = await _conn.monitorService.listSlowQueries(
        pb.ListSlowQueriesRequest(
          sessionId: sessionId,
          sort: _protoSort(sort),
          limit: limit,
          database: database,
          sources: [for (final source in sources) _protoSourceKind(source)],
        ),
        options: _options,
      );
    } on GrpcError catch (error) {
      return MonitorResult.failed(_grpcError(error));
    }
    if (response.hasError()) {
      return MonitorResult.failed(_errorFromProto(response.error));
    }
    return MonitorResult.ok([
      for (final query in response.queries) _slowQueryFromProto(query),
    ]);
  }

  @override
  Future<MonitorResult<TopologyModel>> getTopology(String sessionId) async {
    final pb.GetTopologyResponse response;
    try {
      response = await _conn.monitorService.getTopology(
        pb.GetTopologyRequest(sessionId: sessionId),
        options: _options,
      );
    } on GrpcError catch (error) {
      return MonitorResult.failed(_grpcError(error));
    }
    if (response.hasError()) {
      return MonitorResult.failed(_errorFromProto(response.error));
    }
    return MonitorResult.ok(_topologyFromProto(response.topology));
  }
}

MonitorWatchEvent? _watchEventFromProto(pb.WatchMetricsResponse event) {
  switch (event.whichEvent()) {
    case pb.WatchMetricsResponse_Event.backfill:
      final b = event.backfill;
      return WatchBackfillEvent(
        MetricBackfill(
          descriptors: [
            for (final descriptor in b.metrics)
              _descriptorFromProto(descriptor),
          ],
          samples: [for (final sample in b.samples) _sampleFromProto(sample)],
          intervalMs: b.intervalMs,
        ),
      );
    case pb.WatchMetricsResponse_Event.sample:
      return WatchSampleEvent(_sampleFromProto(event.sample));
    case pb.WatchMetricsResponse_Event.error:
      return WatchErrorEvent(_errorFromProto(event.error));
    case pb.WatchMetricsResponse_Event.notSet:
      return null;
  }
}

MetricDescriptor _descriptorFromProto(pb.MetricDescriptor d) =>
    MetricDescriptor(
      key: d.key,
      label: d.label,
      unit: _unitFromProto(d.unit),
      kind: _kindFromProto(d.kind),
      group: _groupFromProto(d.group),
      description: d.description,
    );

MetricSample _sampleFromProto(pb.MetricSample s) {
  final map = <String, double?>{};
  for (final v in s.values) {
    // Unset values must stay null (never 0) so charts render gaps.
    map[v.key] = v.hasValue() ? v.value : null;
  }
  return MetricSample(unixMs: s.unixMs.toInt(), values: map);
}

ActivityEntry _activityFromProto(pb.Activity a) => ActivityEntry(
  id: a.id,
  user: a.user,
  database: a.database,
  client: a.client,
  state: a.state,
  query: a.query,
  startedUnixMs: a.hasStartedUnixMs() ? a.startedUnixMs.toInt() : null,
  durationMs: a.hasDurationMs() ? a.durationMs : null,
  wait: a.wait,
  details: _statsFromProto(a.details),
  cancellable: a.cancellable,
);

SlowQuerySource _sourceFromProto(pb.SlowQuerySource s) => SlowQuerySource(
  kind: _sourceKindFromProto(s.kind),
  name: s.name,
  available: s.available,
  reason: s.hasReason() ? _errorFromProto(s.reason) : null,
);

SlowQueryEntry _slowQueryFromProto(pb.SlowQuery q) => SlowQueryEntry(
  fingerprint: q.fingerprint,
  text: q.text,
  sample: q.sample,
  calls: q.hasCalls() ? q.calls.toInt() : null,
  totalMs: q.hasTotalMs() ? q.totalMs : null,
  meanMs: q.hasMeanMs() ? q.meanMs : null,
  maxMs: q.hasMaxMs() ? q.maxMs : null,
  rows: q.hasRows() ? q.rows.toInt() : null,
  database: q.database,
  user: q.user,
  firstSeenUnixMs: q.hasFirstSeenUnixMs() ? q.firstSeenUnixMs.toInt() : null,
  lastSeenUnixMs: q.hasLastSeenUnixMs() ? q.lastSeenUnixMs.toInt() : null,
  source: _sourceKindFromProto(q.source),
  collection: q.collection,
  details: _statsFromProto(q.details),
);

TopologyModel _topologyFromProto(pb.Topology t) => TopologyModel(
  kind: _topologyKindFromProto(t.kind),
  groups: [for (final group in t.groups) _topologyGroupFromProto(group)],
  currentMemberId: t.currentMemberId,
  readPreference: t.readPreference,
  details: _statsFromProto(t.details),
);

TopologyGroup _topologyGroupFromProto(pb.TopologyGroup g) => TopologyGroup(
  name: g.name,
  kind: _topologyGroupKindFromProto(g.kind),
  members: [for (final member in g.members) _topologyMemberFromProto(member)],
  details: _statsFromProto(g.details),
);

TopologyMember _topologyMemberFromProto(pb.TopologyMember m) => TopologyMember(
  id: m.id,
  address: m.address,
  role: _topologyRoleFromProto(m.role),
  state: m.state,
  healthy: m.healthy,
  lagSeconds: m.hasLagSeconds() ? m.lagSeconds : null,
  syncSource: m.syncSource,
  priority: m.hasPriority() ? m.priority : null,
  votes: m.hasVotes() ? m.votes : null,
  version: m.version,
  uptimeSeconds: m.hasUptimeSeconds() ? m.uptimeSeconds.toInt() : null,
  isCurrent: m.isCurrent,
  details: _statsFromProto(m.details),
);

List<MonitorStat> _statsFromProto(List<stats_pb.StatEntry> entries) => [
  for (final entry in entries)
    MonitorStat(key: entry.key, label: entry.label, value: entry.value),
];

MonitorError _errorFromProto(pb.MonitorError error) => MonitorError(
  kind: switch (error.kind) {
    pb.MonitorErrorKind.MONITOR_ERROR_KIND_CONFIRMATION_REQUIRED =>
      MonitorErrorKind.confirmationRequired,
    pb.MonitorErrorKind.MONITOR_ERROR_KIND_UNSUPPORTED =>
      MonitorErrorKind.unsupported,
    pb.MonitorErrorKind.MONITOR_ERROR_KIND_UNAVAILABLE =>
      MonitorErrorKind.unavailable,
    pb.MonitorErrorKind.MONITOR_ERROR_KIND_PERMISSION =>
      MonitorErrorKind.permission,
    pb.MonitorErrorKind.MONITOR_ERROR_KIND_NETWORK => MonitorErrorKind.network,
    pb.MonitorErrorKind.MONITOR_ERROR_KIND_TIMEOUT => MonitorErrorKind.timeout,
    pb.MonitorErrorKind.MONITOR_ERROR_KIND_CANCELED =>
      MonitorErrorKind.canceled,
    pb.MonitorErrorKind.MONITOR_ERROR_KIND_SERVER => MonitorErrorKind.server,
    _ => MonitorErrorKind.unspecified,
  },
  message: error.message,
  hint: error.hint,
  operation: error.operation,
);

MonitorError _grpcError(GrpcError error) {
  final kind = switch (error.code) {
    StatusCode.unimplemented ||
    StatusCode.failedPrecondition => MonitorErrorKind.unsupported,
    StatusCode.permissionDenied ||
    StatusCode.unauthenticated => MonitorErrorKind.permission,
    StatusCode.unavailable => MonitorErrorKind.network,
    StatusCode.deadlineExceeded => MonitorErrorKind.timeout,
    StatusCode.cancelled => MonitorErrorKind.canceled,
    _ => MonitorErrorKind.server,
  };
  final message = error.message;
  return MonitorError(
    kind: kind,
    message: message != null && message.isNotEmpty ? message : error.codeName,
  );
}

MetricUnit _unitFromProto(pb.MetricUnit unit) => switch (unit) {
  pb.MetricUnit.METRIC_UNIT_COUNT => MetricUnit.count,
  pb.MetricUnit.METRIC_UNIT_PER_SECOND => MetricUnit.perSecond,
  pb.MetricUnit.METRIC_UNIT_BYTES => MetricUnit.bytes,
  pb.MetricUnit.METRIC_UNIT_PERCENT => MetricUnit.percent,
  pb.MetricUnit.METRIC_UNIT_MILLISECONDS => MetricUnit.milliseconds,
  pb.MetricUnit.METRIC_UNIT_SECONDS => MetricUnit.seconds,
  _ => MetricUnit.unspecified,
};

MetricKind _kindFromProto(pb.MetricKind kind) => switch (kind) {
  pb.MetricKind.METRIC_KIND_GAUGE => MetricKind.gauge,
  pb.MetricKind.METRIC_KIND_COUNTER => MetricKind.counter,
  _ => MetricKind.unspecified,
};

MetricGroup _groupFromProto(pb.MetricGroup group) => switch (group) {
  pb.MetricGroup.METRIC_GROUP_CONNECTIONS => MetricGroup.connections,
  pb.MetricGroup.METRIC_GROUP_THROUGHPUT => MetricGroup.throughput,
  pb.MetricGroup.METRIC_GROUP_CACHE => MetricGroup.cache,
  pb.MetricGroup.METRIC_GROUP_MEMORY => MetricGroup.memory,
  pb.MetricGroup.METRIC_GROUP_REPLICATION => MetricGroup.replication,
  pb.MetricGroup.METRIC_GROUP_STORAGE => MetricGroup.storage,
  pb.MetricGroup.METRIC_GROUP_LOCKS => MetricGroup.locks,
  pb.MetricGroup.METRIC_GROUP_OTHER => MetricGroup.other,
  _ => MetricGroup.unspecified,
};

SlowQuerySourceKind _sourceKindFromProto(pb.SlowQuerySourceKind kind) =>
    switch (kind) {
      pb.SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_STATEMENT_SUMMARY =>
        SlowQuerySourceKind.statementSummary,
      pb.SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_PROFILER =>
        SlowQuerySourceKind.profiler,
      pb.SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_SLOWLOG =>
        SlowQuerySourceKind.slowlog,
      pb.SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_RUNNING =>
        SlowQuerySourceKind.running,
      _ => SlowQuerySourceKind.unspecified,
    };

pb.SlowQuerySourceKind _protoSourceKind(SlowQuerySourceKind kind) =>
    switch (kind) {
      SlowQuerySourceKind.statementSummary =>
        pb.SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_STATEMENT_SUMMARY,
      SlowQuerySourceKind.profiler =>
        pb.SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_PROFILER,
      SlowQuerySourceKind.slowlog =>
        pb.SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_SLOWLOG,
      SlowQuerySourceKind.running =>
        pb.SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_RUNNING,
      SlowQuerySourceKind.unspecified =>
        pb.SlowQuerySourceKind.SLOW_QUERY_SOURCE_KIND_UNSPECIFIED,
    };

pb.SlowQuerySort _protoSort(SlowQuerySort sort) => switch (sort) {
  SlowQuerySort.totalTime => pb.SlowQuerySort.SLOW_QUERY_SORT_TOTAL_TIME,
  SlowQuerySort.meanTime => pb.SlowQuerySort.SLOW_QUERY_SORT_MEAN_TIME,
  SlowQuerySort.calls => pb.SlowQuerySort.SLOW_QUERY_SORT_CALLS,
};

TopologyKind _topologyKindFromProto(pb.TopologyKind kind) => switch (kind) {
  pb.TopologyKind.TOPOLOGY_KIND_STANDALONE => TopologyKind.standalone,
  pb.TopologyKind.TOPOLOGY_KIND_REPLICA_SET => TopologyKind.replicaSet,
  pb.TopologyKind.TOPOLOGY_KIND_SHARDED => TopologyKind.sharded,
  pb.TopologyKind.TOPOLOGY_KIND_PRIMARY_REPLICA => TopologyKind.primaryReplica,
  pb.TopologyKind.TOPOLOGY_KIND_REDIS_CLUSTER => TopologyKind.redisCluster,
  pb.TopologyKind.TOPOLOGY_KIND_SENTINEL => TopologyKind.sentinel,
  _ => TopologyKind.unspecified,
};

TopologyGroupKind _topologyGroupKindFromProto(
  pb.TopologyGroupKind kind,
) => switch (kind) {
  pb.TopologyGroupKind.TOPOLOGY_GROUP_KIND_REPLICA_SET =>
    TopologyGroupKind.replicaSet,
  pb.TopologyGroupKind.TOPOLOGY_GROUP_KIND_SHARD => TopologyGroupKind.shard,
  pb.TopologyGroupKind.TOPOLOGY_GROUP_KIND_CONFIG => TopologyGroupKind.config,
  pb.TopologyGroupKind.TOPOLOGY_GROUP_KIND_ROUTERS => TopologyGroupKind.routers,
  pb.TopologyGroupKind.TOPOLOGY_GROUP_KIND_SENTINELS =>
    TopologyGroupKind.sentinels,
  _ => TopologyGroupKind.unspecified,
};

TopologyRole _topologyRoleFromProto(pb.TopologyRole role) => switch (role) {
  pb.TopologyRole.TOPOLOGY_ROLE_PRIMARY => TopologyRole.primary,
  pb.TopologyRole.TOPOLOGY_ROLE_SECONDARY => TopologyRole.secondary,
  pb.TopologyRole.TOPOLOGY_ROLE_ARBITER => TopologyRole.arbiter,
  pb.TopologyRole.TOPOLOGY_ROLE_HIDDEN => TopologyRole.hidden,
  pb.TopologyRole.TOPOLOGY_ROLE_DELAYED => TopologyRole.delayed,
  pb.TopologyRole.TOPOLOGY_ROLE_ROUTER => TopologyRole.router,
  pb.TopologyRole.TOPOLOGY_ROLE_CONFIG => TopologyRole.config,
  pb.TopologyRole.TOPOLOGY_ROLE_REPLICA => TopologyRole.replica,
  pb.TopologyRole.TOPOLOGY_ROLE_SENTINEL => TopologyRole.sentinel,
  _ => TopologyRole.unspecified,
};
