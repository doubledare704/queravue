import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../compare/domain/data_compare_models.dart';
import '../../connections/application/connections_controller.dart';
import '../../connections/domain/models.dart';
import '../application/job_editor_controller.dart';
import '../application/sync_preflight_controller.dart';
import '../domain/sync_engines.dart';
import '../domain/sync_models.dart';
import '../domain/task_format.dart';
import 'job_editor_sync_preflight.dart';
import 'job_editor_widgets.dart';

const _mebibyte = 1024 * 1024;
const _maxMebibytes = 1 << 30;
const _minute = 60;
const _maxLagMinutes = 24 * 60;

class SyncSection extends ConsumerWidget {
  const SyncSection({super.key, required this.request});

  final JobEditorRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(
      jobEditorControllerProvider(request).select((s) => s.draft.sync),
    );
    final editor = ref.read(jobEditorControllerProvider(request).notifier);
    final preflight = ref.watch(syncPreflightControllerProvider(request));
    final connections =
        ref.watch(connectionsControllerProvider).value ?? const [];

    String? engineOf(String id) {
      for (final c in connections) {
        if (c.id == id) return c.engineId;
      }
      return null;
    }

    final sourceEngine = engineOf(sync.sourceConnectionId);
    final targetChoices = syncTargetChoices(
      connections,
      sync.sourceConnectionId,
    );
    final sourceChoices = syncSourceChoices(connections);

    Widget picker(
      Key key,
      String label,
      String value,
      List<ConnectionProfile> choices,
      ValueChanged<String> onChanged,
    ) => Expanded(
      child: DropdownButtonFormField<String>(
        isExpanded: true,
        key: key,
        initialValue: choices.any((c) => c.id == value) ? value : null,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final c in choices)
            DropdownMenuItem(
              value: c.id,
              child: Text(c.production ? '${c.name} · production' : c.name),
            ),
        ],
        onChanged: (id) {
          if (id != null) onChanged(id);
        },
      ),
    );

    return EditorSection(
      title: 'Sync',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              picker(
                const Key('sync-source'),
                'Source',
                sync.sourceConnectionId,
                sourceChoices,
                (id) => editor.updateSync(
                  sync.copyWith(
                    sourceConnectionId: id,
                    targetConnectionId:
                        engineOf(sync.targetConnectionId) == engineOf(id)
                        ? sync.targetConnectionId
                        : '',
                    tables: const [],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              picker(
                const Key('sync-target'),
                'Target (written to)',
                sync.targetConnectionId,
                targetChoices,
                (id) => editor.updateSync(
                  sync.copyWith(targetConnectionId: id, tables: const []),
                ),
              ),
            ],
          ),
          if (sourceEngine == 'postgres') ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: CommitTextField(
                    key: const Key('sync-source-schema'),
                    value: preflight.sourceNamespace,
                    label: 'Source schema (default: the connection\'s)',
                    onChanged: (v) => ref
                        .read(syncPreflightControllerProvider(request).notifier)
                        .setNamespaces(source: v.trim()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CommitTextField(
                    key: const Key('sync-target-schema'),
                    value: preflight.targetNamespace,
                    label: 'Target schema (default: the connection\'s)',
                    onChanged: (v) => ref
                        .read(syncPreflightControllerProvider(request).notifier)
                        .setNamespaces(target: v.trim()),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              key: const Key('sync-load-tables'),
              onPressed:
                  sync.sourceConnectionId.isEmpty ||
                      sync.targetConnectionId.isEmpty ||
                      preflight.loadingTables
                  ? null
                  : () async {
                      final pairs = await ref
                          .read(
                            syncPreflightControllerProvider(request).notifier,
                          )
                          .proposeTables(sync);
                      if (pairs == null || !context.mounted) return;
                      final latest = ref
                          .read(jobEditorControllerProvider(request))
                          .draft
                          .sync;
                      if (latest.sourceConnectionId !=
                              sync.sourceConnectionId ||
                          latest.targetConnectionId !=
                              sync.targetConnectionId) {
                        return;
                      }
                      editor.updateSync(latest.copyWith(tables: pairs));
                    },
              child: Text(
                preflight.loadingTables ? 'Loading…' : 'Match tables',
              ),
            ),
          ),
          for (final refused in preflight.refused)
            NoteText('Not synced: $refused'),
          if (sync.tables.isEmpty)
            NoteText(
              preflight.proposedOnce && preflight.refused.isEmpty
                  ? 'No tables with the same name were found. Check the schemas above, or create the tables on the target first.'
                  : 'Match the source tables to target tables.',
              key: const Key('sync-no-matches'),
            )
          else
            for (var i = 0; i < sync.tables.length; i++)
              _TableRow(
                index: i,
                pair: sync.tables[i],
                onChanged: (pair) => editor.updateSync(
                  sync.copyWith(tables: [...sync.tables]..[i] = pair),
                ),
                onRemove: () => editor.updateSync(
                  sync.copyWith(tables: [...sync.tables]..removeAt(i)),
                ),
              ),
          const SizedBox(height: 8),
          const Text('Initial copy'),
          const SizedBox(height: 4),
          SegmentedButton<InitialCopyChoice>(
            key: const Key('sync-initial-copy'),
            segments: const [
              ButtonSegment(
                value: InitialCopyChoice.copy,
                label: Text('Copy all rows'),
              ),
              ButtonSegment(
                value: InitialCopyChoice.reconcile,
                label: Text('Reconcile with a diff'),
              ),
              ButtonSegment(value: InitialCopyChoice.skip, label: Text('Skip')),
            ],
            selected: {sync.initialCopy},
            onSelectionChanged: (v) =>
                editor.updateSync(sync.copyWith(initialCopy: v.first)),
          ),
          const SizedBox(height: 8),
          CommitTextField(
            key: const Key('sync-retained-limit'),
            value: sync.retainedBytesLimit == 0
                ? ''
                : '${sync.retainedBytesLimit ~/ _mebibyte}',
            label: 'Pause when the source retains more than (MiB)',
            hint: 'Default ${formatBytes(1024 * _mebibyte)}',
            keyboardType: TextInputType.number,
            onChanged: (v) => editor.updateSync(
              sync.copyWith(
                retainedBytesLimit:
                    (int.tryParse(v.trim()) ?? 0).clamp(0, _maxMebibytes) *
                    _mebibyte,
              ),
            ),
          ),
          CommitTextField(
            key: const Key('sync-lag-limit'),
            value: sync.lagLimitSeconds == 0
                ? ''
                : '${sync.lagLimitSeconds ~/ _minute}',
            label: 'Stop when target lag exceeds (minutes)',
            hint: 'Default 30, from 1 to $_maxLagMinutes',
            keyboardType: TextInputType.number,
            onChanged: (v) {
              final minutes = int.tryParse(v.trim()) ?? 0;
              editor.updateSync(
                sync.copyWith(
                  lagLimitSeconds: minutes <= 0
                      ? 0
                      : minutes.clamp(1, _maxLagMinutes) * _minute,
                ),
              );
            },
          ),
          SwitchListTile(
            key: const Key('sync-replay-deletes'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Replay deletes and truncates on the target'),
            subtitle: const Text(
              'Off: they are skipped and counted, and extra target rows are kept.',
            ),
            value: sync.replayDeletes,
            onChanged: (v) =>
                editor.updateSync(sync.copyWith(replayDeletes: v)),
          ),
          SyncPreflightPanel(request: request, sync: sync),
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.index,
    required this.pair,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final TablePairConfig pair;
  final ValueChanged<TablePairConfig> onChanged;
  final VoidCallback onRemove;

  static List<String> _split(String raw) => [
    for (final s in raw.split(','))
      if (s.trim().isNotEmpty) s.trim(),
  ];

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: ValueKey('sync-table-${pair.source.displayName}'),
    dense: true,
    tilePadding: EdgeInsets.zero,
    title: Text('${pair.source.displayName} → ${pair.target.displayName}'),
    trailing: IconButton(
      key: Key('sync-table-remove-$index'),
      tooltip: 'Remove table',
      icon: const Icon(Icons.close, size: 18),
      onPressed: onRemove,
    ),
    children: [
      CommitTextField(
        key: Key('sync-table-map-$index'),
        value: pair.columnMap.entries
            .map((e) => '${e.key}=${e.value}')
            .join(', '),
        label: 'Column mapping (source=target, …)',
        onChanged: (raw) => onChanged(
          pair.copyWith(
            columnMap: {
              for (final item in raw.split(','))
                if (item.split('=').length == 2 &&
                    item.split('=')[0].trim().isNotEmpty &&
                    item.split('=')[1].trim().isNotEmpty)
                  item.split('=')[0].trim(): item.split('=')[1].trim(),
            },
          ),
        ),
      ),
      const SizedBox(height: 6),
      CommitTextField(
        key: Key('sync-table-ignore-src-$index'),
        value: pair.ignoredColumns.join(', '),
        label: 'Ignored source columns',
        onChanged: (raw) =>
            onChanged(pair.copyWith(ignoredColumns: _split(raw))),
      ),
      const SizedBox(height: 6),
      CommitTextField(
        key: Key('sync-table-ignore-dst-$index'),
        value: pair.ignoredTargetColumns.join(', '),
        label: 'Ignored target columns',
        onChanged: (raw) =>
            onChanged(pair.copyWith(ignoredTargetColumns: _split(raw))),
      ),
      const SizedBox(height: 8),
    ],
  );
}
