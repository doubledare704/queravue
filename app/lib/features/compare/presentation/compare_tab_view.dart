import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../../connections/domain/models.dart';
import '../../tasks/application/task_attention.dart';
import '../application/compare_capabilities.dart';
import '../application/compare_controller.dart';
import '../application/data_compare_controller.dart';
import '../domain/compare_models.dart';
import 'compare_flows.dart';
import 'data_diff_view.dart';
import 'schema_diff_view.dart';

class CompareTabView extends ConsumerWidget {
  const CompareTabView({super.key, required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(compareSchemaAvailableProvider);
    final data = ref.watch(compareDataAvailableProvider);
    if (!schema && !data) {
      return const Center(
        key: Key('compare-unavailable'),
        child: Text('Comparison is not available in this core.'),
      );
    }
    final tabs = [
      if (schema) ('Schema', SchemaDiffView(tabId: tabId)),
      if (data) ('Data', DataDiffView(tabId: tabId)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        children: [
          CompareHeader(tabId: tabId),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final t in tabs) Tab(key: Key('tab-${t.$1}'), text: t.$1),
            ],
          ),
          Expanded(
            child: TabBarView(
              physics: const NeverScrollableScrollPhysics(),
              children: [for (final t in tabs) t.$2],
            ),
          ),
        ],
      ),
    );
  }
}

class CompareHeader extends ConsumerWidget {
  const CompareHeader({super.key, required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(compareControllerProvider(tabId));
    final dataState = ref.watch(dataCompareControllerProvider(tabId));
    final controller = ref.read(compareControllerProvider(tabId).notifier);
    final profiles = ref.watch(connectionsControllerProvider).value ?? const [];
    final busy =
        state.applying ||
        state.phase == DiffPhase.running ||
        dataState.applying ||
        dataState.phase == DiffPhase.running;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SidePicker(
              keyPrefix: 'source',
              label: 'Source (wanted state)',
              side: state.source,
              profiles: profiles,
              onChanged: controller.setSource,
              enabled: !busy,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: IconButton(
              key: const Key('swap-sides'),
              tooltip: 'Swap sides',
              icon: const Icon(Icons.swap_horiz),
              onPressed: busy ? null : controller.swapSides,
            ),
          ),
          if (ref.watch(tasksAvailableProvider))
            IconButton(
              key: const Key('schedule-compare'),
              tooltip: 'Schedule this compare…',
              icon: const Icon(Icons.schedule),
              onPressed: state.canRun
                  ? () => scheduleCompareFlow(context, ref, tabId)
                  : null,
            ),
          Expanded(
            child: SidePicker(
              keyPrefix: 'target',
              label: 'Target (will change)',
              side: state.target,
              profiles: profiles,
              onChanged: controller.setTarget,
              enabled: !busy,
            ),
          ),
        ],
      ),
    );
  }
}

class SidePicker extends StatelessWidget {
  const SidePicker({
    super.key,
    required this.keyPrefix,
    required this.label,
    required this.side,
    required this.profiles,
    required this.onChanged,
    this.enabled = true,
  });

  final bool enabled;
  final String keyPrefix;
  final String label;
  final CompareSideRef? side;
  final List<ConnectionProfile> profiles;
  final ValueChanged<CompareSideRef> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = side ?? const CompareSideRef(connectionId: '');
    final known = profiles.any((p) => p.id == current.connectionId);
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: KeyedSubtree(
            key: Key('$keyPrefix-connection'),
            child: DropdownButtonFormField<String>(
              key: ValueKey(known ? current.connectionId : null),
              initialValue: known ? current.connectionId : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: label, isDense: true),
              items: [
                for (final p in profiles)
                  DropdownMenuItem(
                    value: p.id,
                    child: Text(
                      p.production ? '${p.name} (production)' : p.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: !enabled
                  ? null
                  : (id) {
                      if (id != null) {
                        onChanged(current.copyWith(connectionId: id));
                      }
                    },
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: SyncedTextField(
            key: Key('$keyPrefix-database'),
            label: 'Database',
            value: current.database,
            enabled: enabled,
            onChanged: (v) => onChanged(current.copyWith(database: v)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: SyncedTextField(
            key: Key('$keyPrefix-schema'),
            label: 'Schema',
            value: current.schema,
            enabled: enabled,
            onChanged: (v) => onChanged(current.copyWith(schema: v)),
          ),
        ),
      ],
    );
  }
}

/// A text field that follows [value] when it changes from outside (a swap).
class SyncedTextField extends StatefulWidget {
  const SyncedTextField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final bool enabled;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<SyncedTextField> createState() => _SyncedTextFieldState();
}

class _SyncedTextFieldState extends State<SyncedTextField> {
  late final _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(SyncedTextField old) {
    super.didUpdateWidget(old);
    if (_controller.text != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    enabled: widget.enabled,
    decoration: InputDecoration(labelText: widget.label, isDense: true),
    onChanged: widget.onChanged,
  );
}
