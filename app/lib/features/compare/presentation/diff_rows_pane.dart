import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/data_compare_controller.dart';
import '../domain/data_compare_models.dart';

const _diffRowExtent = 34.0;

class DiffRowsPane extends ConsumerStatefulWidget {
  const DiffRowsPane({super.key, required this.tabId});

  final String tabId;

  @override
  ConsumerState<DiffRowsPane> createState() => _DiffRowsPaneState();
}

class _DiffRowsPaneState extends ConsumerState<DiffRowsPane> {
  final _listFocus = FocusNode(debugLabel: 'data-diff-row-list');
  final _keySearch = TextEditingController();

  @override
  void dispose() {
    _listFocus.dispose();
    _keySearch.dispose();
    super.dispose();
  }

  DataCompareController get _controller =>
      ref.read(dataCompareControllerProvider(widget.tabId).notifier);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _controller.moveFocus(1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _controller.moveFocus(-1);
    } else if (key == LogicalKeyboardKey.space) {
      _controller.toggleFocusedRowSelection();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dataCompareControllerProvider(widget.tabId));
    final counts = state.activeCounts;

    return Column(
      key: const Key('diff-rows-pane'),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _kindChip(
                DiffRowKind.any,
                'All',
                counts?.totalDiff,
                state.kindFilter,
              ),
              _kindChip(
                DiffRowKind.onlySource,
                'Only source',
                counts?.onlySource,
                state.kindFilter,
              ),
              _kindChip(
                DiffRowKind.onlyTarget,
                'Only target',
                counts?.onlyTarget,
                state.kindFilter,
              ),
              _kindChip(
                DiffRowKind.changed,
                'Changed',
                counts?.changed,
                state.kindFilter,
              ),
              SizedBox(
                width: 160,
                child: TextField(
                  key: const Key('data-key-search'),
                  controller: _keySearch,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Exact key',
                    prefixIcon: Icon(Icons.search, size: 16),
                  ),
                  onSubmitted: _controller.setKeyFilter,
                  onChanged: (v) {
                    if (v.isEmpty) _controller.setKeyFilter('');
                  },
                ),
              ),
            ],
          ),
        ),
        _SelectionBar(tabId: widget.tabId),
        Expanded(
          flex: 3,
          child: state.rows.isEmpty
              ? Center(
                  key: const Key('data-rows-empty'),
                  child: state.loadingRows
                      ? const CircularProgressIndicator()
                      : const Text('No differing rows for this filter.'),
                )
              : Focus(
                  focusNode: _listFocus,
                  onKeyEvent: _onKey,
                  child: ListView.builder(
                    key: const Key('data-diff-list'),
                    itemExtent: _diffRowExtent,
                    itemCount: state.rows.length,
                    itemBuilder: (context, index) {
                      if (index >= state.rows.length - 15 &&
                          state.nextPageToken.isNotEmpty &&
                          !state.loadingRows) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _controller.loadNextPage();
                        });
                      }
                      final row = state.rows[index];
                      return _DiffRowTile(
                        key: Key('diff-row-$index'),
                        row: row,
                        checked: state.checkedKeys.contains(row.key),
                        focused: index == state.focusedIndex,
                        onTap: () {
                          _listFocus.requestFocus();
                          _controller.focusRow(index);
                        },
                        onToggle: () =>
                            _controller.toggleRowSelection(row.key),
                      );
                    },
                  ),
                ),
        ),
        const Divider(height: 1),
        Expanded(
          flex: 2,
          child: RowPairView(
            pair: state.focusedRowPair,
            loading: state.loadingRowPair,
          ),
        ),
      ],
    );
  }

  Widget _kindChip(
    DiffRowKind kind,
    String label,
    int? count,
    DiffRowKind current,
  ) => ChoiceChip(
    key: Key('kind-${kind.name}'),
    label: Text(count == null ? label : '$label ($count)'),
    selected: current == kind,
    onSelected: (_) => _controller.setKindFilter(kind),
  );
}

class _SelectionBar extends ConsumerWidget {
  const _SelectionBar({required this.tabId});

  final String tabId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dataCompareControllerProvider(tabId));
    final controller = ref.read(dataCompareControllerProvider(tabId).notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Sync scope:', style: TextStyle(fontSize: 12)),
          SegmentedButton<SyncSelectionMode>(
            key: const Key('sync-selection-mode'),
            segments: const [
              ButtonSegment(value: SyncSelectionMode.all, label: Text('All')),
              ButtonSegment(
                value: SyncSelectionMode.byKind,
                label: Text('By kind'),
              ),
              ButtonSegment(
                value: SyncSelectionMode.checkedRows,
                label: Text('Checked'),
              ),
            ],
            selected: {state.selectionMode},
            onSelectionChanged: (s) => controller.setSelectionMode(s.first),
          ),
          if (state.selectionMode == SyncSelectionMode.byKind) ...[
            for (final kind in const [
              DiffRowKind.onlySource,
              DiffRowKind.changed,
              DiffRowKind.onlyTarget,
            ])
              FilterChip(
                key: Key('sel-kind-${kind.name}'),
                label: Text(_kindLabel(kind)),
                selected: state.selectedKinds.contains(kind),
                onSelected: (_) => controller.toggleKindSelection(kind),
              ),
          ],
          if (state.selectionMode == SyncSelectionMode.checkedRows) ...[
            TextButton(
              key: const Key('data-select-all'),
              onPressed: state.rows.isEmpty ? null : controller.selectAllLoaded,
              child: const Text('Select loaded'),
            ),
            TextButton(
              key: const Key('data-clear-selection'),
              onPressed: state.checkedKeys.isEmpty
                  ? null
                  : controller.clearSelection,
              child: const Text('Clear'),
            ),
            Text(
              '${state.checkedKeys.length} checked',
              key: const Key('data-checked-count'),
            ),
          ],
        ],
      ),
    );
  }
}

class _DiffRowTile extends StatelessWidget {
  const _DiffRowTile({
    super.key,
    required this.row,
    required this.checked,
    required this.focused,
    required this.onTap,
    required this.onToggle,
  });

  final DiffRowRefModel row;
  final bool checked;
  final bool focused;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        color: focused ? cs.primaryContainer.withValues(alpha: 0.4) : null,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: (_) => onToggle(),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: _kindColor(row.kind, cs).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _kindLabel(row.kind),
                style: TextStyle(
                  fontSize: 11,
                  color: _kindColor(row.kind, cs),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                row.key.displayLabel,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RowPairView extends StatelessWidget {
  const RowPairView({super.key, required this.pair, this.loading = false});

  final RowPairData? pair;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (loading && pair == null) {
      return const Center(
        key: Key('row-pair-loading'),
        child: CircularProgressIndicator(),
      );
    }
    final p = pair;
    if (p == null) {
      return const Center(
        key: Key('row-pair-empty'),
        child: Text('Select a differing row to inspect source and target values.'),
      );
    }
    return Row(
      key: const Key('row-pair-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _RowSidePane(
            key: const Key('source-row-pane'),
            title: 'Source row (${p.key.displayLabel})',
            side: p.source,
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: _RowSidePane(
            key: const Key('target-row-pane'),
            title: 'Target row (${p.key.displayLabel})',
            side: p.target,
          ),
        ),
      ],
    );
  }
}

class _RowSidePane extends StatelessWidget {
  const _RowSidePane({super.key, required this.title, required this.side});

  final String title;
  final RowSideData side;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          color: cs.surfaceContainerHighest,
          child: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
          ),
        ),
        Expanded(
          child: !side.present
              ? const Center(child: Text('Absent on this side'))
              : ListView.builder(
                  itemExtent: 26,
                  itemCount: side.columns.length,
                  itemBuilder: (context, i) {
                    final col = side.columns[i];
                    final val = i < side.values.length ? side.values[i] : '';
                    final changed = side.differingColumns.contains(col);
                    return Container(
                      key: Key('cell-$col-${changed ? 'diff' : 'same'}'),
                      color: changed
                          ? cs.tertiaryContainer.withValues(alpha: 0.6)
                          : null,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 120,
                            child: Text(
                              col,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              readableDocumentValue(val),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

String _kindLabel(DiffRowKind kind) => switch (kind) {
  DiffRowKind.any => 'All',
  DiffRowKind.onlySource => 'Only source',
  DiffRowKind.onlyTarget => 'Only target',
  DiffRowKind.changed => 'Changed',
};

Color _kindColor(DiffRowKind kind, ColorScheme cs) => switch (kind) {
  DiffRowKind.any => cs.primary,
  DiffRowKind.onlySource => cs.primary,
  DiffRowKind.onlyTarget => cs.error,
  DiffRowKind.changed => cs.tertiary,
};
