import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/core_supervisor.dart';
import '../../core_status/core_status_controller.dart';
import '../domain/task_format.dart';
import '../domain/task_models.dart';
import 'tasks_controller.dart';

class TaskFailuresViewedAt extends Notifier<DateTime> {
  @override
  DateTime build() => DateTime.now();

  void markViewed() => state = DateTime.now();
}

final taskFailuresViewedAtProvider =
    NotifierProvider<TaskFailuresViewedAt, DateTime>(TaskFailuresViewedAt.new);

final tasksAvailableProvider = Provider<bool>((ref) {
  final status = ref.watch(coreStatusProvider);
  return status is CoreConnected && status.info.capabilities.contains('tasks');
});

final runningTaskCountProvider = Provider<int>(
  (ref) => ref.watch(
    tasksControllerProvider.select(
      (s) => s.activeRuns.values
          .where((r) => r.status == RunStatus.running)
          .length,
    ),
  ),
);

final failuresSinceViewedProvider = Provider<int>((ref) {
  final viewedAt = ref.watch(taskFailuresViewedAtProvider);
  return ref.watch(
    tasksControllerProvider.select(
      (s) => s.lastRunByJob.values
          .where(
            (r) =>
                r.status.isFailure &&
                (r.finishedAt?.isAfter(viewedAt) ?? false),
          )
          .length,
    ),
  );
});
