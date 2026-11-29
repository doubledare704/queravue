import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connection_session.dart';
import '../data/monitor_repository.dart';
import '../domain/monitor_models.dart';
import 'monitor_capabilities.dart';

const slowQueryLimitChoices = <int>[25, 50, 100, 250, 500];

@immutable
class SlowQueriesState {
  const SlowQueriesState({
    this.sources = const [],
    this.queries = const [],
    this.sort = SlowQuerySort.totalTime,
    this.limit = 50,
    this.loading = false,
    this.sourcesError,
    this.queriesError,
  });

  final List<SlowQuerySource> sources;
  final List<SlowQueryEntry> queries;
  final SlowQuerySort sort;
  final int limit;
  final bool loading;
  final MonitorError? sourcesError;
  final MonitorError? queriesError;

  SlowQueriesState copyWith({
    List<SlowQuerySource>? sources,
    List<SlowQueryEntry>? queries,
    SlowQuerySort? sort,
    int? limit,
    bool? loading,
    MonitorError? sourcesError,
    bool clearSourcesError = false,
    MonitorError? queriesError,
    bool clearQueriesError = false,
  }) => SlowQueriesState(
    sources: sources ?? this.sources,
    queries: queries ?? this.queries,
    sort: sort ?? this.sort,
    limit: limit ?? this.limit,
    loading: loading ?? this.loading,
    sourcesError: clearSourcesError
        ? null
        : (sourcesError ?? this.sourcesError),
    queriesError: clearQueriesError
        ? null
        : (queriesError ?? this.queriesError),
  );
}

class SlowQueriesController extends Notifier<SlowQueriesState> {
  SlowQueriesController(this.key);

  final MonitorTabKey key;
  String? _sessionId;
  int _generation = 0;

  @override
  SlowQueriesState build() {
    _generation++;
    ref.onDispose(() => _generation++);

    _sessionId = ref.watch(
      connectionSessionProvider(key.connectionId).select((s) => s.sessionId),
    );
    if (_sessionId != null) {
      final gen = _generation;
      Future.microtask(() {
        if (ref.mounted && gen == _generation) unawaited(refresh());
      });
    }
    return const SlowQueriesState();
  }

  Future<void> refresh() async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    final gen = _generation;
    final repo = ref.read(monitorRepositoryProvider);
    state = state.copyWith(loading: true);

    final results = await (
      repo.getSlowQuerySources(sessionId),
      repo.listSlowQueries(
        sessionId: sessionId,
        sort: state.sort,
        limit: state.limit,
      ),
    ).wait;

    if (!ref.mounted || gen != _generation) return;
    final (sourcesRes, queriesRes) = results;
    state = state.copyWith(
      sources: sourcesRes.isOk ? List.unmodifiable(sourcesRes.value!) : null,
      sourcesError: sourcesRes.error,
      clearSourcesError: sourcesRes.isOk,
      queries: queriesRes.isOk ? List.unmodifiable(queriesRes.value!) : null,
      queriesError: queriesRes.error,
      clearQueriesError: queriesRes.isOk,
      loading: false,
    );
  }

  Future<void> setSort(SlowQuerySort sort) async {
    if (state.sort == sort) return;
    state = state.copyWith(sort: sort);
    await _refreshQueries();
  }

  Future<void> setLimit(int limit) async {
    final clamped = limit.clamp(1, 500);
    if (state.limit == clamped) return;
    state = state.copyWith(limit: clamped);
    await _refreshQueries();
  }

  Future<void> _refreshQueries() async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    final gen = _generation;
    state = state.copyWith(loading: true);
    final res = await ref
        .read(monitorRepositoryProvider)
        .listSlowQueries(
          sessionId: sessionId,
          sort: state.sort,
          limit: state.limit,
        );
    if (!ref.mounted || gen != _generation) return;
    state = state.copyWith(
      queries: res.isOk ? List.unmodifiable(res.value!) : null,
      queriesError: res.error,
      clearQueriesError: res.isOk,
      loading: false,
    );
  }
}

final slowQueriesControllerProvider = NotifierProvider.autoDispose
    .family<SlowQueriesController, SlowQueriesState, MonitorTabKey>(
      SlowQueriesController.new,
    );
