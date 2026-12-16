import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../connections/application/connection_session.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../explain/application/explain_actions.dart';
import '../domain/monitor_models.dart';
import 'activity_controller.dart';
import 'metrics_controller.dart';
import 'monitor_capabilities.dart';
import 'slow_queries_controller.dart';
import 'slow_query_explain.dart';
import 'topology_controller.dart';

typedef ExplainSlowQueryCallback = void Function(
  BuildContext context,
  WidgetRef ref, {
  required String connectionId,
  required SlowQueryEntry query,
});

final explainSlowQueryProvider = Provider<ExplainSlowQueryCallback>(
  (ref) => explainSlowQuery,
);

void explainSlowQuery(
  BuildContext context,
  WidgetRef ref, {
  required String connectionId,
  required SlowQueryEntry query,
}) {
  final route = routeSlowQueryExplain(
    query: query,
    canExplain: ref.read(connectionCanExplainProvider(connectionId)),
    isSqlConnection: !ref.read(connectionIsDocumentOnlyProvider(connectionId)),
  );
  switch (route) {
    case ExplainInPlanView(:final target):
      if (openExplain(context, ref, connectionId, () => target)) return;
      openSlowQueryInEditor(ref, connectionId, query);
    case OpenInEditor(:final notice):
      openSlowQueryInEditor(ref, connectionId, query);
      if (notice != null) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(notice)));
      }
  }
}

void openSlowQueryInEditor(
  WidgetRef ref,
  String connectionId,
  SlowQueryEntry query,
) {
  final text = query.displayText;
  final tabs = ref.read(editorTabsProvider.notifier);
  if (ref.read(connectionIsDocumentOnlyProvider(connectionId)) &&
      ref.read(connectionHasShellProvider(connectionId))) {
    final tab = tabs.openShell(connectionId, database: query.database);
    tab.controller.text = text;
    return;
  }
  tabs.openQueryWithSql(connectionId, text);
}

void openMonitorTab(
  WidgetRef ref,
  String connectionId, {
  MonitorSection? section,
}) {
  final tab = ref.read(editorTabsProvider.notifier).openMonitor(connectionId);
  ref
      .read(keyValueShowingWorkspaceProvider(connectionId).notifier)
      .showWorkspace(false);
  if (section != null) {
    ref
        .read(
          monitorSectionProvider((tabId: tab.id, connectionId: connectionId))
              .notifier,
        )
        .select(section);
  }
}

EditorTab? _activeMonitorTab(ActionWatch watch) {
  final id = watch(selectedConnectionProvider);
  if (id == null) return null;
  final tab = watch(editorTabsProvider).activeFor(id);
  return tab != null && tab.isMonitor ? tab : null;
}

List<AppAction> monitorActions() => [
  AppAction(
    id: 'monitor.open',
    title: 'Open server monitor',
    subtitle: 'Metrics dashboard, activity, slow queries and topology',
    category: ActionCategory.view,
    defaultChord: const KeyChord(
      LogicalKeyboardKey.keyM,
      primary: true,
      alt: true,
    ),
    enabledWhen: (watch) {
      final id = watch(selectedConnectionProvider);
      return id != null && watch(monitorCapabilitiesProvider(id)).any;
    },
    run: (_, ref) async {
      final id = ref.read(selectedConnectionProvider);
      if (id != null && ref.read(monitorCapabilitiesProvider(id)).any) {
        openMonitorTab(ref, id);
      }
    },
  ),
  AppAction(
    id: 'monitor.openTopology',
    title: 'Open cluster topology',
    subtitle: 'Replica set, sharded cluster or replication members',
    category: ActionCategory.view,
    defaultChord: const KeyChord(
      LogicalKeyboardKey.keyO,
      primary: true,
      alt: true,
    ),
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final id = watch(selectedConnectionProvider);
      return id != null && watch(monitorCapabilitiesProvider(id)).hasTopology;
    },
    run: (_, ref) async {
      final id = ref.read(selectedConnectionProvider);
      if (id != null && ref.read(monitorCapabilitiesProvider(id)).hasTopology) {
        openMonitorTab(ref, id, section: MonitorSection.topology);
      }
    },
  ),
  AppAction(
    id: 'monitor.openSlowQueries',
    title: 'Open slow queries',
    subtitle: 'Slowest statements and source status',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) {
      final id = watch(selectedConnectionProvider);
      return id != null &&
          watch(monitorCapabilitiesProvider(id)).hasSlowQueries;
    },
    run: (_, ref) async {
      final id = ref.read(selectedConnectionProvider);
      if (id != null &&
          ref.read(monitorCapabilitiesProvider(id)).hasSlowQueries) {
        openMonitorTab(ref, id, section: MonitorSection.slowQueries);
      }
    },
  ),
  AppAction(
    id: 'monitor.refresh',
    title: 'Refresh monitor view',
    category: ActionCategory.view,
    defaultChord: const KeyChord(
      LogicalKeyboardKey.keyR,
      primary: true,
      alt: true,
    ),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _activeMonitorTab(watch) != null,
    run: (_, ref) async {
      final tab = _activeMonitorTab(ref.read);
      if (tab == null) return;
      final key = (tabId: tab.id, connectionId: tab.connectionId);
      final caps = ref.read(monitorCapabilitiesProvider(tab.connectionId));
      final available = caps.availableSections;
      if (available.isEmpty) return;
      final selected = ref.read(monitorSectionProvider(key));
      final section = selected != null && available.contains(selected)
          ? selected
          : available.first;
      switch (section) {
        case MonitorSection.dashboard:
          ref.read(metricsControllerProvider(key).notifier).retry();
        case MonitorSection.activity:
          await ref.read(activityControllerProvider(key).notifier).refresh();
        case MonitorSection.slowQueries:
          await ref.read(slowQueriesControllerProvider(key).notifier).refresh();
        case MonitorSection.topology:
          await ref.read(topologyControllerProvider(key).notifier).refresh();
      }
    },
  ),
  for (final (section, title, check)
      in <(MonitorSection, String, bool Function(MonitorCapabilities))>[
        (MonitorSection.dashboard, 'Monitor: Dashboard', (c) => c.hasMonitor),
        (MonitorSection.activity, 'Monitor: Activity', (c) => c.hasMonitor),
        (
          MonitorSection.slowQueries,
          'Monitor: Slow queries',
          (c) => c.hasSlowQueries,
        ),
        (MonitorSection.topology, 'Monitor: Topology', (c) => c.hasTopology),
      ])
    AppAction(
      id: 'monitor.section.${section.name}',
      title: title,
      category: ActionCategory.view,
      hideWhenDisabled: true,
      enabledWhen: (watch) {
        final tab = _activeMonitorTab(watch);
        return tab != null &&
            check(watch(monitorCapabilitiesProvider(tab.connectionId)));
      },
      run: (_, ref) async {
        final tab = _activeMonitorTab(ref.read);
        if (tab == null) return;
        ref
            .read(
              monitorSectionProvider((
                tabId: tab.id,
                connectionId: tab.connectionId,
              )).notifier,
            )
            .select(section);
      },
    ),
];
