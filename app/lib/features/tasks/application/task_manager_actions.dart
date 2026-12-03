import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../agent/application/agent_controller.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../presentation/schedule_flows.dart';
import '../presentation/task_manager_flows.dart';
import 'task_attention.dart';
import 'task_manager_controller.dart';
import 'tasks_controller.dart';

bool openTaskManagerTab(WidgetRef ref) {
  final selected = ref.read(selectedConnectionProvider);
  final existing = ref
      .read(editorTabsProvider)
      .tabs
      .where((t) => t.isTaskManager)
      .firstOrNull;
  final connectionId = existing?.connectionId ?? selected;
  if (connectionId == null) return false;
  ref.read(editorTabsProvider.notifier).openTaskManager(connectionId);
  ref.read(selectedConnectionProvider.notifier).select(connectionId);
  return true;
}

bool _canOpen(ActionWatch watch) =>
    watch(tasksAvailableProvider) &&
    (watch(selectedConnectionProvider) != null ||
        watch(editorTabsProvider).tabs.any((t) => t.isTaskManager));

String? _selectedJobId(ActionWatch watch) {
  if (!watch(tasksAvailableProvider)) return null;
  final id = watch(taskManagerControllerProvider).selectedJobId;
  return id != null && watch(tasksControllerProvider).jobById(id) != null
      ? id
      : null;
}

String? _activeRunId(ActionWatch watch) {
  final id = _selectedJobId(watch);
  if (id == null) return null;
  return watch(tasksControllerProvider).activeRuns.values
      .where((r) => r.jobId == id)
      .firstOrNull
      ?.id;
}

bool _canScheduleScript(ActionWatch watch) {
  if (!watch(tasksAvailableProvider)) return false;
  final tab = watch(editorTabsProvider)
      .activeFor(watch(selectedConnectionProvider));
  return tab != null && (tab.isQuery || tab.isShell);
}

List<AppAction> taskManagerActions() => [
  AppAction(
    id: 'tasks.newJob',
    title: 'New scheduled job…',
    subtitle: 'Script, export or import on a schedule',
    category: ActionCategory.view,
    defaultChord: const KeyChord(
      LogicalKeyboardKey.keyJ,
      primary: true,
      alt: true,
      shift: true,
    ),
    enabledWhen: (watch) => watch(tasksAvailableProvider),
    run: newJobFlow,
  ),
  AppAction(
    id: 'tasks.scheduleScript',
    title: 'Schedule this script…',
    subtitle: 'Selection or file of the active editor, as a job',
    category: ActionCategory.view,
    defaultChord: const KeyChord(
      LogicalKeyboardKey.keyJ,
      primary: true,
      alt: true,
    ),
    enabledWhen: _canScheduleScript,
    run: scheduleActiveTabFlow,
  ),
  AppAction(
    id: 'tasks.open',
    title: 'Open task manager',
    subtitle: 'Scheduled jobs, run history and live logs',
    category: ActionCategory.view,
    enabledWhen: _canOpen,
    run: (_, ref) async {
      openTaskManagerTab(ref);
    },
  ),
  AppAction(
    id: 'tasks.runNow',
    title: 'Run selected job now',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final id = _selectedJobId(watch);
      return id != null &&
          !watch(tasksControllerProvider).jobById(id)!.isInvalid;
    },
    run: (context, ref) async {
      final id = _selectedJobId(ref.read);
      if (id != null) await runJobNowFlow(context, ref, id);
    },
  ),
  AppAction(
    id: 'tasks.cancel',
    title: 'Cancel running job',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) => _activeRunId(watch) != null,
    run: (context, ref) async {
      final id = _activeRunId(ref.read);
      if (id != null) await cancelRunFlow(context, ref, id);
    },
  ),
  AppAction(
    id: 'tasks.toggleEnabled',
    title: 'Enable or disable selected job',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final id = _selectedJobId(watch);
      return id != null &&
          !watch(tasksControllerProvider).jobById(id)!.isInvalid;
    },
    run: (context, ref) async {
      final id = _selectedJobId(ref.read);
      final job = id == null
          ? null
          : ref.read(tasksControllerProvider).jobById(id);
      if (job != null) {
        await setJobEnabledFlow(context, ref, job.id, enabled: !job.enabled);
      }
    },
  ),
  AppAction(
    id: 'tasks.agent.enable',
    title: 'Enable background agent',
    subtitle: 'Run scheduled jobs while Queravue is closed',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) =>
        watch(tasksAvailableProvider) &&
        !watch(agentControllerProvider).enabled,
    run: (_, ref) => ref.read(agentControllerProvider.notifier).enable(),
  ),
  AppAction(
    id: 'tasks.agent.restart',
    title: 'Restart background agent',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) =>
        watch(tasksAvailableProvider) && watch(agentControllerProvider).enabled,
    run: (_, ref) => ref.read(agentControllerProvider.notifier).restart(),
  ),
  AppAction(
    id: 'tasks.agent.stop',
    title: 'Stop background agent',
    subtitle: 'Jobs then run only while Queravue is open',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) =>
        watch(tasksAvailableProvider) && watch(agentControllerProvider).enabled,
    run: (_, ref) => ref.read(agentControllerProvider.notifier).disable(),
  ),
];
