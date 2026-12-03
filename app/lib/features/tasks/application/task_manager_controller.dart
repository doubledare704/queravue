import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/task_repository.dart';
import '../domain/task_models.dart';
import 'tasks_controller.dart';

sealed class TaskActionOutcome {
  const TaskActionOutcome();
}

final class ActionDone extends TaskActionOutcome {
  const ActionDone();
}

final class ActionNeedsConfirmation extends TaskActionOutcome {
  const ActionNeedsConfirmation(this.failure);

  final TaskFailure failure;
}

final class ActionFailed extends TaskActionOutcome {
  const ActionFailed(this.failure);

  final TaskFailure failure;
}

@immutable
class TaskManagerState {
  const TaskManagerState({
    this.selectedJobId,
    this.selectedRunId,
    this.statusFilter = const {},
    this.runs = const [],
    this.nextPageToken = '',
    this.loadingRuns = false,
    this.runsFailure,
    this.detail,
  });

  final String? selectedJobId;
  final String? selectedRunId;
  final Set<RunStatus> statusFilter;
  final List<RunModel> runs;
  final String nextPageToken;
  final bool loadingRuns;
  final TaskFailure? runsFailure;
  final RunModel? detail;

  bool get hasMoreRuns => nextPageToken.isNotEmpty;

  TaskManagerState copyWith({
    String? selectedJobId,
    bool clearJob = false,
    String? selectedRunId,
    bool clearRun = false,
    Set<RunStatus>? statusFilter,
    List<RunModel>? runs,
    String? nextPageToken,
    bool? loadingRuns,
    TaskFailure? runsFailure,
    bool clearRunsFailure = false,
    RunModel? detail,
    bool clearDetail = false,
  }) => TaskManagerState(
    selectedJobId: clearJob ? null : (selectedJobId ?? this.selectedJobId),
    selectedRunId: clearRun ? null : (selectedRunId ?? this.selectedRunId),
    statusFilter: statusFilter ?? this.statusFilter,
    runs: runs ?? this.runs,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    loadingRuns: loadingRuns ?? this.loadingRuns,
    runsFailure: clearRunsFailure ? null : (runsFailure ?? this.runsFailure),
    detail: clearDetail ? null : (detail ?? this.detail),
  );
}

class TaskManagerController extends Notifier<TaskManagerState> {
  int _generation = 0;

  @override
  TaskManagerState build() {
    ref.listen(tasksControllerProvider, _onTasksChanged);
    return const TaskManagerState();
  }

  TaskRepository get _repository => ref.read(taskRepositoryProvider);

  void _onTasksChanged(TasksState? previous, TasksState next) {
    final jobId = state.selectedJobId;
    if (jobId == null) return;
    if (next.jobById(jobId) == null &&
        next.connection == TasksConnection.live) {
      _generation++;
      state = const TaskManagerState();
      return;
    }
    if (previous != null &&
        previous.connection != TasksConnection.live &&
        next.connection == TasksConnection.live) {
      unawaited(reloadRuns());
      return;
    }
    if (state.runsFailure != null) return;
    final lastRun = next.lastRunByJob[jobId];
    final live = [
      for (final run in next.activeRuns.values)
        if (run.jobId == jobId) run,
      if (lastRun != null && lastRun != previous?.lastRunByJob[jobId]) lastRun,
    ];
    for (final run in live) {
      _upsertRun(run);
    }
  }

  void _upsertRun(RunModel run) {
    final filter = state.statusFilter;
    final matches = filter.isEmpty || filter.contains(run.status);
    final index = state.runs.indexWhere((r) => r.id == run.id);
    var runs = state.runs;
    if (index >= 0) {
      runs = [...runs];
      if (matches) {
        runs[index] = run;
      } else {
        runs.removeAt(index);
      }
    } else if (matches) {
      runs = [run, ...runs];
    }
    state = state.copyWith(
      runs: runs,
      detail: state.selectedRunId == run.id ? run : state.detail,
    );
  }

  void selectJob(String? jobId) {
    if (jobId == state.selectedJobId) return;
    _generation++;
    state = TaskManagerState(
      selectedJobId: jobId,
      statusFilter: state.statusFilter,
    );
    if (jobId != null) unawaited(reloadRuns());
  }

  void moveJobSelection(int delta) {
    final jobs = ref.read(tasksControllerProvider).jobs;
    if (jobs.isEmpty) return;
    final current = jobs.indexWhere((j) => j.id == state.selectedJobId);
    final next = current < 0 ? 0 : (current + delta).clamp(0, jobs.length - 1);
    selectJob(jobs[next].id);
  }

  void setStatusFilter(Set<RunStatus> statuses) {
    state = state.copyWith(statusFilter: statuses);
    unawaited(reloadRuns());
  }

  Future<void> reloadRuns() async {
    final jobId = state.selectedJobId;
    if (jobId == null) return;
    final generation = ++_generation;
    state = state.copyWith(
      loadingRuns: true,
      runs: const [],
      nextPageToken: '',
      clearRunsFailure: true,
    );
    await _loadPage(jobId, '', generation);
  }

  Future<void> loadMoreRuns() async {
    final jobId = state.selectedJobId;
    if (jobId == null || state.loadingRuns || !state.hasMoreRuns) return;
    final generation = ++_generation;
    state = state.copyWith(loadingRuns: true, clearRunsFailure: true);
    await _loadPage(jobId, state.nextPageToken, generation);
  }

  Future<void> _loadPage(String jobId, String token, int generation) async {
    final result = await _repository.listRuns(
      jobId: jobId,
      statuses: state.statusFilter.toList(),
      pageToken: token,
    );
    if (!ref.mounted ||
        generation != _generation ||
        state.selectedJobId != jobId) {
      return;
    }
    final page = result.value;
    if (page == null) {
      state = state.copyWith(loadingRuns: false, runsFailure: result.error);
      return;
    }
    final known = {for (final r in state.runs) r.id};
    state = state.copyWith(
      loadingRuns: false,
      runs: [
        ...state.runs,
        for (final run in page.runs)
          if (!known.contains(run.id)) run,
      ],
      nextPageToken: page.nextPageToken,
    );
  }

  Future<void> selectRun(String? runId) async {
    if (runId == null) {
      state = state.copyWith(clearRun: true, clearDetail: true);
      return;
    }
    final cached = state.runs.where((r) => r.id == runId).firstOrNull;
    state = state.copyWith(selectedRunId: runId, detail: cached);
    final result = await _repository.getRun(runId);
    if (!ref.mounted || state.selectedRunId != runId) return;
    final run = result.value;
    if (run != null) state = state.copyWith(detail: run);
  }

  void selectNewestRun() {
    final newest = state.runs.firstOrNull;
    if (newest != null) unawaited(selectRun(newest.id));
  }

  Future<TaskActionOutcome> runNow(
    String jobId, {
    bool confirmed = false,
  }) async {
    final result = await _repository.runJobNow(jobId, confirmed: confirmed);
    return _outcome(result.error);
  }

  Future<TaskActionOutcome> cancelRun(String runId) async =>
      _outcome(await _repository.cancelRun(runId));

  Future<TaskActionOutcome> setEnabled(
    String jobId, {
    required bool enabled,
    bool confirmed = false,
  }) async {
    final result = await _repository.setJobEnabled(
      jobId,
      enabled: enabled,
      confirmed: confirmed,
    );
    return _outcome(result.error);
  }

  Future<TaskActionOutcome> deleteJob(String jobId) async =>
      _outcome(await _repository.deleteJob(jobId));

  Future<TaskActionOutcome> pruneHistory({String jobId = ''}) async {
    final result = await _repository.pruneRuns(jobId: jobId);
    if (result.isOk && jobId == state.selectedJobId) await reloadRuns();
    return _outcome(result.error);
  }

  TaskActionOutcome _outcome(TaskFailure? failure) {
    if (failure == null) return const ActionDone();
    return failure.needsConfirmation
        ? ActionNeedsConfirmation(failure)
        : ActionFailed(failure);
  }
}

final taskManagerControllerProvider =
    NotifierProvider<TaskManagerController, TaskManagerState>(
      TaskManagerController.new,
    );
