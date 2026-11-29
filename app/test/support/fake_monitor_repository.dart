import 'dart:async';

import 'package:queravue/features/monitor/data/monitor_repository.dart';
import 'package:queravue/features/monitor/domain/monitor_models.dart';

typedef WatchMetricsCall = ({String sessionId, Duration interval});
typedef ListActivityCall = ({String sessionId, bool includeIdle});
typedef CancelActivityCall = ({
  String sessionId,
  String activityId,
  bool terminate,
  bool confirmed,
});
typedef ListSlowQueriesCall = ({
  String sessionId,
  SlowQuerySort sort,
  int limit,
  String database,
  List<SlowQuerySourceKind> sources,
});

class FakeMonitorRepository implements MonitorRepository {
  FakeMonitorRepository({
    this.descriptors = const [],
    this.backfillSamples = const [],
    this.backfillIntervalMs = 2000,
    this.activities = const [],
    this.activityError,
    this.returnPartialActivities = false,
    this.slowQuerySources = const [],
    this.slowQueries = const [],
    this.onGetSlowQuerySources,
    this.onListSlowQueries,
    this.topology,
  });

  List<MetricDescriptor> descriptors;
  List<MetricSample> backfillSamples;
  int backfillIntervalMs;
  bool emitBackfillOnWatch = true;

  List<ActivityEntry> activities;
  MonitorError? activityError;
  bool returnPartialActivities = false;
  MonitorError? cancelError;

  List<SlowQuerySource> slowQuerySources;
  List<SlowQueryEntry> slowQueries;
  MonitorError? slowQuerySourcesError;
  MonitorError? slowQueriesError;
  Future<MonitorResult<List<SlowQuerySource>>> Function(String sessionId)?
  onGetSlowQuerySources;
  Future<MonitorResult<List<SlowQueryEntry>>> Function(
    ListSlowQueriesCall call,
  )?
  onListSlowQueries;

  TopologyModel? topology;
  final List<TopologyModel> topologyQueue = [];
  MonitorError? topologyError;

  final watchCalls = <WatchMetricsCall>[];
  final listActivityCalls = <ListActivityCall>[];
  final cancelCalls = <CancelActivityCall>[];
  final slowQuerySourceCalls = <String>[];
  final slowQueryCalls = <ListSlowQueriesCall>[];
  final topologyCalls = <String>[];

  int activeWatches = 0;
  int cancelledWatches = 0;

  final List<StreamController<MonitorWatchEvent>> _watchControllers = [];

  void emitWatchEvent(MonitorWatchEvent event) {
    for (final controller in _watchControllers.toList()) {
      if (!controller.isClosed) controller.add(event);
    }
  }

  Future<void> closeWatches() async {
    for (final controller in _watchControllers.toList()) {
      if (!controller.isClosed) await controller.close();
    }
    _watchControllers.clear();
  }

  @override
  Future<MonitorResult<List<MetricDescriptor>>> listMetrics(
    String sessionId,
  ) async => MonitorResult.ok(descriptors);

  @override
  Stream<MonitorWatchEvent> watchMetrics({
    required String sessionId,
    Duration interval = const Duration(seconds: 2),
  }) {
    watchCalls.add((sessionId: sessionId, interval: interval));
    late final StreamController<MonitorWatchEvent> controller;
    controller = StreamController<MonitorWatchEvent>(
      onListen: () {
        activeWatches++;
        if (emitBackfillOnWatch) {
          controller.add(
            WatchBackfillEvent(
              MetricBackfill(
                descriptors: descriptors,
                samples: backfillSamples,
                intervalMs: backfillIntervalMs,
              ),
            ),
          );
        }
      },
      onCancel: () async {
        activeWatches--;
        cancelledWatches++;
        _watchControllers.remove(controller);
        if (!controller.isClosed) await controller.close();
      },
    );
    _watchControllers.add(controller);
    return controller.stream;
  }

  @override
  Future<MonitorResult<List<ActivityEntry>>> listActivity({
    required String sessionId,
    bool includeIdle = false,
  }) async {
    listActivityCalls.add((sessionId: sessionId, includeIdle: includeIdle));
    final visible = [
      for (final a in activities)
        if (includeIdle || a.state != 'idle') a,
    ];
    if (activityError != null) {
      return returnPartialActivities
          ? MonitorResult.partial(visible, activityError!)
          : MonitorResult.failed(activityError!);
    }
    return MonitorResult.ok(visible);
  }

  @override
  Future<MonitorError?> cancelActivity({
    required String sessionId,
    required String activityId,
    required bool terminate,
    required bool confirmed,
  }) async {
    cancelCalls.add((
      sessionId: sessionId,
      activityId: activityId,
      terminate: terminate,
      confirmed: confirmed,
    ));
    if (cancelError != null) return cancelError;
    if (!confirmed) {
      return MonitorError(
        kind: MonitorErrorKind.confirmationRequired,
        message: 'Stopping activity requires confirmation',
        operation: '${terminate ? 'terminate' : 'cancel'} "$activityId"',
      );
    }
    activities = [
      for (final a in activities)
        if (a.id != activityId) a,
    ];
    return null;
  }

  @override
  Future<MonitorResult<List<SlowQuerySource>>> getSlowQuerySources(
    String sessionId,
  ) async {
    slowQuerySourceCalls.add(sessionId);
    final hook = onGetSlowQuerySources;
    if (hook != null) return hook(sessionId);
    if (slowQuerySourcesError != null) {
      return MonitorResult.failed(slowQuerySourcesError!);
    }
    return MonitorResult.ok(slowQuerySources);
  }

  @override
  Future<MonitorResult<List<SlowQueryEntry>>> listSlowQueries({
    required String sessionId,
    SlowQuerySort sort = SlowQuerySort.totalTime,
    int limit = 50,
    String database = '',
    List<SlowQuerySourceKind> sources = const [],
  }) async {
    final call = (
      sessionId: sessionId,
      sort: sort,
      limit: limit,
      database: database,
      sources: sources,
    );
    slowQueryCalls.add(call);
    final hook = onListSlowQueries;
    if (hook != null) return hook(call);
    if (slowQueriesError != null) {
      return MonitorResult.failed(slowQueriesError!);
    }
    final sorted = List<SlowQueryEntry>.of(slowQueries)
      ..sort(
        (a, b) => switch (sort) {
          SlowQuerySort.totalTime => (b.totalMs ?? -1).compareTo(
            a.totalMs ?? -1,
          ),
          SlowQuerySort.meanTime => (b.meanMs ?? -1).compareTo(a.meanMs ?? -1),
          SlowQuerySort.calls => (b.calls ?? -1).compareTo(a.calls ?? -1),
        },
      );
    return MonitorResult.ok(sorted.take(limit).toList());
  }

  @override
  Future<MonitorResult<TopologyModel>> getTopology(String sessionId) async {
    topologyCalls.add(sessionId);
    if (topologyError != null) return MonitorResult.failed(topologyError!);
    if (topologyQueue.isNotEmpty) {
      topology = topologyQueue.removeAt(0);
    }
    return MonitorResult.ok(
      topology ??
          const TopologyModel(kind: TopologyKind.standalone, groups: []),
    );
  }
}
