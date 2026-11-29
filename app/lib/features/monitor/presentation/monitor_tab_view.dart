import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/panes/pane_sizes.dart';
import '../../connections/application/connection_session.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_layout_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../keyvalue/application/key_value_actions.dart';
import '../application/activity_controller.dart';
import '../application/metrics_controller.dart';
import '../application/monitor_actions.dart';
import '../application/monitor_capabilities.dart';
import '../application/slow_queries_controller.dart';
import '../application/topology_controller.dart';
import 'activity_view.dart';
import 'dashboard_view.dart';
import 'slow_queries_view.dart';
import 'topology_view.dart';

class MonitorTabView extends ConsumerStatefulWidget {
  const MonitorTabView({super.key, required this.tab});

  final EditorTab tab;

  @override
  ConsumerState<MonitorTabView> createState() => _MonitorTabViewState();
}

class _MonitorTabViewState extends ConsumerState<MonitorTabView> {
  bool? _lastActivityVisible;
  bool? _lastTopologyVisible;
  ActivityController? _activityController;
  TopologyController? _topologyController;

  MonitorTabKey get _key =>
      (tabId: widget.tab.id, connectionId: widget.tab.connectionId);

  @override
  void dispose() {
    final activity = _activityController;
    final topology = _topologyController;
    if (activity != null || topology != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        activity?.setVisible(false);
        topology?.setVisible(false);
      });
    }
    super.dispose();
  }

  void _syncVisibility({
    required bool activityVisible,
    required bool topologyVisible,
    required MonitorCapabilities caps,
  }) {
    final key = _key;
    final activityNotifier =
        caps.hasMonitor && (activityVisible || (_lastActivityVisible ?? false))
        ? ref.read(activityControllerProvider(key).notifier)
        : null;
    final topologyNotifier =
        caps.hasTopology && (topologyVisible || (_lastTopologyVisible ?? false))
        ? ref.read(topologyControllerProvider(key).notifier)
        : null;
    _activityController = activityNotifier;
    _topologyController = topologyNotifier;

    if (_lastActivityVisible == activityVisible &&
        _lastTopologyVisible == topologyVisible) {
      return;
    }
    _lastActivityVisible = activityVisible;
    _lastTopologyVisible = topologyVisible;
    if (activityNotifier == null && topologyNotifier == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      activityNotifier?.setVisible(activityVisible);
      topologyNotifier?.setVisible(topologyVisible);
    });
  }

  @override
  Widget build(BuildContext context) {
    final connectionId = widget.tab.connectionId;
    final caps = ref.watch(monitorCapabilitiesProvider(connectionId));
    final sections = caps.availableSections;
    if (sections.isEmpty) {
      _syncVisibility(
        activityVisible: false,
        topologyVisible: false,
        caps: caps,
      );
      return const Center(
        child: Text('Monitoring is not supported for this connection.'),
      );
    }

    final session = ref.watch(connectionSessionProvider(connectionId));
    if (!session.isConnected) {
      _syncVisibility(
        activityVisible: false,
        topologyVisible: false,
        caps: caps,
      );
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Connect to start monitoring.'),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('monitor-connect'),
              onPressed: session.isConnecting
                  ? null
                  : () => unawaited(
                      ref
                          .read(
                            connectionSessionProvider(connectionId).notifier,
                          )
                          .connect(),
                    ),
              child: Text(session.isConnecting ? 'Connecting…' : 'Connect'),
            ),
          ],
        ),
      );
    }

    final key = _key;
    final requested = ref.watch(monitorSectionProvider(key));
    final activeSection = requested != null && sections.contains(requested)
        ? requested
        : sections.first;

    final tabVisible = _isTabVisible(connectionId);
    _syncVisibility(
      activityVisible: tabVisible && activeSection == MonitorSection.activity,
      topologyVisible: tabVisible && activeSection == MonitorSection.topology,
      caps: caps,
    );

    if (caps.hasMonitor) {
      ref.watch(metricsControllerProvider(key));
    }

    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: cs.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final section in sections) ...[
                    ChoiceChip(
                      key: Key('monitor-section-${section.name}'),
                      label: Text(_sectionLabel(section)),
                      selected: section == activeSection,
                      onSelected: (_) => ref
                          .read(monitorSectionProvider(key).notifier)
                          .select(section),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (activeSection) {
            MonitorSection.dashboard => MonitorDashboardView(
              state: ref.watch(metricsControllerProvider(key)),
              onWindowChanged: (window) => ref
                  .read(metricsControllerProvider(key).notifier)
                  .setWindow(window),
              onRetry: () =>
                  ref.read(metricsControllerProvider(key).notifier).retry(),
            ),
            MonitorSection.activity => ActivityView(
              state: ref.watch(activityControllerProvider(key)),
              onToggleIncludeIdle: (include) => ref
                  .read(activityControllerProvider(key).notifier)
                  .setIncludeIdle(include),
              onRefresh: () =>
                  ref.read(activityControllerProvider(key).notifier).refresh(),
              onCancelActivity:
                  (id, {required terminate, required confirmed}) => ref
                      .read(activityControllerProvider(key).notifier)
                      .cancelActivity(
                        id,
                        terminate: terminate,
                        confirmed: confirmed,
                      ),
              onDismissActionError: () => ref
                  .read(activityControllerProvider(key).notifier)
                  .dismissActionError(),
            ),
            MonitorSection.slowQueries => SlowQueriesView(
              state: ref.watch(slowQueriesControllerProvider(key)),
              isProduction: ref.watch(
                connectionIsProductionProvider(connectionId),
              ),
              canOpenSqlEditor: !ref.watch(
                connectionIsDocumentOnlyProvider(connectionId),
              ),
              onSortChanged: (sort) => ref
                  .read(slowQueriesControllerProvider(key).notifier)
                  .setSort(sort),
              onLimitChanged: (limit) => ref
                  .read(slowQueriesControllerProvider(key).notifier)
                  .setLimit(limit),
              onRefresh: () => ref
                  .read(slowQueriesControllerProvider(key).notifier)
                  .refresh(),
              onExplain: (query) => ref.read(explainSlowQueryProvider)(
                context,
                ref,
                connectionId: connectionId,
                query: query,
              ),
              onOpenEnableCommand: (command) => ref
                  .read(editorTabsProvider.notifier)
                  .openQueryWithSql(connectionId, command),
            ),
            MonitorSection.topology => TopologyView(
              state: ref.watch(topologyControllerProvider(key)),
              onRefresh: () =>
                  ref.read(topologyControllerProvider(key).notifier).refresh(),
              onAcknowledgePrimaryChange: () => ref
                  .read(topologyControllerProvider(key).notifier)
                  .acknowledgePrimaryChange(),
            ),
          },
        ),
      ],
    );
  }

  bool _isTabVisible(String connectionId) {
    final tabs = ref.watch(editorTabsProvider);
    final tabsForConn = tabs.tabsFor(connectionId);
    if (tabsForConn.isEmpty) return true;
    final selectedConn = ref.watch(selectedConnectionProvider);
    if (selectedConn != null && selectedConn != connectionId) return false;
    if (ref.watch(hasKeyValueProvider(connectionId))) {
      if (ref.watch(keyValueShowingWorkspaceProvider(connectionId))) {
        return false;
      }
      return tabs.activeFor(connectionId)?.id == widget.tab.id;
    }
    final layout = ref.watch(editorLayoutProvider).of(connectionId);
    if (layout.groups.isEmpty) {
      return tabs.activeFor(connectionId)?.id == widget.tab.id;
    }
    final maximized = ref.watch(
      paneSizesProvider.select((p) => p.editorMaximized),
    );
    if (maximized) {
      final focused = layout.focused.clamp(0, layout.groups.length - 1);
      return layout.groups[focused].activeId == widget.tab.id;
    }
    return layout.groups.any((g) => g.activeId == widget.tab.id);
  }
}

String _sectionLabel(MonitorSection section) => switch (section) {
  MonitorSection.dashboard => 'Dashboard',
  MonitorSection.activity => 'Activity',
  MonitorSection.slowQueries => 'Slow queries',
  MonitorSection.topology => 'Topology',
};
