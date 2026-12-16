import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/compare_controller.dart';
import '../domain/compare_models.dart';
import 'migration_panel.dart';
import 'rename_hint.dart';
import 'risk_badge.dart';

sealed class _Item {
  const _Item();
}

final class _TableHeader extends _Item {
  const _TableHeader(this.table, this.count);

  final String table;
  final int count;
}

final class _ChangeItem extends _Item {
  const _ChangeItem(this.row);

  final SchemaChangeRow row;
}

List<_Item> _grouped(List<SchemaChangeRow> rows) {
  final byTable = <String, List<SchemaChangeRow>>{};
  for (final r in rows) {
    byTable.putIfAbsent(r.table, () => []).add(r);
  }
  return [
    for (final e in byTable.entries) ...[
      _TableHeader(e.key, e.value.length),
      for (final r in e.value) _ChangeItem(r),
    ],
  ];
}

const _rowHeight = 34.0;
const _detailMaxHeight = 160.0;

class SchemaDiffView extends ConsumerStatefulWidget {
  const SchemaDiffView({super.key, required this.tabId});

  final String tabId;

  @override
  ConsumerState<SchemaDiffView> createState() => _SchemaDiffViewState();
}

class _SchemaDiffViewState extends ConsumerState<SchemaDiffView> {
  String? _focusedId;
  List<SchemaChangeRow>? _indexedChanges;
  Map<String, SchemaChangeRow> _changesById = const {};
  final _listFocus = FocusNode(debugLabel: 'compare-change-list');

  @override
  void dispose() {
    _listFocus.dispose();
    super.dispose();
  }

  CompareController get _controller =>
      ref.read(compareControllerProvider(widget.tabId).notifier);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final visible = [
      for (final item in _grouped(
        ref.read(compareControllerProvider(widget.tabId)).visible,
      ))
        if (item case _ChangeItem(:final row)) row,
    ];
    if (visible.isEmpty) return KeyEventResult.ignored;
    final index = visible.indexOfId(_focusedId);
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(
        () => _focusedId = visible[(index + 1).clamp(0, visible.length - 1)].id,
      );
    } else if (key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _focusedId = visible[(index - 1).clamp(0, visible.length - 1)].id,
      );
    } else if (key == LogicalKeyboardKey.space &&
        index >= 0 &&
        visible[index].isSelectable) {
      _controller.toggle(visible[index].id);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(compareControllerProvider(widget.tabId));
    return Column(
      children: [
        _Toolbar(tabId: widget.tabId),
        if (state.notice.isNotEmpty)
          _Banner(
            key: const Key('closure-notice'),
            text: state.notice,
            icon: Icons.link,
          ),
        if (state.error != null)
          _Banner(
            key: const Key('compare-error'),
            text: state.error!,
            icon: Icons.error_outline,
            error: true,
          ),
        if (state.zeroDifferenceProof)
          const _Banner(
            key: Key('proof-banner'),
            text: 'Re-diff found zero differences: the target now matches the source.',
            icon: Icons.verified_outlined,
          ),
        if (state.phase == DiffPhase.ready) _NotCompared(state.summary),
        Expanded(child: _body(state)),
      ],
    );
  }

  Widget _body(CompareState state) {
    switch (state.phase) {
      case DiffPhase.idle:
        return const Center(
          key: Key('compare-idle'),
          child: Text('Choose a source and a target, then run the comparison.'),
        );
      case DiffPhase.running:
        return Center(
          key: const Key('compare-running'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text(state.step.isEmpty ? 'Comparing…' : state.step),
            ],
          ),
        );
      case DiffPhase.failed:
        return const SizedBox.shrink();
      case DiffPhase.ready:
        if (state.changes.isEmpty) {
          final knownGaps = state.summary?.notMigrated.isNotEmpty ?? false;
          return Center(
            key: const Key('compare-no-differences'),
            child: Text(
              knownGaps
                  ? 'No table changes to migrate.'
                  : 'No differences. The schemas match.',
            ),
          );
        }
        final focused = state.changes
            .where((c) => c.id == _focusedId)
            .firstOrNull;
        return Row(
          children: [
            Expanded(flex: 3, child: _list(state)),
            const VerticalDivider(width: 1),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  if (focused != null)
                    _Detail(
                      row: focused,
                      renamePair: _renamePair(state.changes, focused),
                      selected: state.selected,
                    ),
                  Expanded(child: MigrationPanel(tabId: widget.tabId)),
                ],
              ),
            ),
          ],
        );
    }
  }

  Widget _list(CompareState state) {
    final items = _grouped(state.visible);
    if (items.isEmpty) {
      return const Center(
        key: Key('compare-filter-empty'),
        child: Text('No changes match the filter.'),
      );
    }
    return Focus(
      focusNode: _listFocus,
      onKeyEvent: _onKey,
      child: ListView.builder(
        key: const Key('change-list'),
        itemExtent: _rowHeight,
        itemCount: items.length,
        itemBuilder: (context, i) => switch (items[i]) {
          _TableHeader(:final table, :final count) => _HeaderRow(table, count),
          _ChangeItem(:final row) => _ChangeRow(
            row: row,
            renamePair: _renamePair(state.changes, row),
            selected: state.selected.contains(row.id),
            focused: row.id == _focusedId,
            onTap: () {
              _listFocus.requestFocus();
              setState(() => _focusedId = row.id);
            },
            onToggle: () => _controller.toggle(row.id),
          ),
        },
      ),
    );
  }

  RenamePair? _renamePair(List<SchemaChangeRow> changes, SchemaChangeRow row) {
    if (!row.isPossibleRename) return null;
    if (!identical(changes, _indexedChanges)) {
      _indexedChanges = changes;
      _changesById = {for (final c in changes) c.id: c};
    }
    final partner = _changesById[row.possibleRenameWith];
    return partner == null ? null : RenamePair(row, partner);
  }
}

extension on List<SchemaChangeRow> {
  int indexOfId(String? id) => indexWhere((c) => c.id == id);
}

class _NotCompared extends StatelessWidget {
  const _NotCompared(this.summary);

  final SchemaDiffSummary? summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    if (s == null) return const SizedBox.shrink();
    final parts = [
      if (s.notMigrated.isNotEmpty)
        'Not migrated (differ or exist on one side only): ${s.notMigrated.join(', ')}',
      if (s.unsupportedObjects.isNotEmpty)
        'Not compared: ${s.unsupportedObjects.entries.map((e) => '${e.value} ${e.key}').join(', ')}',
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return _Banner(
      key: const Key('not-compared'),
      text: parts.join('. '),
      icon: Icons.info_outline,
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow(this.table, this.count);

  final String table;
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Text(
      '${table.isEmpty ? '(schema)' : table}  ·  $count',
      style: const TextStyle(fontWeight: FontWeight.w600),
    ),
  );
}

class _ChangeRow extends StatelessWidget {
  const _ChangeRow({
    required this.row,
    required this.renamePair,
    required this.selected,
    required this.focused,
    required this.onTap,
    required this.onToggle,
  });

  final SchemaChangeRow row;
  final RenamePair? renamePair;
  final bool selected;
  final bool focused;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      key: Key('change-${row.id}'),
      onTap: onTap,
      child: Container(
        color: focused ? cs.primaryContainer.withValues(alpha: 0.4) : null,
        padding: const EdgeInsets.only(left: 4, right: 8),
        child: Row(
          children: [
            Checkbox(
              key: Key('select-${row.id}'),
              value: selected,
              onChanged: row.isSelectable ? (_) => onToggle() : null,
            ),
            RiskBadge(row.risk),
            const SizedBox(width: 8),
            Expanded(child: Text(row.summary, overflow: TextOverflow.ellipsis)),
            if (renamePair case final pair?)
              RenameHintBadge(key: Key('rename-hint-${row.id}'), pair: pair),
            if (row.breaksAnyView)
              Tooltip(
                message: 'Breaks ${row.breaksViews.join(', ')}',
                child: Icon(
                  Icons.visibility_off_outlined,
                  key: Key('breaks-${row.id}'),
                  size: 16,
                  color: cs.error,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({
    required this.row,
    required this.renamePair,
    required this.selected,
  });

  final SchemaChangeRow row;
  final RenamePair? renamePair;
  final Set<String> selected;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    key: const Key('change-detail'),
    constraints: const BoxConstraints(maxHeight: _detailMaxHeight),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: SizedBox(width: double.infinity, child: _content(context)),
    ),
  );

  Widget _content(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(row.summary, style: Theme.of(context).textTheme.titleSmall),
      if (row.reason.isNotEmpty && row.reason != row.summary) Text(row.reason),
      if (row.breaksAnyView)
        Text('Breaks views: ${row.breaksViews.join(', ')}'),
      if (row.dependsOn.isNotEmpty)
        Text('Depends on: ${row.dependsOn.join(', ')}'),
      if (renamePair case final pair?) ...[
        Text(pair.summary, key: const Key('rename-hint-detail')),
        Text(
          pair.selectionText(selected),
          key: const Key('rename-hint-selection'),
        ),
      ],
    ],
  );
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.text,
    required this.icon,
    this.error = false,
  });

  final String text;
  final IconData icon;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: error ? cs.errorContainer : cs.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar({required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(compareControllerProvider(tabId));
    final controller = ref.read(compareControllerProvider(tabId).notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (state.phase == DiffPhase.running)
            OutlinedButton(
              key: const Key('cancel-run'),
              onPressed: controller.cancelRun,
              child: const Text('Cancel'),
            )
          else
            FilledButton(
              key: const Key('run-compare'),
              onPressed: state.canRun ? controller.run : null,
              child: const Text('Compare'),
            ),
          if (state.phase == DiffPhase.ready && state.changes.isNotEmpty) ...[
            for (final risk in ChangeRisk.values)
              FilterChip(
                key: Key('filter-${risk.name}'),
                label: Text(riskLabel(risk)),
                selected: state.riskFilter.contains(risk),
                onSelected: (_) => controller.toggleRisk(risk),
              ),
            SizedBox(
              width: 180,
              child: TextField(
                key: const Key('change-search'),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Filter changes',
                  prefixIcon: Icon(Icons.search, size: 16),
                ),
                onChanged: controller.setQuery,
              ),
            ),
            TextButton(
              key: const Key('select-all'),
              onPressed: controller.selectAllVisible,
              child: const Text('Select all listed'),
            ),
            TextButton(
              key: const Key('clear-selection'),
              onPressed: state.selected.isEmpty
                  ? null
                  : controller.clearSelection,
              child: const Text('Clear'),
            ),
            Text(
              '${state.selected.length} of ${state.changes.length} selected',
              key: const Key('selection-count'),
            ),
          ],
        ],
      ),
    );
  }
}
