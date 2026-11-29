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
  int _sourcesGeneration = 0;
  int _queriesGeneration = 0;
  bool _loadingSources = false;
  bool _loadingQueries = false;

  @override
  SlowQueriesState build() {
    _generation++;
    _sourcesGeneration++;
    _queriesGeneration++;
    _loadingSources = false;
    _loadingQueries = false;
    ref.onDispose(() {
      _generation++;
      _sourcesGeneration++;
      _queriesGeneration++;
    });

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
    final sessionGen = _generation;
    final sourcesGen = ++_sourcesGeneration;
    final queriesGen = ++_queriesGeneration;
    final repo = ref.read(monitorRepositoryProvider);
    _loadingSources = true;
    _loadingQueries = true;
    state = state.copyWith(loading: true);

    final sourcesFuture = repo.getSlowQuerySources(sessionId).then((res) {
      if (!ref.mounted ||
          sessionGen != _generation ||
          sourcesGen != _sourcesGeneration) {
        return;
      }
      _loadingSources = false;
      state = state.copyWith(
        sources: res.isOk ? List.unmodifiable(res.value!) : null,
        sourcesError: res.error,
        clearSourcesError: res.isOk,
        loading: _loadingSources || _loadingQueries,
      );
    });

    final queriesFuture = repo
        .listSlowQueries(
          sessionId: sessionId,
          sort: state.sort,
          limit: state.limit,
        )
        .then((res) {
          if (!ref.mounted ||
              sessionGen != _generation ||
              queriesGen != _queriesGeneration) {
            return;
          }
          _loadingQueries = false;
          state = state.copyWith(
            queries: res.isOk ? List.unmodifiable(res.value!) : null,
            queriesError: res.error,
            clearQueriesError: res.isOk,
            loading: _loadingSources || _loadingQueries,
          );
        });

    await (sourcesFuture, queriesFuture).wait;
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
    final sessionGen = _generation;
    final queriesGen = ++_queriesGeneration;
    _loadingQueries = true;
    state = state.copyWith(loading: true);
    final res = await ref
        .read(monitorRepositoryProvider)
        .listSlowQueries(
          sessionId: sessionId,
          sort: state.sort,
          limit: state.limit,
        );
    if (!ref.mounted ||
        sessionGen != _generation ||
        queriesGen != _queriesGeneration) {
      return;
    }
    _loadingQueries = false;
    state = state.copyWith(
      queries: res.isOk ? List.unmodifiable(res.value!) : null,
      queriesError: res.error,
      clearQueriesError: res.isOk,
      loading: _loadingSources || _loadingQueries,
    );
  }
}

final slowQueriesControllerProvider = NotifierProvider.autoDispose
    .family<SlowQueriesController, SlowQueriesState, MonitorTabKey>(
      SlowQueriesController.new,
    );
