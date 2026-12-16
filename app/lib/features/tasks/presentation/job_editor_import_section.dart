import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../schema/domain/schema_models.dart';
import '../../transfer/domain/transfer_models.dart';
import '../../transfer/presentation/format_options_editor.dart';
import '../../transfer/application/import_state.dart' show ImportTargetKind;
import '../application/job_editor_controller.dart';
import '../domain/job_draft.dart';
import 'job_editor_widgets.dart';

class ImportSection extends ConsumerWidget {
  const ImportSection({super.key, required this.request});

  final JobEditorRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(jobEditorControllerProvider(request));
    final controller = ref.read(jobEditorControllerProvider(request).notifier);
    final import = state.draft.import;
    final ddl = state.validation?.newTableDdl ?? '';

    return EditorSection(
      title: 'Import',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: const Key('import-root'),
                  initialValue:
                      state.roots.any((r) => r.id == import.inputRootId)
                      ? import.inputRootId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Input folder',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final r in state.roots)
                      DropdownMenuItem(value: r.id, child: Text(r.name)),
                  ],
                  onChanged: (id) => controller.updateImport(
                    import.copyWith(inputRootId: id ?? ''),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: CommitTextField(
                  key: const Key('import-path'),
                  value: import.path,
                  label: 'File',
                  hint: 'incoming/orders.csv',
                  onChanged: (v) =>
                      controller.updateImport(import.copyWith(path: v)),
                ),
              ),
            ],
          ),
          if (state.roots.isEmpty)
            const NoteText(
              'No input folders are approved yet. Approve one before saving.',
              isError: true,
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final f in TransferFormat.values)
                ChoiceChip(
                  key: Key('import-job-format-${f.name}'),
                  label: Text(f.label),
                  selected: import.format == f,
                  onSelected: (_) =>
                      controller.updateImport(import.copyWith(format: f)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          FormatOptionsEditor(
            format: import.format,
            options: import.options,
            onChanged: (o) =>
                controller.updateImport(import.copyWith(options: o)),
          ),
          const SizedBox(height: 12),
          _TargetFields(
            target: import.target,
            mappedColumns: import.mappings.length,
            onChanged: (t) =>
                controller.updateImport(import.copyWith(target: t)),
          ),
          if (ddl.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'New table DDL',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Container(
              key: const Key('import-job-ddl'),
              padding: const EdgeInsets.all(8),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: SelectableText(
                ddl,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SegmentedButton<ImportErrorPolicy>(
            key: const Key('import-job-policy'),
            segments: const [
              ButtonSegment(
                value: ImportErrorPolicy.stop,
                label: Text('Stop at first bad row'),
              ),
              ButtonSegment(
                value: ImportErrorPolicy.skip,
                label: Text('Skip bad rows'),
              ),
            ],
            selected: {import.errorPolicy},
            onSelectionChanged: (v) =>
                controller.updateImport(import.copyWith(errorPolicy: v.first)),
          ),
          const SizedBox(height: 8),
          SegmentedButton<MissingFileChoice>(
            key: const Key('import-job-missing'),
            segments: const [
              ButtonSegment(
                value: MissingFileChoice.fail,
                label: Text('Fail if the file is missing'),
              ),
              ButtonSegment(
                value: MissingFileChoice.skip,
                label: Text('Skip the run'),
              ),
            ],
            selected: {import.missingFile},
            onSelectionChanged: (v) =>
                controller.updateImport(import.copyWith(missingFile: v.first)),
          ),
          const NoteText(
            'Imports are not retried by default: a retry could load rows twice. '
            'Rows committed before a failure stay committed.',
          ),
          if (state.production)
            const NoteText(
              'Imports always write. Saving asks you to confirm because this is '
              'a production connection.',
            ),
        ],
      ),
    );
  }
}

class _TargetFields extends StatelessWidget {
  const _TargetFields({
    required this.target,
    required this.mappedColumns,
    required this.onChanged,
  });

  final ImportTarget? target;
  final int mappedColumns;
  final ValueChanged<ImportTarget> onChanged;

  @override
  Widget build(BuildContext context) {
    final kind = switch (target) {
      NewTableTarget() => ImportTargetKind.newTable,
      CollectionTarget() => ImportTargetKind.collection,
      _ => ImportTargetKind.existingTable,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<ImportTargetKind>(
          key: const Key('import-job-target-kind'),
          segments: [
            for (final k in ImportTargetKind.values)
              ButtonSegment(value: k, label: Text(k.label)),
          ],
          selected: {kind},
          onSelectionChanged: (v) => onChanged(switch (v.first) {
            ImportTargetKind.existingTable => const ExistingTableTarget(
              TableRef(table: ''),
            ),
            ImportTargetKind.newTable => const NewTableTarget(
              TableRef(table: ''),
              [],
            ),
            ImportTargetKind.collection => const CollectionTarget(
              database: '',
              collection: '',
            ),
          }),
        ),
        const SizedBox(height: 8),
        switch (target) {
          CollectionTarget(:final database, :final collection) => Row(
            children: [
              Expanded(
                child: CommitTextField(
                  key: const Key('import-target-db'),
                  value: database,
                  label: 'Database',
                  onChanged: (v) => onChanged(
                    CollectionTarget(database: v, collection: collection),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: CommitTextField(
                  key: const Key('import-target-collection'),
                  value: collection,
                  label: 'Collection',
                  onChanged: (v) => onChanged(
                    CollectionTarget(database: database, collection: v),
                  ),
                ),
              ),
            ],
          ),
          ExistingTableTarget(:final table) => _tableRow(
            table,
            (t) => onChanged(ExistingTableTarget(t)),
          ),
          NewTableTarget(:final table, :final columns) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _tableRow(table, (t) => onChanged(NewTableTarget(t, columns))),
              NoteText(
                columns.isEmpty
                    ? 'Columns come from the import dialog: use "Schedule…" there.'
                    : '${columns.length} columns: '
                          '${columns.map((c) => '${c.name} ${c.typeName}').join(', ')}',
              ),
            ],
          ),
          null => const NoteText('Choose the import target.'),
        },
        if (mappedColumns > 0)
          NoteText(
            '$mappedColumns columns mapped; the mapping is fixed when you save.',
          ),
      ],
    );
  }

  Widget _tableRow(TableRef table, ValueChanged<TableRef> onChanged) => Row(
    children: [
      Expanded(
        child: CommitTextField(
          key: const Key('import-target-schema'),
          value: table.schema,
          label: 'Schema',
          onChanged: (v) => onChanged(
            TableRef(database: table.database, schema: v, table: table.table),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: CommitTextField(
          key: const Key('import-target-table'),
          value: table.table,
          label: 'Table',
          onChanged: (v) => onChanged(
            TableRef(database: table.database, schema: table.schema, table: v),
          ),
        ),
      ),
    ],
  );
}
