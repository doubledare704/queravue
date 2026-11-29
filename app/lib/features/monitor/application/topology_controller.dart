import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connection_session.dart';
import '../data/monitor_repository.dart';
import '../domain/monitor_models.dart';
import 'monitor_capabilities.dart';

@immutable
class TopologyState {
  const TopologyState({
    this.topology,
    this.loading = false,
    this.visible = false,
    this.error,
    this.lastUpdated,
    this.changedPrimaryMemberIds = const {},
  });

  final TopologyModel? topology;
  final bool loading;
  final bool visible;
  final MonitorError? error;
  final DateTime? lastUpdated;
  final Set<String> changedPrimaryMemberIds;

  TopologyState copyWith({
    TopologyModel? topology,
    bool? loading,
    bool? visible,
    MonitorError? error,
    bool clearError = false,
    DateTime? lastUpdated,
    Set<String>? changedPrimaryMemberIds,
  }) => TopologyState(
    topology: topology ?? this.topology,
    loading: loading ?? this.loading,
    visible: visible ?? this.visible,
    error: clearError ? null : (error ?? this.error),
    lastUpdated: lastUpdated ?? this.lastUpdated,
    changedPrimaryMemberIds:
        changedPrimaryMemberIds ?? this.changedPrimaryMemberIds,
  );
}

class TopologyController extends Notifier<TopologyState> {
  TopologyController(this.key);

  static const pollInterval = Duration(seconds: 5);

  final MonitorTabKey key;
  final _lastPrimaryByGroup = <String, String>{};
  Timer? _timer;
  String? _sessionId;
  bool _visible = false;
  bool _inFlight = false;
  int _generation = 0;

  @override
  TopologyState build() {
    _stopTimer();
    _lastPrimaryByGroup.clear();
    _generation++;
    ref.onDispose(() {
      _stopTimer();
      _generation++;
    });

    _sessionId = ref.watch(
      connectionSessionProvider(key.connectionId).select((s) => s.sessionId),
    );
    if (_visible && _sessionId != null) {
      final gen = _generation;
      Future.microtask(() {
        if (ref.mounted && gen == _generation && _visible) {
          _startPolling();
        }
      });
    }
    return TopologyState(visible: _visible);
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _startPolling() {
    if (_sessionId == null) return;
    _stopTimer();
    _timer = Timer.periodic(pollInterval, (_) => unawaited(refresh()));
    unawaited(refresh());
  }

  void setVisible(bool visible) {
    if (!ref.mounted || _visible == visible) return;
    _visible = visible;
    state = state.copyWith(visible: visible);
    if (visible && _sessionId != null) {
      _startPolling();
    } else {
      _stopTimer();
    }
  }

  Future<void> refresh() async {
    final sessionId = _sessionId;
    if (sessionId == null || _inFlight) return;
    _inFlight = true;
    final gen = _generation;
    state = state.copyWith(loading: true);
    try {
      final result = await ref
          .read(monitorRepositoryProvider)
          .getTopology(sessionId);
      if (!ref.mounted || gen != _generation) return;
      if (result.isOk) {
        final topology = result.value!;
        final changed = _trackPrimaryChanges(topology);
        state = state.copyWith(
          topology: topology,
          loading: false,
          clearError: true,
          lastUpdated: DateTime.now(),
          changedPrimaryMemberIds: changed,
        );
      } else {
        state = state.copyWith(loading: false, error: result.error);
      }
    } finally {
      _inFlight = false;
    }
  }

  Set<String> _trackPrimaryChanges(TopologyModel topology) {
    final currentPrimaryIds = <String>{};
    final changed = Set<String>.of(state.changedPrimaryMemberIds);

    for (final group in topology.groups) {
      final primary = group.members
          .where((m) => m.role == TopologyRole.primary)
          .firstOrNull;
      if (primary == null) continue;
      currentPrimaryIds.add(primary.id);
      final previousId = _lastPrimaryByGroup[group.key];
      if (previousId != null && previousId != primary.id) {
        changed
          ..remove(previousId)
          ..add(primary.id);
      }
      _lastPrimaryByGroup[group.key] = primary.id;
    }
    changed.retainAll(currentPrimaryIds);
    return Set.unmodifiable(changed);
  }

  void acknowledgePrimaryChange() {
    if (state.changedPrimaryMemberIds.isEmpty) return;
    state = state.copyWith(changedPrimaryMemberIds: const {});
  }
}

final topologyControllerProvider = NotifierProvider.autoDispose
    .family<TopologyController, TopologyState, MonitorTabKey>(
      TopologyController.new,
    );
