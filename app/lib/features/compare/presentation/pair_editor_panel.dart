import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/compare_controller.dart';
import '../application/data_compare_controller.dart';
import '../domain/compare_models.dart';
import '../domain/data_compare_models.dart';

class PairEditorPanel extends ConsumerStatefulWidget {
  const PairEditorPanel({super.key, required this.tabId});

  final String tabId;

  @override
  ConsumerState<PairEditorPanel> createState() => _PairEditorPanelState();
}

class _PairEditorPanelState extends ConsumerState<PairEditorPanel> {
  int? _editingIndex;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dataCompareControllerProvider(widget.tabId));
    final controller = ref.read(
      dataCompareControllerProvider(widget.tabId).notifier,
    );
    final cs = Theme.of(context).colorScheme;

    return Column(
      key: const Key('pair-editor-panel'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < state.refused.length; i++)
          _RefusedBanner(index: i, failure: state.refused[i]),
        if (state.pairs.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              state.hasSides
                  ? 'Click "Propose pairs" to match tables between source and target.'
                  : 'Choose a source and a target, then propose table pairs.',
              key: const Key('data-pairs-empty'),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              key: const Key('pair-list'),
              itemCount: state.pairs.length,
              itemBuilder: (context, index) {
                final pair = state.pairs[index];
                final counts = state.pairCounts[index];
                final progress = state.pairProgress[index];
                final selected = index == state.activePairIndex;
                final editing = _editingIndex == index;
                return Card(
                  key: Key('pair-card-$index'),
                  margin: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  color: selected
                      ? cs.primaryContainer.withValues(alpha: 0.35)
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        dense: true,
                        title: Text(
                          '${pair.source.displayName} → ${pair.target.displayName}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(_pairSubtitle(pair, counts, progress)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: Key('edit-pair-$index'),
                              tooltip: 'Edit key & column mapping',
                              icon: Icon(
                                editing ? Icons.expand_less : Icons.tune,
                                size: 18,
                              ),
                              onPressed:
                                  state.phase == DiffPhase.running ||
                                      state.applying
                                  ? null
                                  : () => setState(
                                      () => _editingIndex = editing
                                          ? null
                                          : index,
                                    ),
                            ),
                            IconButton(
                              key: Key('remove-pair-$index'),
                              tooltip: 'Remove pair',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed:
                                  state.phase == DiffPhase.running ||
                                      state.applying
                                  ? null
                                  : () => controller.removePair(index),
                            ),
                          ],
                        ),
                        onTap: () => controller.selectPair(index),
                      ),
                      if (editing)
                        _PairMappingForm(
                          index: index,
                          pair: pair,
                          onSave: (updated) {
                            controller.updatePair(index, updated);
                            setState(() => _editingIndex = null);
                          },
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

  String _pairSubtitle(
    TablePairConfig pair,
    PairCountsModel? counts,
    (int, int)? progress,
  ) {
    final keyLabel = pair.keyColumns.isEmpty
        ? 'No key'
        : 'Key: ${pair.keyColumns.join(', ')}';
    if (counts != null) {
      final columns = counts.columnsTotal > 0
          ? ' · equal on ${counts.columnsCompared} of ${counts.columnsTotal} columns'
          : '';
      return '$keyLabel · +${counts.onlySource} / -${counts.onlyTarget} / ~${counts.changed} / =${counts.same}$columns';
    }
    if (progress != null) {
      return '$keyLabel · read ${progress.$1} src / ${progress.$2} tgt';
    }
    return keyLabel;
  }
}

class _RefusedBanner extends StatelessWidget {
  const _RefusedBanner({required this.index, required this.failure});

  final int index;
  final CompareFailure failure;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: Key('refused-pair-$index'),
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: cs.surfaceContainerHighest,
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 16, color: cs.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Not compared: $failure',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _PairMappingForm extends StatefulWidget {
  const _PairMappingForm({
    required this.index,
    required this.pair,
    required this.onSave,
  });

  final int index;
  final TablePairConfig pair;
  final ValueChanged<TablePairConfig> onSave;

  @override
  State<_PairMappingForm> createState() => _PairMappingFormState();
}

class _PairMappingFormState extends State<_PairMappingForm> {
  late final _keys = TextEditingController(
    text: widget.pair.keyColumns.join(', '),
  );
  late final _mapping = TextEditingController(
    text: widget.pair.columnMap.entries
        .map((e) => '${e.key}=${e.value}')
        .join(', '),
  );
  late final _ignoredSrc = TextEditingController(
    text: widget.pair.ignoredColumns.join(', '),
  );
  late final _ignoredDst = TextEditingController(
    text: widget.pair.ignoredTargetColumns.join(', '),
  );
  late final _tolerances = TextEditingController(
    text: widget.pair.tolerances.entries
        .map((e) => '${e.key}=${e.value}')
        .join(', '),
  );

  @override
  void dispose() {
    _keys.dispose();
    _mapping.dispose();
    _ignoredSrc.dispose();
    _ignoredDst.dispose();
    _tolerances.dispose();
    super.dispose();
  }

  List<String> _splitList(String raw) => [
    for (final s in raw.split(','))
      if (s.trim().isNotEmpty) s.trim(),
  ];

  Map<String, String> _splitMap(String raw) {
    final out = <String, String>{};
    for (final item in raw.split(',')) {
      final parts = item.split('=');
      if (parts.length == 2 &&
          parts[0].trim().isNotEmpty &&
          parts[1].trim().isNotEmpty) {
        out[parts[0].trim()] = parts[1].trim();
      }
    }
    return out;
  }

  Map<String, double> _splitTolerances(String raw) {
    final out = <String, double>{};
    for (final item in raw.split(',')) {
      final parts = item.split('=');
      if (parts.length == 2 && parts[0].trim().isNotEmpty) {
        final v = double.tryParse(parts[1].trim());
        if (v != null) out[parts[0].trim()] = v;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final idx = widget.index;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        children: [
          TextField(
            key: Key('pair-keys-$idx'),
            controller: _keys,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Key columns (comma-separated)',
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            key: Key('pair-map-$idx'),
            controller: _mapping,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Column mapping (src=dst, ...)',
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: Key('pair-ignore-src-$idx'),
                  controller: _ignoredSrc,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Ignored source columns',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: Key('pair-ignore-dst-$idx'),
                  controller: _ignoredDst,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Ignored target columns',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            key: Key('pair-tolerances-$idx'),
            controller: _tolerances,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Numeric tolerances (col=0.01, ...)',
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              key: Key('pair-save-$idx'),
              onPressed: () => widget.onSave(
                widget.pair.copyWith(
                  keyColumns: _splitList(_keys.text),
                  columnMap: _splitMap(_mapping.text),
                  ignoredColumns: _splitList(_ignoredSrc.text),
                  ignoredTargetColumns: _splitList(_ignoredDst.text),
                  tolerances: _splitTolerances(_tolerances.text),
                ),
              ),
              child: const Text('Save mapping'),
            ),
          ),
        ],
      ),
    );
  }
}
