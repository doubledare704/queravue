import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/core_supervisor.dart';
import '../../core_status/core_status_controller.dart';
import '../data/task_repository.dart';
import '../domain/task_models.dart';

enum TasksConnection { unavailable, connecting, live, reconnecting }

@immutable
class TasksState {
  const TasksState({
    this.connection = TasksConnection.connecting,
    this.jobs = const [],
    this.activeRuns = const {},
    this.lastRunByJob = const {},
  });

  final TasksConnection connection;
  final List<JobModel> jobs;
  final Map<String, RunModel> activeRuns;
  final Map<String, RunModel> lastRunByJob;

  bool get hasActiveRuns => activeRuns.isNotEmpty;

  JobModel? jobById(String id) {
    for (final job in jobs) {
      if (job.id == id) return job;
    }
    return null;
  }

  TasksState copyWith({
    TasksConnection? connection,
    List<JobModel>? jobs,
    Map<String, RunModel>? activeRuns,
    Map<String, RunModel>? lastRunByJob,
  }) => TasksState(
    connection: connection ?? this.connection,
    jobs: jobs ?? this.jobs,
    activeRuns: activeRuns ?? this.activeRuns,
    lastRunByJob: lastRunByJob ?? this.lastRunByJob,
  );
}

final tasksResubscribeDelayProvider = Provider<Duration Function(int attempt)>(
  (ref) => backoffDelay,
);

class TasksController extends Notifier<TasksState> {
  StreamSubscription<TaskWatchEvent>? _subscription;
  Timer? _retryTimer;
  int _generation = 0;
  int _attempt = 0;

  @override
  TasksState build() {
    final status = ref.watch(coreStatusProvider);
    _cancelWatch();
    ref.onDispose(_cancelWatch);

    switch (status) {
      case CoreConnected(:final info) when info.capabilities.contains('tasks'):
        Future.microtask(_subscribe);
        return const TasksState();
      case CoreConnected():
        return const TasksState(connection: TasksConnection.unavailable);
      case CoreStarting():
        return const TasksState();
      case CoreReconnecting():
        return const TasksState(connection: TasksConnection.reconnecting);
    }
  }

  void _cancelWatch() {
    _generation++;
    _retryTimer?.cancel();
    _retryTimer = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void _subscribe() {
    if (!ref.mounted) return;
    final generation = _generation;
    try {
      _subscription = ref
          .read(taskRepositoryProvider)
          .watchTasks()
          .listen(
            (event) {
              if (generation == _generation) _apply(event);
            },
            onError: (Object _) => _scheduleResubscribe(generation),
            onDone: () => _scheduleResubscribe(generation),
            cancelOnError: true,
          );
    } on Object {
      _scheduleResubscribe(generation);
    }
  }

  void _scheduleResubscribe(int generation) {
    if (!ref.mounted || generation != _generation) return;
    state = state.copyWith(connection: TasksConnection.reconnecting);
    unawaited(_subscription?.cancel());
    _subscription = null;
    _attempt++;
    _retryTimer = Timer(
      ref.read(tasksResubscribeDelayProvider)(_attempt),
      _subscribe,
    );
  }

  void _apply(TaskWatchEvent event) {
    switch (event) {
      case TaskSnapshotEvent():
        _attempt = 0;
        state = TasksState(
          connection: TasksConnection.live,
          jobs: _sorted(event.jobs),
          activeRuns: {for (final run in event.activeRuns) run.id: run},
          lastRunByJob: state.lastRunByJob,
        );
      case JobChangedEvent(:final job):
        final jobs = [
          for (final existing in state.jobs)
            if (existing.id != job.id) existing,
          job,
        ];
        state = state.copyWith(jobs: _sorted(jobs));
      case JobRemovedEvent(:final jobId):
        state = state.copyWith(
          jobs: [
            for (final job in state.jobs)
              if (job.id != jobId) job,
          ],
          activeRuns: {
            for (final entry in state.activeRuns.entries)
              if (entry.value.jobId != jobId) entry.key: entry.value,
          },
          lastRunByJob: {...state.lastRunByJob}..remove(jobId),
        );
      case RunChangedEvent(:final run):
        final active = {...state.activeRuns};
        if (run.status.isActive) {
          active[run.id] = run;
          state = state.copyWith(activeRuns: active);
        } else {
          active.remove(run.id);
          state = state.copyWith(
            activeRuns: active,
            lastRunByJob: {...state.lastRunByJob, run.jobId: run},
          );
        }
    }
  }

  static List<JobModel> _sorted(List<JobModel> jobs) =>
      [...jobs]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

final tasksControllerProvider = NotifierProvider<TasksController, TasksState>(
  TasksController.new,
);
