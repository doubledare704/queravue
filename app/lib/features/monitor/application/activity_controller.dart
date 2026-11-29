import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connection_session.dart';
import '../data/monitor_repository.dart';
import '../domain/monitor_models.dart';
import 'monitor_capabilities.dart';

@immutable
class ActivityState {
  const ActivityState({
    this.activities = const [],
    this.includeIdle = false,
    this.loading = false,
    this.visible = false,
    this.cancelSupported = true,
    this.terminateSupported = true,
    this.error,
    this.cancellingId,
    this.actionError,
  });

  final List<ActivityEntry> activities;
  final bool includeIdle;
  final bool loading;
  final bool visible;
  final bool cancelSupported;
  final bool terminateSupported;
  final MonitorError? error;
  final String? cancellingId;
  final MonitorError? actionError;

  ActivityState copyWith({
    List<ActivityEntry>? activities,
    bool? includeIdle,
    bool? loading,
    bool? visible,
    bool? cancelSupported,
    bool? terminateSupported,
    MonitorError? error,
    bool clearError = false,
    String? cancellingId,
    bool clearCancellingId = false,
    MonitorError? actionError,
    bool clearActionError = false,
  }) => ActivityState(
    activities: activities ?? this.activities,
    includeIdle: includeIdle ?? this.includeIdle,
    loading: loading ?? this.loading,
    visible: visible ?? this.visible,
    cancelSupported: cancelSupported ?? this.cancelSupported,
    terminateSupported: terminateSupported ?? this.terminateSupported,
    error: clearError ? null : (error ?? this.error),
    cancellingId: clearCancellingId
        ? null
        : (cancellingId ?? this.cancellingId),
    actionError: clearActionError ? null : (actionError ?? this.actionError),
  );
}

class ActivityController extends Notifier<ActivityState> {
  ActivityController(this.key);

  static const pollInterval = Duration(seconds: 2);

  final MonitorTabKey key;
  Timer? _timer;
  String? _sessionId;
  bool _visible = false;
  bool _includeIdle = false;
  bool _inFlight = false;
  int _generation = 0;

  @override
  ActivityState build() {
    _stopTimer();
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
    return ActivityState(visible: _visible, includeIdle: _includeIdle);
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

  Future<void> setIncludeIdle(bool includeIdle) async {
    if (_includeIdle == includeIdle) return;
    _includeIdle = includeIdle;
    state = state.copyWith(includeIdle: includeIdle);
    await refresh();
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
          .listActivity(sessionId: sessionId, includeIdle: _includeIdle);
      if (!ref.mounted || gen != _generation) return;
      if (result.isOk) {
        state = state.copyWith(
          activities: List.unmodifiable(result.value!),
          loading: false,
          clearError: true,
        );
      } else {
        state = state.copyWith(
          activities: result.value != null
              ? List.unmodifiable(result.value!)
              : null,
          loading: false,
          error: result.error,
        );
      }
    } finally {
      _inFlight = false;
    }
  }

  Future<MonitorError?> cancelActivity(
    String activityId, {
    required bool terminate,
    required bool confirmed,
  }) async {
    final sessionId = _sessionId;
    if (sessionId == null) return null;
    final gen = _generation;
    state = state.copyWith(cancellingId: activityId, clearActionError: true);
    final error = await ref
        .read(monitorRepositoryProvider)
        .cancelActivity(
          sessionId: sessionId,
          activityId: activityId,
          terminate: terminate,
          confirmed: confirmed,
        );
    if (!ref.mounted || gen != _generation) return error;
    final unsupported = error?.kind == MonitorErrorKind.unsupported;
    state = state.copyWith(
      clearCancellingId: true,
      actionError: error,
      cancelSupported: unsupported && !terminate ? false : null,
      terminateSupported: unsupported && terminate ? false : null,
    );
    if (error == null) await refresh();
    return error;
  }

  void dismissActionError() {
    state = state.copyWith(clearActionError: true);
  }
}

final activityControllerProvider = NotifierProvider.autoDispose
    .family<ActivityController, ActivityState, MonitorTabKey>(
      ActivityController.new,
    );
