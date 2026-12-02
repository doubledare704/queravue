import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/core_supervisor.dart';
import '../data/task_repository.dart';
import '../domain/task_models.dart';
import 'tasks_controller.dart';

const maxLogLinesInMemory = 5000;

@immutable
class LogRow {
  const LogRow.line({
    required int this.seq,
    required this.level,
    required this.message,
    this.time,
  }) : omitted = 0;

  const LogRow.gap(this.omitted)
    : seq = null,
      level = LogLevel.warn,
      message = '',
      time = null;

  final int? seq;
  final LogLevel level;
  final String message;
  final DateTime? time;
  final int omitted;

  bool get isGap => seq == null;

  String get text => isGap ? '… $omitted lines omitted …' : message;
}

@immutable
class RunLogState {
  const RunLogState({
    this.rows = const [],
    this.paused = false,
    this.trimmed = 0,
    this.reconnecting = false,
    this.held = 0,
  });

  final List<LogRow> rows;
  final int held;
  final bool paused;
  final int trimmed;
  final bool reconnecting;

  RunLogState copyWith({
    List<LogRow>? rows,
    bool? paused,
    int? trimmed,
    bool? reconnecting,
    int? held,
  }) => RunLogState(
    rows: rows ?? this.rows,
    paused: paused ?? this.paused,
    trimmed: trimmed ?? this.trimmed,
    reconnecting: reconnecting ?? this.reconnecting,
    held: held ?? this.held,
  );
}

final runLogResubscribeDelayProvider = Provider<Duration Function(int attempt)>(
  (ref) => backoffDelay,
);

class RunLogController extends Notifier<RunLogState> {
  RunLogController(this.runId);

  final String runId;
  StreamSubscription<RunLogEvent>? _subscription;
  Timer? _retryTimer;
  final List<LogRow> _heldWhilePaused = [];
  int _lastSeq = 0;
  int _attempt = 0;
  int _generation = 0;

  @override
  RunLogState build() {
    ref.onDispose(_stop);
    Future.microtask(_subscribe);
    return const RunLogState();
  }

  void _stop() {
    _generation++;
    _retryTimer?.cancel();
    _retryTimer = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void _subscribe() {
    if (!ref.mounted) return;
    final generation = ++_generation;
    try {
      _subscription = ref
          .read(taskRepositoryProvider)
          .streamRunLogs(runId, fromSeq: _lastSeq == 0 ? 0 : _lastSeq + 1)
          .listen(
            (event) {
              if (generation == _generation) _apply(event);
            },
            onError: (Object _) => _streamEnded(generation, failed: true),
            onDone: () => _streamEnded(generation, failed: false),
            cancelOnError: true,
          );
    } on Object {
      _streamEnded(generation, failed: true);
    }
  }

  void _streamEnded(int generation, {required bool failed}) {
    if (!ref.mounted || generation != _generation) return;
    final stillRunning = ref
        .read(tasksControllerProvider)
        .activeRuns
        .containsKey(runId);
    if (!failed && !stillRunning) {
      state = state.copyWith(reconnecting: false);
      return;
    }
    state = state.copyWith(reconnecting: true);
    unawaited(_subscription?.cancel());
    _subscription = null;
    _attempt++;
    _retryTimer = Timer(
      ref.read(runLogResubscribeDelayProvider)(_attempt),
      _subscribe,
    );
  }

  void _apply(RunLogEvent event) {
    _attempt = 0;
    final row = switch (event) {
      LogLineEvent() => LogRow.line(
        seq: event.seq,
        level: event.level,
        message: event.message,
        time: event.time,
      ),
      LogGapEvent() => LogRow.gap(event.omitted),
    };
    if (row.seq != null) {
      if (row.seq! <= _lastSeq) return;
      _lastSeq = row.seq!;
    }
    if (state.reconnecting) state = state.copyWith(reconnecting: false);
    if (state.paused) {
      _heldWhilePaused.add(row);
      if (_heldWhilePaused.length > maxLogLinesInMemory) {
        _heldWhilePaused.removeAt(0);
      }
      state = state.copyWith(held: _heldWhilePaused.length);
      return;
    }
    _append([row]);
  }

  void _append(List<LogRow> added) {
    final all = [...state.rows, ...added];
    final overflow = all.length - maxLogLinesInMemory;
    state = state.copyWith(
      rows: overflow > 0 ? all.sublist(overflow) : all,
      trimmed: overflow > 0 ? state.trimmed + overflow : state.trimmed,
    );
  }

  void pause() => state = state.copyWith(paused: true);

  void resume() {
    final held = [..._heldWhilePaused];
    _heldWhilePaused.clear();
    state = state.copyWith(paused: false, held: 0);
    if (held.isNotEmpty) _append(held);
  }

  String copyText() => state.rows.map((r) => r.text).join('\n');
}

final runLogProvider =
    NotifierProvider.family<RunLogController, RunLogState, String>(
      RunLogController.new,
    );
