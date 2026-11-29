import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connection_session.dart';
import '../../connections/application/connections_controller.dart';

enum MonitorSection { dashboard, activity, slowQueries, topology }

typedef MonitorTabKey = ({String tabId, String connectionId});

@immutable
class MonitorCapabilities {
  const MonitorCapabilities(this._names);

  final Set<String> _names;

  bool get hasMonitor => _names.contains('monitor');
  bool get hasSlowQueries => _names.contains('slow_queries');
  bool get hasTopology => _names.contains('topology');
  bool get any => hasMonitor || hasSlowQueries || hasTopology;

  List<MonitorSection> get availableSections => [
    if (hasMonitor) MonitorSection.dashboard,
    if (hasMonitor) MonitorSection.activity,
    if (hasSlowQueries) MonitorSection.slowQueries,
    if (hasTopology) MonitorSection.topology,
  ];
}

final monitorCapabilitiesProvider =
    Provider.family<MonitorCapabilities, String>(
      (ref, connectionId) => MonitorCapabilities(
        ref.watch(connectionCapabilitiesProvider(connectionId)) ?? const {},
      ),
    );

final connectionIsProductionProvider = Provider.family<bool, String>((
  ref,
  connectionId,
) {
  final list = ref.watch(connectionsControllerProvider).value ?? const [];
  return list.where((c) => c.id == connectionId).firstOrNull?.production ??
      false;
});

class MonitorSectionController extends Notifier<MonitorSection?> {
  MonitorSectionController(this.key);

  final MonitorTabKey key;

  @override
  MonitorSection? build() => null;

  void select(MonitorSection section) => state = section;
}

final monitorSectionProvider = NotifierProvider.autoDispose
    .family<MonitorSectionController, MonitorSection?, MonitorTabKey>(
      MonitorSectionController.new,
    );
