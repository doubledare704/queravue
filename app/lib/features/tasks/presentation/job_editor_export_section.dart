import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../schema/domain/schema_models.dart';
import '../../transfer/domain/transfer_models.dart';
import '../../transfer/presentation/format_options_editor.dart';
import '../application/job_editor_controller.dart';
import '../domain/job_draft.dart';
import '../domain/schedule_presets.dart';
import 'job_editor_widgets.dart';

enum _SourceChoice { table, collection, savedQuery }

_SourceChoice _choiceOf(ExportSourceDraft? s) => switch (s) {
  CollectionSourceDraft() => _SourceChoice.collection,
  SavedQuerySourceDraft() => _SourceChoice.savedQuery,
  _ => _SourceChoice.table,
};

class ExportSection extends ConsumerWidget {
  const ExportSection({super.key, required this.request, this.now});

  final JobEditorRequest request;
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(jobEditorControllerProvider(request));
    final controller = ref.read(jobEditorControllerProvider(request).notifier);
    final export = state.draft.export;
    final choice = _choiceOf(export.source);
    final preview = previewFileName(
      template: export.nameTemplate,
      jobName: state.draft.name,
      format: export.format,
      now: now ?? DateTime.now(),
    );

    return EditorSection(
      title: 'Export',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<_SourceChoice>(
            key: const Key('export-source-kind'),
            segments: const [
              ButtonSegment(value: _SourceChoice.table, label: Text('Table')),
              ButtonSegment(
                value: _SourceChoice.collection,
                label: Text('Collection'),
              ),
              ButtonSegment(
                value: _SourceChoice.savedQuery,
                label: Text('Saved query'),
              ),
            ],
            selected: {choice},
            onSelectionChanged: (v) => controller.updateExport(
              ExportDraft(
                source: switch (v.first) {
                  _SourceChoice.table => const TableSourceDraft(
                    table: TableRef(table: ''),
                  ),
                  _SourceChoice.collection => const CollectionSourceDraft(
                    database: '',
                    collection: '',
                  ),
                  _SourceChoice.savedQuery => const SavedQuerySourceDraft(),
                },
                format: export.format,
                options: export.options,
                outputRootId: export.outputRootId,
                nameTemplate: export.nameTemplate,
                keepLastN: export.keepLastN,
              ),
            ),
          ),
          const SizedBox(height: 8),
          _SourceFields(
            source: export.source,
            onChanged: (s) =>
                controller.updateExport(export.copyWith(source: s)),
          ),
          const SizedBox(height: 12),
          Wrap(
            key: const Key('export-job-formats'),
            spacing: 8,
            children: [
              for (final f in TransferFormat.values)
                ChoiceChip(
                  key: Key('export-job-format-${f.name}'),
                  label: Text(f.label),
                  selected: export.format == f,
                  onSelected: (_) =>
                      controller.updateExport(export.copyWith(format: f)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          FormatOptionsEditor(
            format: export.format,
            options: export.options,
            onChanged: (o) =>
                controller.updateExport(export.copyWith(options: o)),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('export-root'),
            initialValue: state.roots.any((r) => r.id == export.outputRootId)
                ? export.outputRootId
                : null,
            decoration: const InputDecoration(
              labelText: 'Output folder',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            items: [
              for (final r in state.roots)
                DropdownMenuItem(
                  value: r.id,
                  child: Text('${r.name} · ${r.path}'),
                ),
            ],
            onChanged: (id) => controller.updateExport(
              export.copyWith(outputRootId: id ?? ''),
            ),
          ),
          if (state.roots.isEmpty)
            const NoteText(
              'No output folders are approved yet. Approve one before saving.',
              isError: true,
            ),
          const SizedBox(height: 8),
          CommitTextField(
            key: const Key('export-template'),
            value: export.nameTemplate,
            label: 'File name',
            hint: defaultNameTemplate,
            onChanged: (v) =>
                controller.updateExport(export.copyWith(nameTemplate: v)),
          ),
          NoteText('Preview: $preview   ({job} {date} {datetime} {run} {ext})'),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Keep the newest'),
              const SizedBox(width: 8),
              SizedBox(
                width: 72,
                child: CommitTextField(
                  key: const Key('export-keep'),
                  value: export.keepLastN == 0 ? '' : '${export.keepLastN}',
                  hint: 'all',
                  keyboardType: TextInputType.number,
                  onChanged: (v) => controller.updateExport(
                    export.copyWith(keepLastN: int.tryParse(v.trim()) ?? 0),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text('files'),
            ],
          ),
          if (export.keepLastN > 0)
            NoteText(
              'Older files this job wrote to the folder are deleted after each '
              'run, keeping ${export.keepLastN}. Files it did not write are never touched.',
            ),
          if (state.production)
            const NoteText(
              'This reads production data on a schedule. Mind the load; '
              'the timeout below applies.',
            ),
        ],
      ),
    );
  }
}

class _SourceFields extends StatelessWidget {
  const _SourceFields({required this.source, required this.onChanged});

  final ExportSourceDraft? source;
  final ValueChanged<ExportSourceDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    switch (source) {
      case final CollectionSourceDraft s:
        return Row(
          children: [
            Expanded(
              child: CommitTextField(
                key: const Key('export-collection-db'),
                value: s.database,
                label: 'Database',
                onChanged: (v) => onChanged(
                  CollectionSourceDraft(
                    database: v,
                    collection: s.collection,
                    filterEjson: s.filterEjson,
                    projectionEjson: s.projectionEjson,
                    sortEjson: s.sortEjson,
                    fieldPaths: s.fieldPaths,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: CommitTextField(
                key: const Key('export-collection-name'),
                value: s.collection,
                label: 'Collection',
                onChanged: (v) => onChanged(
                  CollectionSourceDraft(
                    database: s.database,
                    collection: v,
                    filterEjson: s.filterEjson,
                    projectionEjson: s.projectionEjson,
                    sortEjson: s.sortEjson,
                    fieldPaths: s.fieldPaths,
                  ),
                ),
              ),
            ),
          ],
        );
      case final SavedQuerySourceDraft s:
        return Row(
          children: [
            Expanded(
              child: CommitTextField(
                key: const Key('export-query-root'),
                value: s.rootId,
                label: 'Workspace id',
                onChanged: (v) =>
                    onChanged(SavedQuerySourceDraft(rootId: v, path: s.path)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: CommitTextField(
                key: const Key('export-query-path'),
                value: s.path,
                label: 'File path',
                onChanged: (v) =>
                    onChanged(SavedQuerySourceDraft(rootId: s.rootId, path: v)),
              ),
            ),
          ],
        );
      case final TableSourceDraft s:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: CommitTextField(
                    key: const Key('export-table-schema'),
                    value: s.table.schema,
                    label: 'Schema',
                    onChanged: (v) => onChanged(_table(s, schema: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CommitTextField(
                    key: const Key('export-table-name'),
                    value: s.table.table,
                    label: 'Table',
                    onChanged: (v) => onChanged(_table(s, table: v)),
                  ),
                ),
              ],
            ),
            NoteText(_scope(s)),
          ],
        );
      case null:
        return const NoteText('Choose what to export.');
    }
  }

  TableSourceDraft _table(
    TableSourceDraft s, {
    String? schema,
    String? table,
  }) => TableSourceDraft(
    table: TableRef(
      database: s.table.database,
      schema: schema ?? s.table.schema,
      table: table ?? s.table.table,
    ),
    columns: s.columns,
    filter: s.filter,
    sort: s.sort,
  );

  String _scope(TableSourceDraft s) {
    final parts = [
      if (!s.filter.isEmpty) 'matching ${s.filter.toWherePreview()}',
      if (s.sort.isNotEmpty)
        'sorted by ${s.sort.map((c) => c.column).join(', ')}',
      if (s.columns.isNotEmpty) '${s.columns.length} columns',
    ];
    return parts.isEmpty ? 'The entire table' : 'Rows ${parts.join(', ')}';
  }
}
