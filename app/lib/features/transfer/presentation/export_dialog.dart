import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../tasks/application/schedule_prefill.dart';
import '../../tasks/application/task_attention.dart';
import '../../tasks/presentation/schedule_flows.dart';
import '../application/export_controller.dart';
import '../domain/transfer_models.dart';
import 'format_options_editor.dart';
import 'transfer_widgets.dart';

typedef SaveLocationPicker = Future<String?> Function(String suggestedName);

Future<String?> pickSaveLocation(String suggestedName) async {
  final location = await getSaveLocation(suggestedName: suggestedName);
  return location?.path;
}

Future<void> showExportDialog(BuildContext context, ExportSource source) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExportDialog(source: source),
    );

class ExportDialog extends ConsumerWidget {
  const ExportDialog({
    super.key,
    required this.source,
    this.pickLocation = pickSaveLocation,
  });

  final ExportSource source;
  final SaveLocationPicker pickLocation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = exportControllerProvider(source);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final canStart = controller.canStart;

    Future<void> export() async {
      final path = await pickLocation(controller.suggestedFileName);
      if (path != null) await controller.start(File(path));
    }

    return AlertDialog(
      key: const Key('export-dialog'),
      title: Text('Export ${source.title}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (source case final TableExportSource table) ...[
                Text(
                  _scopeOf(table),
                  key: const Key('export-scope'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
              ],
              if (!state.formatsLoaded)
                const LinearProgressIndicator()
              else if (state.phase == ExportPhase.configuring) ...[
                _FormatPicker(
                  formats: state.formats,
                  selected: state.settings.format,
                  onSelected: controller.selectFormat,
                ),
                const SizedBox(height: 12),
                FormatOptionsEditor(
                  format: state.settings.format,
                  options: state.settings.options,
                  onChanged: controller.updateOptions,
                ),
                if (source is CollectionExportSource && state.needsFieldPaths)
                  _FieldPathPicker(
                    paths: state.samplePaths,
                    selected: state.settings.fieldPaths,
                    loading: state.pathsLoading,
                    onChanged: controller.setFieldPaths,
                  ),
              ],
              if (state.running)
                TransferProgressBar(
                  label:
                      '${formatRowCount(state.rows)} · ${formatTransferBytes(state.bytes)}',
                  cancelVisible: state.cancelVisible,
                  onCancel: controller.cancel,
                ),
              if (state.phase == ExportPhase.done) _Outcome(state: state),
              if (state.failure != null) ...[
                const SizedBox(height: 12),
                TransferFailureBanner(state.failure!),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('export-close'),
          onPressed: state.running ? null : () => Navigator.of(context).pop(),
          child: Text(state.phase == ExportPhase.done ? 'Close' : 'Cancel'),
        ),
        if (state.phase == ExportPhase.configuring &&
            canScheduleSource(source) &&
            ref.watch(tasksAvailableProvider))
          TextButton(
            key: const Key('export-schedule'),
            onPressed: () {
              final draft = exportDraftFromSource(source, state.settings);
              if (draft != null) scheduleDraftFlow(context, draft);
            },
            child: const Text('Schedule…'),
          ),
        if (state.phase != ExportPhase.done)
          FilledButton(
            key: const Key('export-start'),
            onPressed: canStart ? export : null,
            child: const Text('Export…'),
          ),
      ],
    );
  }
}

String _scopeOf(TableExportSource table) {
  final filter = table.filter;
  final parts = [
    if (!filter.isEmpty) 'matching ${filter.toWherePreview()}',
    if (table.sort.isNotEmpty)
      'sorted by ${table.sort.map((s) => '${s.column} ${s.direction.name}').join(', ')}',
  ];
  return parts.isEmpty ? 'The entire table' : 'Rows ${parts.join(', ')}';
}

class _FormatPicker extends StatelessWidget {
  const _FormatPicker({
    required this.formats,
    required this.selected,
    required this.onSelected,
  });

  final List<TransferFormat> formats;
  final TransferFormat selected;
  final ValueChanged<TransferFormat> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    key: const Key('export-formats'),
    spacing: 8,
    children: [
      for (final format in formats)
        ChoiceChip(
          key: Key('export-format-${format.name}'),
          label: Text(format.label),
          selected: format == selected,
          onSelected: (_) => onSelected(format),
        ),
    ],
  );
}

class _FieldPathPicker extends StatelessWidget {
  const _FieldPathPicker({
    required this.paths,
    required this.selected,
    required this.loading,
    required this.onChanged,
  });

  final List<String> paths;
  final List<String> selected;
  final bool loading;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        key: const Key('export-field-paths'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Columns (field paths)',
                  style: theme.textTheme.labelLarge,
                ),
              ),
              TextButton(
                onPressed: () => onChanged(List.of(paths)),
                child: const Text('All'),
              ),
              TextButton(
                onPressed: () => onChanged(const []),
                child: const Text('None'),
              ),
            ],
          ),
          if (loading)
            const LinearProgressIndicator()
          else if (paths.isEmpty)
            Text(
              'No fields found in a sample of the collection.',
              style: theme.textTheme.bodySmall,
            )
          else
            SizedBox(
              height: 180,
              child: ListView.builder(
                itemCount: paths.length,
                itemExtent: 32,
                itemBuilder: (context, index) {
                  final path = paths[index];
                  return CheckboxListTile(
                    key: Key('field-path-$path'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(path),
                    value: selected.contains(path),
                    onChanged: (checked) => onChanged([
                      for (final candidate in paths)
                        if (candidate == path
                            ? checked ?? false
                            : selected.contains(candidate))
                          candidate,
                    ]),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome({required this.state});

  final ExportState state;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (state.cancelled) {
      return Text(
        'Export cancelled. No file was written.',
        key: const Key('export-outcome'),
        style: text.bodyMedium,
      );
    }
    return Column(
      key: const Key('export-outcome'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Export finished', style: text.titleSmall),
        const SizedBox(height: 4),
        Text(
          '${formatRowCount(state.rows)} · ${formatTransferBytes(state.bytes)} → ${state.destinationName}',
        ),
      ],
    );
  }
}
