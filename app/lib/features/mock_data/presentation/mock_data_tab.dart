import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import '../../connections/application/connection_session.dart';
import '../../editor/application/editor_tabs.dart';
import '../application/mock_data_controller.dart';
import '../application/mock_data_support.dart';
import '../domain/mock_models.dart';
import '../domain/mock_spec_edit.dart' show totalRows;
import 'mock_data_flows.dart';
import 'preview_grid.dart';
import 'rule_editor.dart';
import 'rule_list.dart';
import 'run_panel.dart';
import 'target_list.dart';

class MockDataTab extends ConsumerStatefulWidget {
  const MockDataTab({super.key, required this.tab});

  final EditorTab tab;

  @override
  ConsumerState<MockDataTab> createState() => _MockDataTabState();
}

class _MockDataTabState extends ConsumerState<MockDataTab> {
  bool _askedForTargets = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      mockDataControllerProvider(widget.tab.id),
      (_, state) => _offerPicker(state),
      fireImmediately: true,
    );
  }

  void _offerPicker(MockDataState state) {
    if (_askedForTargets ||
        state.phase != MockPhase.ready ||
        state.spec.targets.isNotEmpty) {
      return;
    }
    _askedForTargets = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_addTargets());
    });
  }

  Future<void> _addTargets() =>
      addMockTargetsFlow(context, ref, widget.tab.id, widget.tab.connectionId);

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final provider = mockDataControllerProvider(tab.id);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    switch (state.phase) {
      case MockPhase.loading:
        return const Center(child: CircularProgressIndicator());
      case MockPhase.needsSession:
        return Center(
          child: FilledButton.tonal(
            onPressed: () => ref
                .read(connectionSessionProvider(tab.connectionId).notifier)
                .connect(),
            child: const Text('Connect to generate data'),
          ),
        );
      case MockPhase.unsupported:
        return const Center(
          child: Text('This connection cannot load generated data.'),
        );
      case MockPhase.failed:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(
                state.error ?? 'Could not prepare the generator.',
                key: const Key('mock-load-error'),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: () => ref.invalidate(provider),
                child: const Text('Retry'),
              ),
            ],
          ),
        );
      case MockPhase.ready:
        break;
    }
    final support = ref.watch(mockDataSupportProvider(tab.connectionId));
    final run = state.run;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Toolbar(
          tabId: tab.id,
          connectionId: tab.connectionId,
          state: state,
          onAddTargets: _addTargets,
        ),
        MockCycleBanner(
          cycles: state.openCycles,
          onSetNull: controller.setEdgeToNull,
          onLeaveOut: controller.leaveOutOfCycle,
        ),
        if (state.notice != null)
          _Notice(text: state.notice!, onDismiss: controller.dismissNotice),
        if (state.warnings.isNotEmpty) _Warnings(warnings: state.warnings),
        Expanded(
          child: state.spec.targets.isEmpty
              ? Center(
                  child: FilledButton.tonal(
                    key: const Key('mock-choose-targets'),
                    onPressed: _addTargets,
                    child: Text(
                      support.collections && !support.tables
                          ? 'Choose collections…'
                          : 'Choose tables…',
                    ),
                  ),
                )
              : _Body(
                  state: state,
                  controller: controller,
                  canReorder: !support.schemaGraph,
                ),
        ),
        if (run != null)
          MockRunPanel(
            run: run,
            onCancel: () => unawaited(controller.cancelRun()),
            onDismiss: controller.dismissRun,
          ),
      ],
    );
  }
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar({
    required this.tabId,
    required this.connectionId,
    required this.state,
    required this.onAddTargets,
  });

  final String tabId;
  final String connectionId;
  final MockDataState state;
  final Future<void> Function() onAddTargets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(mockDataControllerProvider(tabId).notifier);
    final busy = state.running;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            key: const Key('mock-add-targets'),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add…'),
            onPressed: busy ? null : () => unawaited(onAddTargets()),
          ),
          IconButton(
            key: const Key('mock-open-spec'),
            tooltip: 'Open saved spec',
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            onPressed: busy
                ? null
                : () => unawaited(openMockSpecFlow(context, ref, tabId)),
          ),
          IconButton(
            key: const Key('mock-save-spec'),
            tooltip: 'Save spec to the workspace',
            icon: const Icon(Icons.save_outlined, size: 18),
            onPressed: busy || state.spec.targets.isEmpty
                ? null
                : () => unawaited(saveMockSpecFlow(context, ref, tabId)),
          ),
          SeedField(
            seed: state.spec.seed,
            enabled: !busy,
            onChanged: controller.setSeed,
          ),
          OutlinedButton.icon(
            key: const Key('mock-new-seed'),
            icon: const Icon(Icons.casino_outlined, size: 16),
            label: const Text('New seed'),
            onPressed: busy ? null : controller.newSeed,
          ),
          IconButton(
            key: const Key('mock-refresh-preview'),
            tooltip: 'Refresh preview',
            icon: const Icon(Icons.refresh, size: 18),
            onPressed: busy
                ? null
                : () => unawaited(controller.refreshPreview()),
          ),
          FilledButton.icon(
            key: const Key('mock-run'),
            icon: const Icon(Icons.play_arrow, size: 18),
            label: Text('Generate ${formatCount(totalRows(state.spec))} rows'),
            onPressed: state.canRun
                ? () =>
                      unawaited(runMockFlow(context, ref, tabId, connectionId))
                : null,
          ),
        ],
      ),
    );
  }
}

class SeedField extends StatefulWidget {
  const SeedField({
    super.key,
    required this.seed,
    required this.onChanged,
    this.enabled = true,
  });

  final Int64 seed;
  final ValueChanged<Int64> onChanged;
  final bool enabled;

  @override
  State<SeedField> createState() => _SeedFieldState();
}

class _SeedFieldState extends State<SeedField> {
  late final _text = TextEditingController(
    text: widget.seed.toStringUnsigned(),
  );

  @override
  void didUpdateWidget(SeedField old) {
    super.didUpdateWidget(old);
    if (old.seed != widget.seed &&
        _text.text.trim() != widget.seed.toStringUnsigned()) {
      _text.text = widget.seed.toStringUnsigned();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 200,
    child: TextField(
      key: const Key('mock-seed'),
      controller: _text,
      enabled: widget.enabled,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: const InputDecoration(
        labelText: 'Seed',
        isDense: true,
        border: OutlineInputBorder(),
      ),
      onChanged: (text) {
        final value = BigInt.tryParse(text.trim());
        if (value != null && value.bitLength <= 64) {
          widget.onChanged(Int64.parseInt(value.toSigned(64).toString()));
        }
      },
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.onDismiss});

  final String text;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('mock-notice'),
      color: colors.errorContainer,
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: TextStyle(color: colors.onErrorContainer)),
          ),
          IconButton(
            key: const Key('mock-notice-dismiss'),
            tooltip: 'Dismiss',
            icon: const Icon(Icons.close, size: 16),
            visualDensity: VisualDensity.compact,
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _Warnings extends StatelessWidget {
  const _Warnings({required this.warnings});

  final List<String> warnings;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
    child: Column(
      key: const Key('mock-warnings'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final w in warnings)
          Text(
            w,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body({
    required this.state,
    required this.controller,
    required this.canReorder,
  });

  final MockDataState state;
  final MockDataController controller;
  final bool canReorder;

  @override
  Widget build(BuildContext context) {
    final target = state.selectedTarget;
    final colors = Theme.of(context).colorScheme;
    return KeyedSubtree(
      key: ValueKey(state.revision),
      child: Row(
        children: [
          SizedBox(
            width: 340,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  canReorder
                      ? 'Load order (without a schema graph, you set it)'
                      : 'Load order (parents first)',
                ),
                Expanded(
                  child: MockTargetList(
                    targets: state.spec.targets,
                    selectedKey: state.selectedKey,
                    canReorder: canReorder,
                    enabled: !state.running,
                    onSelect: controller.selectTarget,
                    onRowsChanged: controller.setRows,
                    onRemove: controller.removeTarget,
                    onMove: controller.moveTarget,
                  ),
                ),
              ],
            ),
          ),
          VerticalDivider(width: 1, color: colors.outlineVariant),
          Expanded(
            child: target == null
                ? const SizedBox.shrink()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 5,
                        child: _Rules(
                          state: state,
                          target: target,
                          controller: controller,
                        ),
                      ),
                      Divider(height: 1, color: colors.outlineVariant),
                      Expanded(
                        flex: 4,
                        child: _Preview(state: state, target: target),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class _Rules extends StatelessWidget {
  const _Rules({
    required this.state,
    required this.target,
    required this.controller,
  });

  final MockDataState state;
  final pb.MockTarget target;
  final MockDataController controller;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final key = targetKey(target.target);
    final index = target.rules.isEmpty
        ? 0
        : state.selectedRule.clamp(0, target.rules.length - 1);
    final parents = [
      for (final t in state.spec.targets)
        if (!isCollectionTarget(t.target) && targetKey(t.target) != key)
          t.target.table,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          isCollectionTarget(target.target)
              ? 'Fields of ${targetLabel(target.target)}'
              : 'Columns of ${targetLabel(target.target)}',
        ),
        Expanded(
          child: target.rules.isEmpty
              ? const Center(child: Text('No columns to generate.'))
              : Row(
                  children: [
                    SizedBox(
                      width: 260,
                      child: MockRuleList(
                        rules: target.rules,
                        selected: index,
                        onSelect: controller.selectRule,
                      ),
                    ),
                    VerticalDivider(width: 1, color: colors.outlineVariant),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: IgnorePointer(
                          ignoring: state.running,
                          child: MockRuleEditor(
                            key: ValueKey('$key#$index'),
                            scope: 'rule',
                            rule: target.rules[index],
                            fakerKinds: state.fakerKinds,
                            parents: parents,
                            onChanged: (rule) =>
                                controller.updateRule(index, rule),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.state, required this.target});

  final MockDataState state;
  final pb.MockTarget target;

  @override
  Widget build(BuildContext context) {
    final preview = state.previews[targetKey(target.target)];
    final failure = state.previewFailure;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: _Header('Preview')),
            if (state.previewing)
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: SizedBox.square(
                  dimension: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
          ],
        ),
        Expanded(
          child: failure != null
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    failure.message,
                    key: const Key('mock-preview-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                )
              : preview == null
              ? const SizedBox.shrink()
              : MockPreviewGrid(preview: preview),
        ),
      ],
    );
  }
}
