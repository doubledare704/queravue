import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connection_session.dart';
import '../../editor/application/editor_tabs.dart';
import '../data/monitor_repository.dart';
import '../domain/monitor_models.dart';
import 'monitor_capabilities.dart';

@immutable
class MetricsState {
  const MetricsState({
    this.descriptors = const [],
    this.samples = const [],
    this.intervalMs = 2000,
    this.window = maxMonitorWindow,
    this.streaming = false,
    this.waitingForSession = false,
    this.globalError,
    this.groupErrors = const {},
  });

  final List<MetricDescriptor> descriptors;
  final List<MetricSample> samples;
  final int intervalMs;
  final Duration window;
  final bool streaming;
  final bool waitingForSession;
  final MonitorError? globalError;
  final Map<MetricGroup, MonitorError> groupErrors;

  List<MetricGroup> get groups {
    final present = {for (final d in descriptors) d.effectiveGroup};
    return [
      for (final group in metricGroupOrder)
        if (present.contains(group)) group,
    ];
  }

  List<MetricDescriptor> descriptorsFor(MetricGroup group) => [
    for (final d in descriptors)
      if (d.effectiveGroup == group) d,
  ];

  List<SparklinePoint> seriesFor(String key) => [
    for (final sample in samples)
      (unixMs: sample.unixMs, value: sample.values[key]),
  ];

  double? latestValueFor(String key) =>
      samples.isEmpty ? null : samples.last.values[key];

  int? get windowEndMs => samples.isEmpty ? null : samples.last.unixMs;

  int? get windowStartMs {
    final end = windowEndMs;
    return end == null ? null : end - window.inMilliseconds;
  }

  MetricsState copyWith({
    List<MetricDescriptor>? descriptors,
    List<MetricSample>? samples,
    int? intervalMs,
    Duration? window,
    bool? streaming,
    bool? waitingForSession,
    MonitorError? globalError,
    bool clearGlobalError = false,
    Map<MetricGroup, MonitorError>? groupErrors,
  }) => MetricsState(
    descriptors: descriptors ?? this.descriptors,
    samples: samples ?? this.samples,
    intervalMs: intervalMs ?? this.intervalMs,
    window: window ?? this.window,
    streaming: streaming ?? this.streaming,
    waitingForSession: waitingForSession ?? this.waitingForSession,
    globalError: clearGlobalError ? null : (globalError ?? this.globalError),
    groupErrors: groupErrors ?? this.groupErrors,
  );
}

class MetricsController extends Notifier<MetricsState> {
  MetricsController(this.key);

  final MonitorTabKey key;

  final _samples = ListQueue<MetricSample>();
  StreamSubscription<MonitorWatchEvent>? _subscription;
  VoidCallback? _releaseKeepAlive;
  int _generation = 0;
  Duration _window = maxMonitorWindow;

  @override
  MetricsState build() {
    _cancelWatch();
    _samples.clear();
    _releaseKeepAlive?.call();
    _releaseKeepAlive = null;
    ref.onDispose(() {
      _cancelWatch();
      _releaseKeepAlive?.call();
      _releaseKeepAlive = null;
    });

    final isOpenTab = ref
        .read(editorTabsProvider)
        .tabs
        .any((t) => t.id == key.tabId);
    if (isOpenTab) {
      final link = ref.keepAlive();
      _releaseKeepAlive = link.close;
      ref.listen<bool>(
        editorTabsProvider.select((s) => s.tabs.any((t) => t.id == key.tabId)),
        (_, open) {
          if (!open) {
            _cancelWatch();
            _releaseKeepAlive?.call();
            _releaseKeepAlive = null;
          }
        },
      );
    }

    final sessionId = ref.watch(
      connectionSessionProvider(key.connectionId).select((s) => s.sessionId),
    );
    final repo = ref.watch(monitorRepositoryProvider);
    if (sessionId == null) {
      return MetricsState(window: _window, waitingForSession: true);
    }

    final gen = _generation;
    Future.microtask(() {
      if (ref.mounted && gen == _generation) {
        _startWatch(repo, sessionId, gen);
      }
    });
    return MetricsState(window: _window, streaming: true);
  }

  void _cancelWatch() {
    _generation++;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void _startWatch(MonitorRepository repo, String sessionId, int gen) {
    _subscription = repo
        .watchMetrics(sessionId: sessionId)
        .listen(
          (event) {
            if (!ref.mounted || gen != _generation) return;
            _handleEvent(event);
          },
          onError: (Object error) {
            if (!ref.mounted || gen != _generation) return;
            state = state.copyWith(
              streaming: false,
              globalError: MonitorError(
                kind: MonitorErrorKind.server,
                message: error.toString(),
              ),
            );
          },
          onDone: () {
            if (!ref.mounted || gen != _generation) return;
            _subscription = null;
            state = state.copyWith(streaming: false);
          },
        );
  }

  void _handleEvent(MonitorWatchEvent event) {
    switch (event) {
      case WatchBackfillEvent(:final backfill):
        final intervalMs = backfill.intervalMs < 1000
            ? 2000
            : backfill.intervalMs;
        _samples
          ..clear()
          ..addAll(backfill.samples);
        _trimRetained(intervalMs);
        state = MetricsState(
          descriptors: List.unmodifiable(backfill.descriptors),
          samples: _visibleSamples(intervalMs),
          intervalMs: intervalMs,
          window: _window,
          streaming: true,
        );
      case WatchSampleEvent(:final sample):
        _samples.addLast(sample);
        _trimRetained(state.intervalMs);
        final updatedGroupErrors = Map<MetricGroup, MonitorError>.of(
          state.groupErrors,
        );
        for (final group in updatedGroupErrors.keys.toList()) {
          final descriptors = state.descriptorsFor(group);
          final recovered =
              descriptors.isNotEmpty &&
              descriptors.every((d) => sample.values[d.key] != null);
          if (recovered) updatedGroupErrors.remove(group);
        }
        state = state.copyWith(
          samples: _visibleSamples(state.intervalMs),
          streaming: true,
          clearGlobalError: state.globalError?.isNetwork != true,
          groupErrors: Map.unmodifiable(updatedGroupErrors),
        );
      case WatchErrorEvent(:final error):
        if (error.isNetwork) {
          _cancelWatch();
          state = state.copyWith(streaming: false, globalError: error);
          return;
        }
        final affected = _affectedGroups();
        final allGroups = state.groups;
        if (affected.isNotEmpty && affected.length < allGroups.length) {
          final updated = Map<MetricGroup, MonitorError>.of(state.groupErrors);
          for (final group in affected) {
            updated[group] = error;
          }
          state = state.copyWith(groupErrors: Map.unmodifiable(updated));
        } else {
          state = state.copyWith(globalError: error);
        }
    }
  }

  Set<MetricGroup> _affectedGroups() {
    if (_samples.isEmpty) return const {};
    final latest = _samples.last;
    final affected = <MetricGroup>{};
    for (final descriptor in state.descriptors) {
      if (latest.values[descriptor.key] == null) {
        affected.add(descriptor.effectiveGroup);
      }
    }
    return affected;
  }

  void _trimRetained(int intervalMs) {
    if (_samples.isEmpty) return;
    final cutoff = _samples.last.unixMs - maxMonitorWindow.inMilliseconds;
    while (_samples.isNotEmpty && _samples.first.unixMs < cutoff) {
      _samples.removeFirst();
    }
    final effectiveInterval = intervalMs < 1000 ? 1000 : intervalMs;
    final maxCount = (maxMonitorWindow.inMilliseconds ~/ effectiveInterval) + 2;
    while (_samples.length > maxCount) {
      _samples.removeFirst();
    }
  }

  List<MetricSample> _visibleSamples(int intervalMs) {
    if (_samples.isEmpty) return const [];
    final cutoff = _samples.last.unixMs - _window.inMilliseconds;
    final effectiveInterval = intervalMs < 1000 ? 1000 : intervalMs;
    final maxCount = (_window.inMilliseconds ~/ effectiveInterval) + 2;
    final visible = [
      for (final sample in _samples)
        if (sample.unixMs >= cutoff) sample,
    ];
    final drop = visible.length - maxCount;
    return List.unmodifiable(drop > 0 ? visible.skip(drop) : visible);
  }

  void setWindow(Duration next) {
    final clamped = next < const Duration(minutes: 1)
        ? const Duration(minutes: 1)
        : next > maxMonitorWindow
        ? maxMonitorWindow
        : next;
    _window = clamped;
    state = state.copyWith(
      window: clamped,
      samples: _visibleSamples(state.intervalMs),
    );
  }

  void retry() {
    final sessionId = ref.read(
      connectionSessionProvider(key.connectionId).select((s) => s.sessionId),
    );
    if (sessionId == null) return;
    _cancelWatch();
    final gen = _generation;
    state = state.copyWith(
      streaming: true,
      waitingForSession: false,
      clearGlobalError: true,
      groupErrors: const {},
    );
    _startWatch(ref.read(monitorRepositoryProvider), sessionId, gen);
  }
}

final metricsControllerProvider = NotifierProvider.autoDispose
    .family<MetricsController, MetricsState, MonitorTabKey>(
      MetricsController.new,
    );
